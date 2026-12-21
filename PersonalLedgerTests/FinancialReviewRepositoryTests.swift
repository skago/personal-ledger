import XCTest
@testable import PersonalLedger

final class FinancialReviewRepositoryTests: XCTestCase {
    private struct PrototypeFixture: Decodable {
        let asOf: String
        let baseCurrency: String
        let categories: [CategoryRecord]
        let completeTransactions: [LedgerTransaction]
        let unconvertedTransactions: [LedgerTransaction]
        let sparseTransactions: [LedgerTransaction]
        let unconvertedOnlyTransactions: [LedgerTransaction]
    }

    private let anchorNovember = DateOnly(string: "2026-11-15")!
    private let asOf = DateOnly(string: "2026-12-21")!

    private func fixture() throws -> PrototypeFixture {
        let bundle = Bundle(for: type(of: self))
        let url = try XCTUnwrap(bundle.url(forResource: "financial-review-p401-2026",
                                           withExtension: "json"))
        return try JSONDecoder().decode(PrototypeFixture.self, from: Data(contentsOf: url))
    }

    @discardableResult
    private func seededManager(includeUnconverted: Bool = false) throws -> DatabaseManager {
        let manager = try DatabaseManager(inMemory: true)
        try seed(manager, includeUnconverted: includeUnconverted)
        return manager
    }

    private func seed(_ manager: DatabaseManager, includeUnconverted: Bool = false) throws {
        let fixture = try fixture()
        try manager.write { db in
            if var settings = try AppSettingsRecord.fetchOne(db, key: 1) {
                settings.currency = "CNY"
                try settings.update(db)
            }
            for category in fixture.categories { try category.insert(db) }
            for transaction in fixture.completeTransactions { try transaction.insert(db) }
            if includeUnconverted {
                for transaction in fixture.unconvertedTransactions { try transaction.insert(db) }
            }
        }
        XCTAssertEqual(try TransactionRepository(manager: manager).totalCount(),
                       fixture.completeTransactions.count + (includeUnconverted ? fixture.unconvertedTransactions.count : 0))
    }

    private func categoryRecord(_ id: String) throws -> CategoryRecord {
        let fixture = try fixture()
        return try XCTUnwrap(fixture.categories.first { $0.id == id })
    }

    private func rootCategoryId(for categoryId: String) throws -> String {
        let fixture = try fixture()
        let category = try XCTUnwrap(fixture.categories.first { $0.id == categoryId })
        return category.parentId ?? category.id
    }

    // MARK: - Prototype parity

    func testNovemberPrototypeParityAndReportContract() throws {
        let manager = try seededManager()
        let report = try FinancialReviewRepository(manager: manager).report(anchor: anchorNovember,
                                                                             asOf: asOf)
        XCTAssertEqual(report.state, .ready)
        XCTAssertEqual(report.baseCurrency, "CNY")
        XCTAssertTrue(report.period.isComplete)
        XCTAssertEqual(report.period.start, FinancialReviewTestSupport.date("2026-11-01"))
        XCTAssertEqual(report.period.end, FinancialReviewTestSupport.date("2026-11-30"))

        XCTAssertEqual(report.totals.incomeMinor, 2_050_000)
        XCTAssertEqual(report.totals.expenseMinor, 840_000)
        XCTAssertEqual(report.totals.netMinor, 1_210_000)
        XCTAssertEqual(report.totals.allRecordCount, 52)
        XCTAssertEqual(report.totals.includedRecordCount, 52)
        XCTAssertEqual(report.totals.incomeCount, 1)
        XCTAssertEqual(report.totals.expenseCount, 51)
        XCTAssertEqual(report.totals.unconvertedCount, 0)
        XCTAssertEqual(report.totals.allRecordDayCount, 20)
        XCTAssertEqual(report.totals.includedRecordDayCount, 20)
        XCTAssertTrue(report.unconverted.isEmpty)
        XCTAssertEqual(report.ledgerRange?.earliest, FinancialReviewTestSupport.date("2024-01-01"))
        XCTAssertEqual(report.ledgerRange?.latest, FinancialReviewTestSupport.date("2026-12-20"))

        let comparison = try XCTUnwrap(report.comparison)
        XCTAssertEqual(comparison.previousTotals.expenseMinor, 817_000)
        XCTAssertEqual(comparison.previousTotals.expenseCount, 49)
        XCTAssertEqual(comparison.previousTotals.includedRecordCount, 50)
        XCTAssertEqual(comparison.previousTotals.allRecordDayCount, 21)
        XCTAssertEqual(comparison.expenseDeltaMinor, 23_000)
        XCTAssertEqual(comparison.expenseChangeRate, Decimal(string: "2.8"))
        XCTAssertEqual(comparison.incomeDeltaMinor, 0)
        XCTAssertEqual(comparison.incomeChangeRate, Decimal(string: "0.0"))
        XCTAssertEqual(comparison.netDeltaMinor, -23_000)
        XCTAssertNil(report.comparisonUnavailableReason)

        let byId = Dictionary(uniqueKeysWithValues: report.categories.map { ($0.id, $0) })
        let expectedCurrent: [String: (Int64, Int)] = [
            "housing": (340_000, 1), "food": (166_000, 16), "shopping": (135_000, 13),
            "transport": (61_000, 6), "leisure": (47_000, 5), "health": (46_000, 5),
            "bills": (45_000, 5)
        ]
        let expectedPrevious: [String: (Int64, Int)] = [
            "housing": (340_000, 1), "food": (198_000, 18), "shopping": (81_000, 8),
            "transport": (68_000, 7), "leisure": (51_000, 6), "health": (33_000, 4),
            "bills": (46_000, 5)
        ]
        XCTAssertEqual(report.categories.map(\.id),
                       ["housing", "food", "shopping", "transport", "leisure", "health", "bills"])
        for id in expectedCurrent.keys {
            let row = try XCTUnwrap(byId[id])
            XCTAssertEqual(row.currentAmountMinor, expectedCurrent[id]!.0, id)
            XCTAssertEqual(row.currentCount, expectedCurrent[id]!.1, id)
            XCTAssertEqual(row.previousAmountMinor, expectedPrevious[id]!.0, id)
            XCTAssertEqual(row.previousCount, expectedPrevious[id]!.1, id)
            XCTAssertEqual(row.deltaMinor, expectedCurrent[id]!.0 - expectedPrevious[id]!.0, id)
        }
        XCTAssertEqual(byId["housing"]?.currentShare, Decimal(string: "40.5"))
        XCTAssertEqual(byId["food"]?.currentShare, Decimal(string: "19.8"))
        XCTAssertEqual(byId["shopping"]?.changeRate, Decimal(string: "66.7"))
        XCTAssertEqual(byId["food"]?.changeRate, Decimal(string: "-16.2"))
        XCTAssertEqual(byId["housing"]?.changeRate, Decimal(string: "0.0"))
        XCTAssertEqual(byId["shopping"]?.children.map(\.id), ["shopping-daily", "shopping-digital"])
        XCTAssertEqual(byId["shopping"]?.children.first?.currentAmountMinor, 99_000)
        XCTAssertEqual(byId["shopping"]?.children.last?.previousAmountMinor, 81_000)
        XCTAssertEqual(byId["shopping"]?.children.reduce(Int64(0)) { $0 + $1.currentAmountMinor }, 135_000)

        guard case let .analysis(change) = report.changeInsight else {
            return XCTFail("November must produce a change insight")
        }
        XCTAssertEqual(change.metric, .expenseChange)
        XCTAssertEqual(change.kind, .increase)
        XCTAssertEqual(change.deltaMinor, 23_000)
        XCTAssertEqual(change.currentExpenseMinor, 840_000)
        XCTAssertEqual(change.previousExpenseMinor, 817_000)
        XCTAssertEqual(change.changeRate, Decimal(string: "2.8"))
        XCTAssertEqual(change.changeRateDenominatorMinor, 817_000)
        XCTAssertEqual(change.leadingChanges.map(\.id), ["shopping"])
        XCTAssertEqual(change.leadingChanges.first?.currentAmountMinor, 135_000)
        XCTAssertEqual(change.leadingChanges.first?.previousAmountMinor, 81_000)
        XCTAssertEqual(change.leadingChanges.first?.currentCount, 13)
        XCTAssertEqual(change.leadingChanges.first?.previousCount, 8)
        XCTAssertEqual(change.leadingChanges.first?.deltaMinor, 54_000)
        XCTAssertEqual(change.offsettingChanges.map(\.id), ["food"])
        XCTAssertEqual(change.offsettingChanges.first?.deltaMinor, -32_000)
        XCTAssertEqual(change.otherNetDeltaMinor, 1_000)
        XCTAssertEqual(change.changedCategories.count, 6)
        XCTAssertEqual(change.currentRange, FinancialReviewDateRange(
            start: FinancialReviewTestSupport.date("2026-11-01"),
            end: FinancialReviewTestSupport.date("2026-11-30")
        ))
        XCTAssertEqual(change.previousRange, FinancialReviewDateRange(
            start: FinancialReviewTestSupport.date("2026-10-01"),
            end: FinancialReviewTestSupport.date("2026-10-31")
        ))
        XCTAssertEqual(change.leadingChanges.first?.currentBillsQuery.rootCategoryId, "shopping")
        XCTAssertEqual(change.leadingChanges.first?.previousBillsQuery.rootCategoryId, "shopping")

        guard case let .analysis(streak) = report.streakInsight else {
            return XCTFail("November transport must produce the streak insight")
        }
        XCTAssertEqual(streak.category.id, "transport")
        XCTAssertEqual(streak.direction, .decrease)
        XCTAssertEqual(streak.consecutiveMonthCount, 4)
        XCTAssertEqual(streak.changeCount, 3)
        XCTAssertEqual(streak.months.map(\.amountMinor), [82_000, 76_000, 68_000, 61_000])
        XCTAssertEqual(streak.months.map(\.count), [8, 8, 7, 6])
        XCTAssertEqual(streak.months.map(\.month), [
            FinancialReviewTestSupport.date("2026-08-01"),
            FinancialReviewTestSupport.date("2026-09-01"),
            FinancialReviewTestSupport.date("2026-10-01"),
            FinancialReviewTestSupport.date("2026-11-01")
        ])
        XCTAssertEqual(streak.totalDeltaMinor, -21_000)

        let largest = try XCTUnwrap(report.largestExpense)
        XCTAssertEqual(largest.transactionId, "tx-202611-1561")
        XCTAssertEqual(largest.transactionDate, FinancialReviewTestSupport.date("2026-11-02"))
        XCTAssertEqual(largest.rootCategoryId, "housing")
        XCTAssertEqual(largest.categoryId, "housing-rent")
        XCTAssertEqual(largest.baseAmountMinor, 340_000)
        XCTAssertEqual(largest.originalCurrency, "CNY")
    }

    func testEveryMonthMatchesBruteForceAndAnalyticsRepository() throws {
        let manager = try seededManager()
        let repo = FinancialReviewRepository(manager: manager)
        let analytics = AnalyticsRepository(manager: manager)
        let fixture = try fixture()
        let categoryById = Dictionary(uniqueKeysWithValues: fixture.categories.map { ($0.id, $0) })

        for year in 2024...2026 {
            for month in 1...12 {
                let anchor = FinancialReviewTestSupport.date(String(format: "%04d-%02d-15", year, month))
                let report = try repo.report(anchor: anchor, asOf: asOf)
                let range = report.period.currentRange
                let rows = fixture.completeTransactions.filter {
                    $0.transactionDate >= range.start.string && $0.transactionDate <= range.end.string
                }
                let eligible = rows.filter { $0.statisticalBaseMinor != nil }
                let expenses = eligible.filter { $0.type == .expense }
                let expectedExpense = expenses.compactMap(\.statisticalBaseMinor).reduce(Int64(0), +)
                let expectedIncome = eligible.filter { $0.type == .income }
                    .compactMap(\.statisticalBaseMinor).reduce(Int64(0), +)

                XCTAssertEqual(report.totals.expenseMinor, expectedExpense, "\(year)-\(month)")
                XCTAssertEqual(report.totals.incomeMinor, expectedIncome, "\(year)-\(month)")
                XCTAssertEqual(report.totals.netMinor, expectedIncome - expectedExpense, "\(year)-\(month)")
                XCTAssertEqual(report.totals.expenseCount, expenses.count, "\(year)-\(month)")
                XCTAssertEqual(report.totals.includedRecordCount, eligible.count, "\(year)-\(month)")
                XCTAssertEqual(report.totals.allRecordCount, rows.count, "\(year)-\(month)")

                var expectedRoots: [String: (Int64, Int)] = [:]
                for tx in expenses {
                    guard let category = categoryById[tx.categoryId] else {
                        XCTFail("fixture transaction has missing category \(tx.categoryId)")
                        continue
                    }
                    let root = category.parentId ?? category.id
                    var value = expectedRoots[root] ?? (0, 0)
                    value.0 += tx.statisticalBaseMinor ?? 0
                    value.1 += 1
                    expectedRoots[root] = value
                }
                let actualRoots = Dictionary(uniqueKeysWithValues: report.categories.map {
                    ($0.id, ($0.currentAmountMinor, $0.currentCount))
                })
                XCTAssertEqual(actualRoots.mapValues { "\($0.0)/\($0.1)" },
                               expectedRoots.mapValues { "\($0.0)/\($0.1)" },
                               "\(year)-\(month) root categories")

                let analyticsPeriod = AnalyticsPeriod.make(kind: .month, anchor: anchor)
                let old = try analytics.snapshot(for: analyticsPeriod)
                XCTAssertEqual(report.totals.incomeMinor, old.incomeMinor, "\(year)-\(month) analytics income")
                XCTAssertEqual(report.totals.expenseMinor, old.expenseMinor, "\(year)-\(month) analytics expense")
                XCTAssertEqual(report.totals.allRecordCount, old.transactionCount, "\(year)-\(month) analytics count")
                let oldCategories = Dictionary(uniqueKeysWithValues: old.expenseCategories.map {
                    ($0.id, "\($0.amountMinor)/\($0.count)")
                })
                XCTAssertEqual(oldCategories, actualRoots.mapValues { "\($0.0)/\($0.1)" },
                               "\(year)-\(month) analytics categories")
            }
        }
    }

    // MARK: - Unconverted / multi-currency

    func testUnconvertedScenarioParityAndEligibleBillScope() throws {
        let manager = try seededManager(includeUnconverted: true)
        let repository = FinancialReviewRepository(manager: manager)
        let report = try repository.report(anchor: anchorNovember, asOf: asOf)

        XCTAssertEqual(report.state, .ready)
        XCTAssertEqual(report.totals.includedRecordCount, 52)
        XCTAssertEqual(report.totals.allRecordCount, 54)
        XCTAssertEqual(report.totals.expenseCount, 51)
        XCTAssertEqual(report.totals.unconvertedCount, 2)
        XCTAssertEqual(report.totals.expenseMinor, 840_000)
        XCTAssertEqual(report.unconverted.count, 1)
        XCTAssertEqual(report.unconverted.first?.currencyCode, "USD")
        XCTAssertEqual(report.unconverted.first?.type, .expense)
        XCTAssertEqual(report.unconverted.first?.amountMinor, 2_500)
        XCTAssertEqual(report.unconverted.first?.count, 2)
        XCTAssertTrue(report.comparison?.previousUnconverted.isEmpty ?? false)

        let shopping = try XCTUnwrap(report.categories.first { $0.id == "shopping" })
        let eligible = try repository.relatedBills(shopping.currentBillsQuery, limit: 100)
        XCTAssertEqual(eligible.totalCount, 13)
        XCTAssertEqual(eligible.totalExpenseMinor, 135_000)
        XCTAssertEqual(eligible.items.count, 13)
        XCTAssertTrue(eligible.items.allSatisfy {
            $0.transaction.conversionStatus != "unconverted"
        })
        XCTAssertTrue(eligible.items.allSatisfy { $0.transaction.originalCurrency == "CNY" })

        let legacyFilter = shopping.currentBillsQuery.searchFilter
        let legacy = try TransactionRepository(manager: manager).search(filter: legacyFilter,
                                                                         limit: 100)
        XCTAssertEqual(legacy.totalCount, 15, "legacy search total still includes unconverted rows")
        XCTAssertEqual(legacy.expenseMinor, 135_000, "legacy expense sum already excludes unconverted")
        XCTAssertTrue(legacy.items.contains { $0.transaction.conversionStatus == "unconverted" })
        let eligibleAgain = try TransactionRepository(manager: manager)
            .searchEligible(filter: legacyFilter, limit: 100)
        XCTAssertEqual(eligibleAgain.totalCount, 13)
        XCTAssertEqual(eligibleAgain.items.count, 13)

        let previous = try XCTUnwrap(shopping.previousBillsQuery)
        let previousPage = try repository.relatedBills(previous, limit: 100)
        XCTAssertEqual(previousPage.totalCount, 8)
        XCTAssertEqual(previousPage.totalExpenseMinor, 81_000)
    }

    func testEveryUnconvertedBucketIsExcludedAndReportedSeparately() throws {
        let manager = try seededManager(includeUnconverted: true)
        let repository = FinancialReviewRepository(manager: manager)
        let fixture = try fixture()
        let expectedByMonth = Dictionary(grouping: fixture.unconvertedTransactions) { tx in
            String(tx.transactionDate.prefix(7))
        }
        for (monthKey, rows) in expectedByMonth {
            let anchor = FinancialReviewTestSupport.date(monthKey + "-15")
            let report = try repository.report(anchor: anchor, asOf: asOf)
            let keyed = Dictionary(uniqueKeysWithValues: report.unconverted.map {
                ("\($0.currencyCode)|\($0.type.rawValue)", $0.amountMinor)
            })
            var expected: [String: Int64] = [:]
            for row in rows {
                let key = "\(row.effectiveOriginalCurrency)|\(row.type.rawValue)"
                expected[key, default: 0] += row.amountMinor
            }
            XCTAssertEqual(keyed, expected, monthKey)
            XCTAssertEqual(report.totals.unconvertedCount, rows.count, monthKey)
            XCTAssertEqual(report.totals.allRecordCount,
                           report.totals.includedRecordCount + rows.count, monthKey)
        }
        let november = try repository.report(anchor: anchorNovember, asOf: asOf)
        XCTAssertEqual(november.unconverted.first?.currencyCode, "USD")
        XCTAssertEqual(november.unconverted.first?.amountMinor, 2_500)
        XCTAssertEqual(november.unconverted.first?.count, 2)

        let july2024 = try repository.report(anchor: FinancialReviewTestSupport.date("2024-07-15"),
                                             asOf: asOf)
        XCTAssertEqual(july2024.unconverted.first?.currencyCode, "EUR")
        XCTAssertEqual(july2024.unconverted.first?.amountMinor, 2_200)
        let april2025 = try repository.report(anchor: FinancialReviewTestSupport.date("2025-04-15"),
                                              asOf: asOf)
        XCTAssertEqual(april2025.unconverted.first?.currencyCode, "JPY")
        XCTAssertEqual(april2025.unconverted.first?.type, .income)
        XCTAssertEqual(april2025.unconverted.first?.amountMinor, 120_000)
    }

    func testMultiCurrencyConvertedAmountsUseStoredBaseOnly() throws {
        let manager = try DatabaseManager(inMemory: true)
        try manager.write { db in
            if var settings = try AppSettingsRecord.fetchOne(db, key: 1) {
                settings.currency = "CNY"
                try settings.update(db)
            }
        }
        let transactions = TransactionRepository(manager: manager)
        var drafts: [TransactionDraft] = []
        drafts.append(TransactionDraft(type: .expense, amountMinor: 10_000,
                                       transactionDate: "2026-11-01",
                                       categoryId: "cat-expense-lunch", tagIds: [],
                                       merchant: "", note: ""))
        for (currency, amount, rate) in [
            ("USD", Int64(5_000), "7.20"),
            ("EUR", 2_000, "7.80"),
            ("JPY", 10_000, "0.05"),
            ("KRW", 10_000, "0.0052"),
            ("KWD", 1_234, "23")
        ] {
            drafts.append(TransactionDraft(type: .expense, amountMinor: amount,
                                           transactionDate: "2026-11-02",
                                           categoryId: "cat-expense-lunch", tagIds: [],
                                           merchant: "", note: "",
                                           originalCurrency: currency, exchangeRate: rate))
        }
        let saved = try drafts.map { try transactions.save(draft: $0) }
        let expected = saved.reduce(Int64(0)) { $0 + ($1.baseAmountMinor ?? 0) }
        XCTAssertEqual(saved[1].baseAmountMinor, 36_000)
        XCTAssertEqual(saved[2].baseAmountMinor, 15_600)
        XCTAssertEqual(saved[3].baseAmountMinor, 50_000)
        XCTAssertEqual(saved[4].baseAmountMinor, 5_200)
        XCTAssertEqual(saved[5].baseAmountMinor, 2_838)

        let report = try FinancialReviewRepository(manager: manager).report(anchor: anchorNovember,
                                                                            asOf: asOf)
        XCTAssertEqual(report.totals.expenseMinor, expected)
        XCTAssertEqual(report.totals.includedRecordCount, 6)
        XCTAssertEqual(report.totals.unconvertedCount, 0)
        XCTAssertEqual(report.categories.first?.currentAmountMinor, expected)

        let unconverted = TransactionDraft(type: .expense, amountMinor: 5_000,
                                           transactionDate: "2026-11-03",
                                           categoryId: "cat-expense-lunch", tagIds: [],
                                           merchant: "", note: "",
                                           originalCurrency: "USD", exchangeRate: nil)
        let savedUnconverted = try transactions.save(draft: unconverted)
        XCTAssertEqual(savedUnconverted.conversionStatus, "unconverted")
        XCTAssertNil(savedUnconverted.baseAmountMinor)
        let after = try FinancialReviewRepository(manager: manager).report(anchor: anchorNovember,
                                                                            asOf: asOf)
        XCTAssertEqual(after.totals.expenseMinor, expected)
        XCTAssertEqual(after.totals.includedRecordCount, 6)
        XCTAssertEqual(after.totals.unconvertedCount, 1)
        XCTAssertEqual(after.totals.allRecordCount, 7)
        XCTAssertEqual(after.unconverted.first?.amountMinor, 5_000)
    }

    func testCurrencySnapshotMismatchFailsClosed() throws {
        let manager = try seededManager()
        let repository = FinancialReviewRepository(manager: manager)
        let ids = Array(try fixture().completeTransactions.filter {
            $0.transactionDate.hasPrefix("2026-11") && $0.type == .expense
        }.prefix(2))
        XCTAssertEqual(ids.count, 2)
        try manager.write { db in
            try db.execute(sql: "UPDATE transactions SET base_currency = 'USD' WHERE id = ?",
                           arguments: [ids[0].id])
            try db.execute(sql: "UPDATE transactions SET base_currency = 'EUR' WHERE id = ?",
                           arguments: [ids[1].id])
        }
        XCTAssertThrowsError(try repository.report(anchor: anchorNovember, asOf: asOf)) { error in
            guard case let .currencySnapshotMismatch(count) = error as? FinancialReviewDataError else {
                return XCTFail("expected currencySnapshotMismatch, got \(error)")
            }
            XCTAssertEqual(count, 2)
        }
    }

    // MARK: - Drill-down consistency / hierarchy

    func testCategoryBillsAgreeWithReportForCurrentAndPrevious() throws {
        let manager = try seededManager()
        let repository = FinancialReviewRepository(manager: manager)
        let report = try repository.report(anchor: anchorNovember, asOf: asOf)

        var totalCount = 0
        var totalMinor: Int64 = 0
        for summary in report.categories {
            XCTAssertEqual(summary.children.reduce(Int64(0)) { $0 + $1.currentAmountMinor },
                           summary.currentAmountMinor, "\(summary.id) children current")
            XCTAssertEqual(summary.children.reduce(0) { $0 + $1.currentCount },
                           summary.currentCount, "\(summary.id) children count")

            let page = try repository.relatedBills(summary.currentBillsQuery, limit: 200)
            XCTAssertEqual(page.totalCount, summary.currentCount, "\(summary.id) count")
            XCTAssertEqual(page.totalExpenseMinor, summary.currentAmountMinor, "\(summary.id) amount")
            XCTAssertEqual(page.items.count, summary.currentCount)
            XCTAssertEqual(page.items.reduce(Int64(0)) { $0 + ($1.transaction.statisticalBaseMinor ?? 0) },
                           summary.currentAmountMinor)
            XCTAssertTrue(page.items.allSatisfy { $0.transaction.type == .expense })
            XCTAssertTrue(page.items.allSatisfy { $0.transaction.conversionStatus != "unconverted" })
            for item in page.items {
                XCTAssertEqual(try rootCategoryId(for: item.transaction.categoryId), summary.id)
            }
            totalCount += page.totalCount
            totalMinor += page.totalExpenseMinor

            let previousQuery = try XCTUnwrap(summary.previousBillsQuery)
            let previousPage = try repository.relatedBills(previousQuery, limit: 200)
            XCTAssertEqual(previousPage.totalCount, summary.previousCount, "\(summary.id) prev count")
            XCTAssertEqual(previousPage.totalExpenseMinor, summary.previousAmountMinor,
                           "\(summary.id) prev amount")
        }
        XCTAssertEqual(totalCount, 51)
        XCTAssertEqual(totalMinor, 840_000)
    }

    func testRelatedBillsPaginationIsCorrectAndDeterministic() throws {
        let manager = try seededManager()
        let repository = FinancialReviewRepository(manager: manager)
        let report = try repository.report(anchor: anchorNovember, asOf: asOf)
        let query = try XCTUnwrap(report.categories.first { $0.id == "shopping" }?.currentBillsQuery)

        let first = try repository.relatedBills(query, limit: 5, offset: 0)
        let second = try repository.relatedBills(query, limit: 5, offset: 5)
        let third = try repository.relatedBills(query, limit: 5, offset: 10)
        XCTAssertEqual(first.totalCount, 13)
        XCTAssertEqual(second.totalCount, 13)
        XCTAssertEqual(third.totalCount, 13)
        XCTAssertEqual(first.items.count, 5)
        XCTAssertEqual(second.items.count, 5)
        XCTAssertEqual(third.items.count, 3)
        XCTAssertTrue(first.hasMore)
        XCTAssertTrue(second.hasMore)
        XCTAssertFalse(third.hasMore)
        let ids = (first.items + second.items + third.items).map(\.id)
        XCTAssertEqual(ids.count, 13)
        XCTAssertEqual(Set(ids).count, 13)
        XCTAssertEqual((first.items + second.items + third.items)
            .reduce(Int64(0)) { $0 + ($1.transaction.statisticalBaseMinor ?? 0) }, 135_000)

        let sorted = first.items + second.items + third.items
        for pair in zip(sorted, sorted.dropFirst()) {
            let left = (pair.0.transaction.transactionDate,
                        pair.0.transaction.createdAt, pair.0.transaction.id)
            let right = (pair.1.transaction.transactionDate,
                         pair.1.transaction.createdAt, pair.1.transaction.id)
            XCTAssertTrue(left >= right, "dateDesc ordering must include stable tie-breakers")
        }

        let outOfRange = try repository.relatedBills(query, limit: 5, offset: 100)
        XCTAssertTrue(outOfRange.items.isEmpty)
        XCTAssertEqual(outOfRange.totalCount, 13)
        XCTAssertFalse(outOfRange.hasMore)
    }

    // MARK: - Refresh after mutations

    func testAddEditDeleteRefreshWithoutRetainingCachedSnapshots() throws {
        let manager = try seededManager()
        let repository = FinancialReviewRepository(manager: manager)
        let transactions = TransactionRepository(manager: manager)
        let before = try repository.report(anchor: anchorNovember, asOf: asOf)

        let draft = TransactionDraft(type: .expense, amountMinor: 1_000,
                                     transactionDate: "2026-11-30",
                                     categoryId: "food-dining", tagIds: [],
                                     merchant: "", note: "")
        let created = try transactions.save(draft: draft)
        let afterAdd = try repository.report(anchor: anchorNovember, asOf: asOf)
        XCTAssertEqual(afterAdd.totals.expenseMinor, 841_000)
        XCTAssertEqual(afterAdd.totals.expenseCount, 52)
        XCTAssertEqual(afterAdd.totals.includedRecordCount, 53)
        XCTAssertEqual(afterAdd.categories.first { $0.id == "food" }?.currentAmountMinor, 167_000)
        XCTAssertEqual(afterAdd.changeInsightDiff(before: before), 1_000)

        var edited = draft
        edited.amountMinor = 2_500
        let updated = try transactions.save(draft: edited, editing: created.id)
        XCTAssertEqual(updated.amountMinor, 2_500)
        let afterEdit = try repository.report(anchor: anchorNovember, asOf: asOf)
        XCTAssertEqual(afterEdit.totals.expenseMinor, 842_500)
        XCTAssertEqual(afterEdit.totals.expenseCount, 52)
        XCTAssertEqual(afterEdit.categories.first { $0.id == "food" }?.currentAmountMinor, 168_500)

        try transactions.delete(id: created.id)
        let afterDelete = try repository.report(anchor: anchorNovember, asOf: asOf)
        XCTAssertEqual(afterDelete, before)
    }

    func testRenameAndInactiveCategoriesRemainTraceableByStableID() throws {
        let manager = try seededManager()
        let repository = FinancialReviewRepository(manager: manager)
        let before = try repository.report(anchor: anchorNovember, asOf: asOf)
        let beforeShopping = try XCTUnwrap(before.categories.first { $0.id == "shopping" })
        let beforeBill = try repository.relatedBills(beforeShopping.currentBillsQuery, limit: 100)

        try manager.write { db in
            try db.execute(sql: "UPDATE categories SET name = ? WHERE id = ?",
                           arguments: ["renamed-daily", "shopping-daily"])
            try db.execute(sql: "UPDATE categories SET is_active = 0 WHERE id IN (?, ?)",
                           arguments: ["shopping", "shopping-daily"])
        }
        let after = try repository.report(anchor: anchorNovember, asOf: asOf)
        let afterShopping = try XCTUnwrap(after.categories.first { $0.id == "shopping" })
        XCTAssertEqual(afterShopping.currentAmountMinor, beforeShopping.currentAmountMinor)
        XCTAssertEqual(afterShopping.currentCount, beforeShopping.currentCount)
        XCTAssertEqual(afterShopping.children.first { $0.id == "shopping-daily" }?.category.name,
                       "renamed-daily")
        XCTAssertEqual(afterShopping.children.first { $0.id == "shopping-daily" }?.currentAmountMinor,
                       99_000)
        XCTAssertEqual(afterShopping.category.isActive, false)
        XCTAssertEqual(after.totals.expenseMinor, before.totals.expenseMinor)

        let afterBill = try repository.relatedBills(afterShopping.currentBillsQuery, limit: 100)
        XCTAssertEqual(afterBill.totalCount, beforeBill.totalCount)
        XCTAssertEqual(afterBill.totalExpenseMinor, beforeBill.totalExpenseMinor)
        XCTAssertEqual(afterBill.items.map(\.id), beforeBill.items.map(\.id))
    }

    func testAsyncReportAndRelatedBillsMatchSynchronousResults() async throws {
        let manager = try seededManager(includeUnconverted: true)
        let repository = FinancialReviewRepository(manager: manager)
        let sync = try repository.report(anchor: anchorNovember, asOf: asOf)
        let async = try await repository.reportAsync(anchor: anchorNovember, asOf: asOf)
        XCTAssertEqual(sync, async)
        let query = try XCTUnwrap(sync.categories.first { $0.id == "shopping" }?.currentBillsQuery)
        let syncPage = try repository.relatedBills(query, limit: 7, offset: 5)
        let asyncPage = try await repository.relatedBillsAsync(query, limit: 7, offset: 5)
        XCTAssertEqual(syncPage, asyncPage)
        let syncStreak = try repository.streakInsight(anchor: anchorNovember, asOf: asOf)
        let asyncStreak = try await repository.streakInsightAsync(anchor: anchorNovember, asOf: asOf)
        XCTAssertEqual(syncStreak, asyncStreak)
    }

    func testRefreshKeyCoversAllInvalidationDimensions() {
        let base = FinancialReviewRefreshKey(anchor: anchorNovember, asOf: asOf,
                                             baseCurrency: "CNY", dataVersion: 7)
        XCTAssertNotEqual(base, FinancialReviewRefreshKey(anchor: anchorNovember, asOf: asOf,
                                                          baseCurrency: "CNY", dataVersion: 8))
        XCTAssertNotEqual(base, FinancialReviewRefreshKey(anchor: anchorNovember,
                                                          asOf: FinancialReviewTestSupport.date("2026-12-22"),
                                                          baseCurrency: "CNY", dataVersion: 7))
        XCTAssertNotEqual(base, FinancialReviewRefreshKey(anchor: anchorNovember, asOf: asOf,
                                                          baseCurrency: "USD", dataVersion: 7))
        XCTAssertNotEqual(base, FinancialReviewRefreshKey(
            anchor: FinancialReviewTestSupport.date("2026-10-15"), asOf: asOf,
            baseCurrency: "CNY", dataVersion: 7))
    }

    func testFutureDatedRowsNeverEnterAnIncompletePeriod() throws {
        let manager = try seededManager()
        let repository = FinancialReviewRepository(manager: manager)
        let anchor = FinancialReviewTestSupport.date("2026-12-15")
        let before = try repository.report(anchor: anchor, asOf: asOf)

        let draft = TransactionDraft(type: .expense, amountMinor: 99_999,
                                     transactionDate: "2026-12-25",
                                     categoryId: "food-dining", tagIds: [],
                                     merchant: "", note: "")
        try TransactionRepository(manager: manager).save(draft: draft)
        let after = try repository.report(anchor: anchor, asOf: asOf)
        XCTAssertEqual(after.totals, before.totals)
        XCTAssertEqual(after.categories, before.categories)
        XCTAssertEqual(after.changeInsight, before.changeInsight)
        XCTAssertEqual(after.streakInsight, before.streakInsight)
        XCTAssertEqual(after.ledgerRange?.latest, FinancialReviewTestSupport.date("2026-12-25"))
    }

    func testCSVImportAndBackupRestoreAreVisibleAfterNewReads() throws {
        let directory = try TestSupport.makeTemporaryDirectory(prefix: "PLP411Refresh")
        defer { try? FileManager.default.removeItem(at: directory) }
        let manager = try DatabaseManager(url: directory.appendingPathComponent("ledger.sqlite"))
        try seed(manager)
        let repository = FinancialReviewRepository(manager: manager)
        let before = try repository.report(anchor: anchorNovember, asOf: asOf)
        let backup = try BackupService.encode(try BackupService.makeBackup(manager: manager))

        let csv = """
        日期,类型,金额,一级分类,二级分类,标签,商户,备注,来源ID
        2026-11-30,支出,10.00,餐饮,早餐,,,导入验证,p411-import-refresh-1
        """
        let table = try TabularFile.make(fileName: "p411-refresh.csv", format: .csv,
                                         rawRows: try CSVCodec.parse(text: csv))
        let importService = ImportService(manager: manager)
        let analysis = try importService.analyze(
            table: table,
            mapping: ImportColumnMapping.guessed(headers: table.headers)
        )
        let imported = try importService.execute(analysis,
                                                  skippingPossibleDuplicates: true,
                                                  excludingInvalid: true)
        XCTAssertEqual(imported.importedCount, 1)
        let afterImport = try repository.report(anchor: anchorNovember, asOf: asOf)
        XCTAssertEqual(afterImport.totals.expenseMinor, 841_000)
        XCTAssertEqual(afterImport.totals.expenseCount, 52)
        XCTAssertEqual(afterImport.totals.includedRecordCount, 53)
        XCTAssertEqual(afterImport.categories.first { $0.id == "cat-expense-dining" }?.currentAmountMinor,
                       1_000)

        _ = try BackupService.restore(data: backup, manager: manager)
        let afterRestore = try repository.report(anchor: anchorNovember, asOf: asOf)
        XCTAssertEqual(afterRestore, before)
        XCTAssertEqual(afterRestore.totals.expenseMinor, 840_000)
    }

    func testSparseSingleRecordBoundaryFixture() throws {
        let fixture = try fixture()
        let manager = try DatabaseManager(inMemory: true)
        try manager.write { db in
            if var settings = try AppSettingsRecord.fetchOne(db, key: 1) {
                settings.currency = "CNY"
                try settings.update(db)
            }
            for category in fixture.categories { try category.insert(db) }
            for transaction in fixture.sparseTransactions { try transaction.insert(db) }
        }
        let report = try FinancialReviewRepository(manager: manager).report(
            anchor: FinancialReviewTestSupport.date("2026-12-15"), asOf: asOf
        )
        XCTAssertEqual(report.state, .singleRecord)
        XCTAssertEqual(report.totals.allRecordCount, 1)
        XCTAssertEqual(report.totals.expenseMinor, 6_800)
        XCTAssertEqual(report.totals.expenseCount, 1)
        XCTAssertEqual(report.ledgerRange?.earliest, FinancialReviewTestSupport.date("2026-12-08"))
        XCTAssertEqual(report.categories.map(\.id), ["food"])
        XCTAssertEqual(report.categories.first?.children.map(\.id), ["food-dining"])
        XCTAssertEqual(report.categories.first?.currentAmountMinor, 6_800)
        XCTAssertEqual(report.largestExpense?.transactionId, "tx-sparse-1")
        XCTAssertFalse(report.period.isComplete)
        XCTAssertNil(report.comparison)
        XCTAssertEqual(report.comparisonUnavailableReason, .currentPeriodIncomplete)
        XCTAssertEqual(report.changeInsight,
                       .unavailable(.comparisonUnavailable(.currentPeriodIncomplete)))
        XCTAssertEqual(report.streakInsight, .unavailable(.currentPeriodIncomplete))
    }

    func testUnconvertedOnlyBoundaryFixture() throws {
        let fixture = try fixture()
        let manager = try DatabaseManager(inMemory: true)
        try manager.write { db in
            if var settings = try AppSettingsRecord.fetchOne(db, key: 1) {
                settings.currency = "CNY"
                try settings.update(db)
            }
            for category in fixture.categories { try category.insert(db) }
            for transaction in fixture.unconvertedOnlyTransactions { try transaction.insert(db) }
        }
        let report = try FinancialReviewRepository(manager: manager).report(
            anchor: anchorNovember, asOf: asOf
        )
        XCTAssertEqual(report.state, .unconvertedOnly)
        XCTAssertEqual(report.totals.allRecordCount, 2)
        XCTAssertEqual(report.totals.includedRecordCount, 0)
        XCTAssertEqual(report.totals.unconvertedCount, 2)
        XCTAssertEqual(report.totals.expenseMinor, 0)
        XCTAssertTrue(report.categories.isEmpty)
        XCTAssertEqual(report.unconverted.count, 1)
        XCTAssertEqual(report.unconverted.first, UnconvertedCurrencyBucket(
            currencyCode: "USD", type: .expense, count: 2, amountMinor: 2_500
        ))
        XCTAssertNil(report.comparison)
        XCTAssertEqual(report.comparisonUnavailableReason, .noCurrentEligibleRecords)
        XCTAssertEqual(report.changeInsight,
                       .unavailable(.comparisonUnavailable(.noCurrentEligibleRecords)))
        XCTAssertEqual(report.streakInsight, .unavailable(.insufficientLedgerHistory))
        XCTAssertNil(report.largestExpense)
    }

    func testEmptyLedgerBoundary() throws {
        let manager = try DatabaseManager(inMemory: true)
        try manager.write { db in
            if var settings = try AppSettingsRecord.fetchOne(db, key: 1) {
                settings.currency = "CNY"
                try settings.update(db)
            }
        }
        let report = try FinancialReviewRepository(manager: manager).report(
            anchor: anchorNovember, asOf: asOf
        )
        XCTAssertEqual(report.state, .emptyLedger)
        XCTAssertEqual(report.totals, .zero)
        XCTAssertNil(report.ledgerRange)
        XCTAssertTrue(report.categories.isEmpty)
        XCTAssertNil(report.largestExpense)
        XCTAssertNil(report.comparison)
        XCTAssertEqual(report.comparisonUnavailableReason, .noCurrentEligibleRecords)
        XCTAssertEqual(report.changeInsight,
                       .unavailable(.comparisonUnavailable(.noCurrentEligibleRecords)))
        XCTAssertEqual(report.streakInsight, .unavailable(.insufficientLedgerHistory))
    }

    // MARK: - P4.1.2-A boundary and previous-unconverted state

    @discardableResult
    private func insertRaw(_ manager: DatabaseManager, id: String,
                           type: TransactionType = .expense, amountMinor: Int64,
                           date: String, categoryId: String = "cat-expense-dining",
                           unconverted: Bool = false) throws -> LedgerTransaction {
        let transaction = LedgerTransaction(
            id: id, type: type, amountMinor: amountMinor, transactionDate: date,
            categoryId: categoryId, merchant: "fixture", note: nil,
            createdAt: "\(date)T12:00:00.000Z", updatedAt: "\(date)T12:00:00.000Z",
            importBatchId: nil, sourceRecordId: nil,
            originalCurrency: unconverted ? "USD" : "CNY",
            baseCurrency: unconverted ? nil : "CNY",
            baseAmountMinor: unconverted ? nil : amountMinor,
            exchangeRate: unconverted ? nil : "1",
            rateSource: unconverted ? nil : "base",
            rateRecordedAt: unconverted ? nil : "\(date)T12:00:00.000Z",
            conversionStatus: unconverted ? "unconverted" : "converted"
        )
        try manager.write { try transaction.insert($0) }
        return transaction
    }

    func testPreviousPeriodUnconvertedOnlyIsDistinctFromNoPreviousBills() throws {
        let manager = try TestSupport.manager()
        try insertRaw(manager, id: "oct-1", amountMinor: 1_850,
                      date: "2026-10-01", unconverted: true)
        try insertRaw(manager, id: "oct-2", amountMinor: 650,
                      date: "2026-10-15", unconverted: true)
        try insertRaw(manager, id: "nov-1", amountMinor: 1_000, date: "2026-11-03")
        let repository = FinancialReviewRepository(manager: manager)

        let report = try repository.report(anchor: anchorNovember, asOf: asOf)
        XCTAssertEqual(report.state, .singleRecord)
        XCTAssertEqual(report.totals.expenseMinor, 1_000)
        XCTAssertNil(report.comparison)
        XCTAssertEqual(report.comparisonUnavailableReason, .previousPeriodUnconvertedOnly)
        XCTAssertEqual(report.changeInsight,
                       .unavailable(.comparisonUnavailable(.previousPeriodUnconvertedOnly)))
        XCTAssertEqual(report.previousUnconverted.count, 1)
        XCTAssertEqual(report.previousUnconverted.first?.currencyCode, "USD")
        XCTAssertEqual(report.previousUnconverted.first?.count, 2)
        XCTAssertEqual(report.previousUnconverted.first?.amountMinor, 2_500)
        XCTAssertTrue(report.categories.allSatisfy { $0.previousAmountMinor == nil })
        XCTAssertEqual(report.totals.expenseMinor, 1_000,
                       "previous unconverted amounts must not enter the base total")

        // Make one previous bill eligible. The comparison opens, keeps the
        // remaining unconverted group, and uses only the converted base.
        try manager.write { db in
            try db.execute(sql: """
                UPDATE transactions
                   SET conversion_status = 'converted', base_currency = 'CNY',
                       base_amount_minor = 1850, original_currency = 'CNY',
                       exchange_rate = '1', rate_source = 'base',
                       rate_recorded_at = '2026-10-01T12:00:00.000Z'
                 WHERE id = 'oct-1'
                """)
        }
        let partial = try repository.report(anchor: anchorNovember, asOf: asOf)
        let comparison = try XCTUnwrap(partial.comparison)
        XCTAssertNil(partial.comparisonUnavailableReason)
        XCTAssertEqual(comparison.previousTotals.expenseMinor, 1_850)
        XCTAssertEqual(comparison.previousTotals.includedRecordCount, 1)
        XCTAssertEqual(comparison.previousTotals.unconvertedCount, 1)
        XCTAssertEqual(comparison.previousUnconverted.first?.count, 1)
        XCTAssertEqual(comparison.previousUnconverted.first?.amountMinor, 650)
        XCTAssertEqual(comparison.expenseDeltaMinor, 1_000 - 1_850)
        XCTAssertEqual(partial.changeInsight.isAnalysis, true)
    }

    func testNoPreviousEligibleBillsWithEnoughLedgerHistory() throws {
        let manager = try TestSupport.manager()
        try insertRaw(manager, id: "sep-1", amountMinor: 500, date: "2026-09-01")
        try insertRaw(manager, id: "nov-1", amountMinor: 1_000, date: "2026-11-03")
        let report = try FinancialReviewRepository(manager: manager)
            .report(anchor: anchorNovember, asOf: asOf)
        XCTAssertNil(report.comparison)
        XCTAssertEqual(report.comparisonUnavailableReason, .noPreviousEligibleRecords)
        XCTAssertTrue(report.previousUnconverted.isEmpty)
    }

    func testLastDayTransactionCountsTowardIncompleteMonthAndRecomputesAfterMonthEnd() throws {
        let manager = try TestSupport.manager()
        try insertRaw(manager, id: "oct-1", amountMinor: 500, date: "2026-10-01")
        try insertRaw(manager, id: "nov-1", amountMinor: 1_000, date: "2026-11-01")
        try insertRaw(manager, id: "nov-2", amountMinor: 300, date: "2026-11-30")
        let repository = FinancialReviewRepository(manager: manager)

        let lastDay = try repository.report(anchor: anchorNovember,
                                            asOf: FinancialReviewTestSupport.date("2026-11-30"))
        XCTAssertFalse(lastDay.period.isComplete)
        XCTAssertEqual(lastDay.period.effectiveEnd, FinancialReviewTestSupport.date("2026-11-30"))
        XCTAssertEqual(lastDay.totals.expenseMinor, 1_300)
        XCTAssertEqual(lastDay.totals.expenseCount, 2)
        XCTAssertNil(lastDay.comparison)
        XCTAssertEqual(lastDay.comparisonUnavailableReason, .currentPeriodIncomplete)

        try insertRaw(manager, id: "nov-3", amountMinor: 200, date: "2026-11-30")
        let stillLastDay = try repository.report(anchor: anchorNovember,
                                                 asOf: FinancialReviewTestSupport.date("2026-11-30"))
        XCTAssertFalse(stillLastDay.period.isComplete)
        XCTAssertEqual(stillLastDay.totals.expenseMinor, 1_500,
                       "a bill on the final day is still part of the current incomplete month")
        XCTAssertNil(stillLastDay.comparison)

        let nextMonth = try repository.report(anchor: anchorNovember,
                                              asOf: FinancialReviewTestSupport.date("2026-12-01"))
        XCTAssertTrue(nextMonth.period.isComplete)
        XCTAssertEqual(nextMonth.totals.expenseMinor, 1_500)
        XCTAssertEqual(nextMonth.comparison?.previousTotals.expenseMinor, 500)
        XCTAssertEqual(nextMonth.comparison?.expenseDeltaMinor, 1_000)
    }
}

private extension FinancialReviewReport {
    /// Convenience assertion helper for the mutation test: delta between two
    /// expense facts is not part of production API.
    func changeInsightDiff(before: FinancialReviewReport) -> Int64 {
        totals.expenseMinor - before.totals.expenseMinor
    }
}


private extension FinancialReviewChangeInsight {
    var isAnalysis: Bool {
        if case .analysis = self { return true }
        return false
    }
}
