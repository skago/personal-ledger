import XCTest
@testable import PersonalLedger

final class P412ReviewPresentationTests: XCTestCase {
    override func tearDown() {
        L10n.locale = Locale(identifier: "zh-Hans")
        CurrencyDisplay.baseCurrency = "CNY"
        super.tearDown()
    }

    private func date(_ value: String) -> DateOnly {
        guard let date = DateOnly(string: value) else { fatalError("invalid date \(value)") }
        return date
    }

    func testDefaultReviewMonthIsTheLatestCompleteNaturalMonth() {
        XCTAssertEqual(FinancialReviewPeriod.latestCompleteMonth(asOf: date("2026-12-21")),
                       date("2026-11-01"))
        XCTAssertEqual(FinancialReviewPeriod.latestCompleteMonth(asOf: date("2026-12-31")),
                       date("2026-11-01"),
                       "the last day of December is still an open month")
        XCTAssertEqual(FinancialReviewPeriod.latestCompleteMonth(asOf: date("2027-01-01")),
                       date("2026-12-01"))
        XCTAssertEqual(FinancialReviewPeriod.latestCompleteMonth(asOf: date("2026-01-01")),
                       date("2025-12-01"))
        XCTAssertEqual(FinancialReviewPeriod.latestCompleteMonth(asOf: date("2024-03-01")),
                       date("2024-02-01"), "leap-year February is a complete natural month on March 1")
    }

    func testAmountPrivacyNeverFormatsRawValuesWhenHidden() {
        let amounts: [Int64] = [0, 1, 230, 8_400, 2_050_000, 999_999_999_999]
        for amount in amounts {
            XCTAssertEqual(AmountPrivacy.currency(amount, hidden: true), "••••")
            XCTAssertEqual(AmountPrivacy.expense(amount, hidden: true), "••••")
            XCTAssertEqual(AmountPrivacy.originalAmount(amount, currencyCode: "USD", hidden: true), "••••")
            let delta = AmountPrivacy.delta(amount, hidden: true)
            XCTAssertFalse(delta.contains("0") || delta.contains("1") || delta.contains("2")
                           || delta.contains("3") || delta.contains("4") || delta.contains("5")
                           || delta.contains("6") || delta.contains("7") || delta.contains("8")
                           || delta.contains("9"), "hidden delta leaked a digit: \(delta)")
            XCTAssertTrue(delta.hasSuffix("••••"))
        }
        XCTAssertEqual(AmountPrivacy.percent(Decimal(string: "66.7"), hidden: true), "••••")
        XCTAssertEqual(AmountPrivacy.percent(nil, hidden: true), nil)
        XCTAssertEqual(AmountPrivacy.accessibilityValue("支出 ¥1,350.00", hidden: true, label: "支出"),
                       "支出，••••")
        XCTAssertEqual(AmountPrivacy.accessibilityValue("支出 ¥1,350.00", hidden: false, label: "支出"),
                       "支出 ¥1,350.00")
    }

    func testAmountPrivacyVisibleFormattingMatchesExistingMoneyStyle() {
        L10n.locale = Locale(identifier: "zh-Hans")
        CurrencyDisplay.baseCurrency = "CNY"
        XCTAssertEqual(AmountPrivacy.currency(1_350_00, hidden: false), "¥1,350.00")
        XCTAssertEqual(AmountPrivacy.expense(840_000, hidden: false), "−¥8,400.00")
        XCTAssertEqual(AmountPrivacy.delta(23_000, hidden: false), "+¥230.00")
        XCTAssertEqual(AmountPrivacy.delta(-32_000, hidden: false), "−¥320.00")
        XCTAssertEqual(AmountPrivacy.delta(0, hidden: false), "¥0.00")
        XCTAssertEqual(AmountPrivacy.percent(Decimal(string: "2.8"), hidden: false), "+2.8%")
        XCTAssertEqual(AmountPrivacy.percent(Decimal(string: "-16.2"), hidden: false), "-16.2%")
        XCTAssertEqual(AmountPrivacy.percent(nil, hidden: false), nil)
    }

    // MARK: - Deterministic DEBUG UI fixture

    private func report(_ scenario: String, anchor: String = "2026-11-15",
                        asOf: String = "2026-12-21") throws -> FinancialReviewReport {
        let manager = try DatabaseManager(inMemory: true)
        try FinancialReviewUISeed.seed(scenario: scenario, manager: manager)
        return try FinancialReviewRepository(manager: manager).report(
            anchor: date(anchor), asOf: date(asOf)
        )
    }

    func testStandardReviewFixtureMatchesTheApprovedPrototypeNumbers() throws {
        let manager = try DatabaseManager(inMemory: true)
        try FinancialReviewUISeed.seed(scenario: "standard", manager: manager)
        let report = try FinancialReviewRepository(manager: manager).report(
            anchor: date("2026-11-15"), asOf: date("2026-12-21")
        )
        XCTAssertEqual(report.state, .ready)
        XCTAssertEqual(report.totals.incomeMinor, 2_050_000)
        XCTAssertEqual(report.totals.expenseMinor, 840_000)
        XCTAssertEqual(report.totals.netMinor, 1_210_000)
        XCTAssertEqual(report.totals.expenseCount, 51)
        XCTAssertEqual(report.totals.includedRecordDayCount, 20)
        XCTAssertEqual(report.comparison?.previousTotals.expenseMinor, 817_000)
        XCTAssertEqual(report.comparison?.expenseDeltaMinor, 23_000)
        XCTAssertEqual(report.comparison?.expenseChangeRate, Decimal(string: "2.8"))

        guard case .analysis(let analysis) = report.changeInsight else {
            return XCTFail("month should be comparable")
        }
        XCTAssertEqual(analysis.leadingChanges.map(\.id), ["cat-expense-shopping"])
        XCTAssertEqual(analysis.leadingChanges.first?.deltaMinor, 54_000)
        XCTAssertEqual(analysis.offsettingChanges.map(\.id), ["cat-expense-dining"])
        XCTAssertEqual(analysis.offsettingChanges.first?.deltaMinor, -32_000)
        XCTAssertEqual(analysis.otherNetDeltaMinor, 1_000)

        let shopping = try XCTUnwrap(report.categories.first { $0.id == "cat-expense-shopping" })
        XCTAssertEqual(shopping.currentAmountMinor, 135_000)
        XCTAssertEqual(shopping.currentCount, 13)
        XCTAssertEqual(shopping.previousAmountMinor, 81_000)
        XCTAssertEqual(shopping.previousCount, 8)

        guard case .analysis(let streak) = report.streakInsight else {
            return XCTFail("transport must have four complete months")
        }
        XCTAssertEqual(streak.category.id, "cat-expense-transport")
        XCTAssertEqual(streak.months.map(\.amountMinor), [82_000, 76_000, 68_000, 61_000])
        XCTAssertEqual(streak.months.map(\.count), [8, 8, 7, 6])
        XCTAssertEqual(streak.consecutiveMonthCount, 4)
        XCTAssertEqual(streak.changeCount, 3)
        XCTAssertEqual(streak.direction, .decrease)
    }

    func testBoundaryScenariosAreDistinctAndTruthful() throws {
        let unconvertedOnly = try report("unconvertedOnly")
        XCTAssertEqual(unconvertedOnly.state, .unconvertedOnly)
        XCTAssertEqual(unconvertedOnly.totals.includedRecordCount, 0)
        XCTAssertEqual(unconvertedOnly.totals.unconvertedCount, 2)
        XCTAssertEqual(unconvertedOnly.unconverted.first?.currencyCode, "USD")
        XCTAssertEqual(unconvertedOnly.unconverted.first?.amountMinor, 2_500)

        let partial = try report("unconverted")
        XCTAssertEqual(partial.totals.includedRecordCount, 52)
        XCTAssertEqual(partial.totals.allRecordCount, 54)
        XCTAssertEqual(partial.totals.expenseMinor, 840_000)
        XCTAssertEqual(partial.unconverted.first?.amountMinor, 2_500)

        let previousUnconvertedOnly = try report("previousUnconvertedOnly")
        XCTAssertEqual(previousUnconvertedOnly.comparisonUnavailableReason,
                       .previousPeriodUnconvertedOnly)
        XCTAssertEqual(previousUnconvertedOnly.previousUnconverted.first?.count, 2)
        XCTAssertEqual(previousUnconvertedOnly.totals.expenseMinor, 840_000)

        let noCurrent = try report("noCurrent")
        XCTAssertEqual(noCurrent.state, .noRecordsInPeriod)

        let onlyIncome = try report("onlyIncome")
        XCTAssertEqual(onlyIncome.state, .ready)
        XCTAssertEqual(onlyIncome.totals.incomeMinor, 2_050_000)
        XCTAssertEqual(onlyIncome.totals.expenseMinor, 0)
        XCTAssertEqual(onlyIncome.changeInsight, .unavailable(.noCurrentEligibleExpenseRecords))

        let onlyExpense = try report("onlyExpense")
        XCTAssertEqual(onlyExpense.totals.incomeMinor, 0)
        XCTAssertEqual(onlyExpense.totals.expenseMinor, 840_000)
        XCTAssertEqual(onlyExpense.totals.netMinor, -840_000)

        let insufficient = try report("novemberOnly")
        XCTAssertEqual(insufficient.comparisonUnavailableReason, .insufficientLedgerHistory)

        let noPrevious = try report("noPrevious")
        XCTAssertEqual(noPrevious.comparisonUnavailableReason, .noPreviousEligibleRecords)

        let empty = try report("empty")
        XCTAssertEqual(empty.state, .emptyLedger)

        let sparse = try report("sparse", anchor: "2026-12-15")
        XCTAssertEqual(sparse.state, .singleRecord)
        XCTAssertEqual(sparse.totals.expenseMinor, 6_800)

        XCTAssertThrowsError(try report("currencyMismatch")) { error in
            guard case .currencySnapshotMismatch = error as? FinancialReviewDataError else {
                return XCTFail("expected a typed snapshot mismatch, got \(error)")
            }
        }
    }
}
