import XCTest
import UIKit
@testable import PersonalLedger

final class PerformanceReliabilityTests: XCTestCase {
    func testAsyncReadsMatchSynchronousResultsIncludingUnconvertedRows() async throws {
        let manager = try DatabaseManager(inMemory: true)
        let transactions = TransactionRepository(manager: manager)
        let analytics = AnalyticsRepository(manager: manager)

        _ = try TestSupport.addTransaction(manager: manager, amount: 1_500,
                                           date: "2026-03-01", note: "本地支出")
        var dollar = TestSupport.draft(amount: 12_345, date: "2026-03-02",
                                       categoryId: "cat-expense-dinner")
        dollar.originalCurrency = "USD"
        dollar.exchangeRate = "7.20"
        _ = try transactions.save(draft: dollar)
        var euro = TestSupport.draft(amount: 8_000, date: "2026-03-03")
        euro.originalCurrency = "EUR"
        _ = try transactions.save(draft: euro)

        let filter = SearchFilter(startDate: DateOnly(string: "2026-03-01"),
                                  endDate: DateOnly(string: "2026-03-31"),
                                  sort: .amountDesc)
        let syncPage = try transactions.search(filter: filter)
        let asyncPage = try await transactions.searchAsync(filter: filter)
        XCTAssertEqual(asyncPage, syncPage)
        XCTAssertEqual(syncPage.totalCount, 3)
        XCTAssertTrue(syncPage.items.contains { $0.transaction.conversionStatus == "unconverted" })

        let syncDetails = try transactions.allDetails(matching: filter)
        let asyncDetails = try await transactions.allDetailsAsync(matching: filter)
        XCTAssertEqual(asyncDetails, syncDetails)
        XCTAssertEqual(asyncDetails.map(\.id), syncPage.items.map(\.id))

        let syncRange = try transactions.dateRange()
        let asyncRange = try await transactions.dateRangeAsync()
        XCTAssertEqual(asyncRange?.first, syncRange?.first)
        XCTAssertEqual(asyncRange?.last, syncRange?.last)

        let period = AnalyticsPeriod.make(kind: .month, anchor: DateOnly(string: "2026-03-15")!)
        let syncSnapshot = try analytics.snapshot(for: period)
        let asyncSnapshot = try await analytics.snapshotAsync(for: period)
        XCTAssertEqual(asyncSnapshot, syncSnapshot)
        XCTAssertFalse(syncSnapshot.unconverted.isEmpty)

        let syncTotals = try analytics.totals(for: period)
        let asyncTotals = try await analytics.totalsAsync(for: period)
        XCTAssertEqual(asyncTotals, syncTotals)
        XCTAssertEqual(syncTotals.incomeMinor, syncSnapshot.incomeMinor)
        XCTAssertEqual(syncTotals.expenseMinor, syncSnapshot.expenseMinor)
    }

    func testTrendZoomKeepsTiesAndEmptyBucketsHonest() {
        XCTAssertNil(TrendScale.lowLimit([]))
        XCTAssertNil(TrendScale.lowLimit([0, 1, 0]))
        XCTAssertNil(TrendScale.lowLimit([1000, 20, 1000]))
        XCTAssertNil(TrendScale.lowLimit([499, 100]))
        XCTAssertEqual(TrendScale.lowLimit([100, 500]), 125)
        XCTAssertEqual(TrendScale.lowLimit([0, 8000, 400, 90]), 500)
    }

    func testAnalyticsTotalsRespectConvertedAndUnconvertedRules() async throws {
        let manager = try DatabaseManager(inMemory: true)
        let transactions = TransactionRepository(manager: manager)
        let analytics = AnalyticsRepository(manager: manager)

        _ = try TestSupport.addTransaction(manager: manager, type: .income, amount: 90_000,
                                           date: "2026-04-01", categoryId: "cat-income-salary")
        _ = try TestSupport.addTransaction(manager: manager, amount: 2_500,
                                           date: "2026-04-02")
        var foreign = TestSupport.draft(amount: 10_000, date: "2026-04-03")
        foreign.originalCurrency = "USD"
        foreign.exchangeRate = "7.20"
        _ = try transactions.save(draft: foreign)
        var unknown = TestSupport.draft(amount: 7_000, date: "2026-04-04")
        unknown.originalCurrency = "EUR"
        _ = try transactions.save(draft: unknown)

        let period = AnalyticsPeriod.make(kind: .month, anchor: DateOnly(string: "2026-04-15")!)
        let snapshot = try analytics.snapshot(for: period)
        let totals = try analytics.totals(for: period)
        XCTAssertEqual(totals.incomeMinor, snapshot.incomeMinor)
        XCTAssertEqual(totals.expenseMinor, snapshot.expenseMinor)
        XCTAssertEqual(totals.netMinor, snapshot.netMinor)
        XCTAssertEqual(snapshot.unconverted.reduce(Int64(0)) { $0 + $1.amountMinor }, 7_000)
        XCTAssertEqual(totals.expenseMinor, snapshot.expenseMinor)
        let root = try XCTUnwrap(snapshot.expenseCategories.first)
        let weekdays = try await analytics.weekdayAmounts(period: period, root: root.id, type: .expense)
        XCTAssertEqual(weekdays, [0, 0, 0, 2500, 72000, 0, 0])
        XCTAssertEqual(weekdays.reduce(0, +), root.amountMinor)
        XCTAssertGreaterThan(totals.expenseMinor, 2_500, "USD expense should be converted")
    }

    func testLargeDetailResultKeepsTagsAcrossTheBatchBoundary() throws {
        let manager = try DatabaseManager(inMemory: true)
        try manager.write { db in
            try PerformanceFixtureSeeder.insertFixture(
                into: db, start: DateOnly(string: "2024-01-01")!
            )
        }
        let repository = TransactionRepository(manager: manager)
        let details = try repository.allDetails(matching: SearchFilter(type: .expense))
        XCTAssertEqual(details.count, 9_411)

        let expected = try manager.read { db in
            try Int.fetchOne(db, sql: """
                SELECT COUNT(*)
                FROM transaction_tags tt JOIN transactions t ON t.id = tt.transaction_id
                WHERE t.type = 'expense'
                """) ?? 0
        }
        XCTAssertGreaterThan(expected, 1_000)
        XCTAssertEqual(details.reduce(0) { $0 + $1.tags.count }, expected)
        XCTAssertTrue(details.contains { !$0.tags.isEmpty })
    }

    func testPreSortedGroupingMatchesGeneralBuilder() throws {
        let manager = try DatabaseManager(inMemory: true)
        let repository = TransactionRepository(manager: manager)
        _ = try TestSupport.addTransaction(manager: manager, amount: 1_000,
                                           date: "2026-02-01", categoryId: "cat-expense-breakfast")
        _ = try TestSupport.addTransaction(manager: manager, amount: 2_000,
                                           date: "2026-02-01", categoryId: "cat-expense-lunch")
        _ = try TestSupport.addTransaction(manager: manager, type: .income, amount: 9_000,
                                           date: "2026-02-08", categoryId: "cat-income-salary")
        let details = try repository.allDetails(matching: SearchFilter())
        for grouping in LedgerTimeGrouping.allCases {
            let general = TimeGroupingBuilder.build(details: details, grouping: grouping)
            let presorted = TimeGroupingBuilder.build(details: details, grouping: grouping,
                                                      presorted: true)
            XCTAssertEqual(presorted, general, "Grouping \(grouping.rawValue) changed its result")
        }
    }

    func testCategoryIconCacheReusesDecodedImageAndInvalidates() throws {
        let directory = try TestSupport.makeTemporaryDirectory(prefix: "PLIconCache")
        let manager = try DatabaseManager(url: directory.appendingPathComponent("ledger.sqlite"))
        let store = CategoryIconStore(manager: manager)

        let red = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32)).image { context in
            UIColor.systemRed.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
        }.jpegData(compressionQuality: 0.9)!
        let blue = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32)).image { context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
        }.jpegData(compressionQuality: 0.9)!

        let filename = try store.saveIconData(red, filename: "cache-test.jpg")
        let first = try XCTUnwrap(store.image(named: filename))
        let second = try XCTUnwrap(store.image(named: filename))
        XCTAssertTrue(first === second, "A cached icon should not be decoded again")

        try store.saveIconData(blue, filename: filename)
        let replaced = try XCTUnwrap(store.image(named: filename))
        XCTAssertFalse(replaced === first, "Writing an icon must invalidate its cached image")

        store.delete(filename: filename)
        XCTAssertNil(store.image(named: filename))
    }

    func testDateOnlyFastCalendarMathMatchesFoundationGregorian() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let testYears = [1900, 1970, 1999, 2000, 2024, 2025, 2026, 2100]
        for year in testYears {
            for month in 1...12 {
                let first = try XCTUnwrap(DateOnly(year: year, month: month, day: 1))
                let firstDate = try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: 1, hour: 12)))
                let expectedDaysInMonth = try XCTUnwrap(calendar.range(of: .day, in: .month, for: firstDate)).count
                XCTAssertEqual(first.lastDayOfMonth.day, expectedDaysInMonth, "lastDayOfMonth mismatch for \(year)-\(month)")

                for day in [1, 15, expectedDaysInMonth] {
                    let value = try XCTUnwrap(DateOnly(year: year, month: month, day: day))
                    let foundationDate = try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)))
                    let expectedWeekday = calendar.component(.weekday, from: foundationDate)
                    let expectedOrdinal = try XCTUnwrap(calendar.ordinality(of: .day, in: .era, for: foundationDate))
                    XCTAssertEqual(value.gregorianWeekday, expectedWeekday, "weekday mismatch for \(value)")
                    XCTAssertEqual(value.weekdayIndexMondayFirst, (expectedWeekday + 5) % 7, "monday-first mismatch for \(value)")
                    XCTAssertEqual(value.dayOrdinal, expectedOrdinal, "ordinal mismatch for \(value)")
                }
            }
        }
        let d1 = try XCTUnwrap(DateOnly(string: "2024-02-28"))
        let d2 = try XCTUnwrap(DateOnly(string: "2024-03-01"))
        XCTAssertEqual(d1.days(to: d2), 2)
    }

    func testCachedFormattersAndCompiledLocalizationAreThreadSafeAndConsistent() {
        let originalLocale = L10n.locale
        defer { L10n.locale = originalLocale }

        let group = DispatchGroup()
        let queue = DispatchQueue(label: "test.formatter.concurrency", attributes: .concurrent)
        let lock = NSLock()
        var failures: [String] = []

        let locales = [Locale(identifier: "zh-Hans"), Locale(identifier: "zh-Hant"), Locale(identifier: "en_US")]
        let utc = TimeZone(secondsFromGMT: 0)!
        let shanghai = TimeZone(identifier: "Asia/Shanghai")!

        for index in 0..<48 {
            group.enter()
            queue.async {
                defer { group.leave() }
                let locale = locales[index % locales.count]
                let formattedMoney = CurrencyDisplay.money(minor: 123_456, currencyCode: "CNY", locale: locale)
                let formattedJPY = CurrencyDisplay.money(minor: 12_345, currencyCode: "JPY", locale: locale)
                let localDate = LedgerDateFormat.localDateString(from: "2026-06-15T18:30:00Z", timeZone: shanghai)
                let utcDate = LedgerDateFormat.localDateString(from: "2026-06-15T18:30:00Z", timeZone: utc)
                if formattedMoney.isEmpty || formattedJPY.contains(".") || localDate != "2026-06-16" || utcDate != "2026-06-15" {
                    lock.lock()
                    failures.append("Unexpected formatting result at \(index): \(formattedMoney) / \(formattedJPY) / \(String(describing: localDate)) / \(String(describing: utcDate))")
                    lock.unlock()
                }
            }
        }
        group.wait()
        XCTAssertTrue(failures.isEmpty, failures.joined(separator: "\n"))

        L10n.locale = Locale(identifier: "en")
        XCTAssertEqual(L10n.localized("共 18 笔"), "Entries: 18")
        XCTAssertEqual(L10n.localized("创建于 2026-06-15"), "Created 2026-06-15")
        L10n.locale = Locale(identifier: "zh-Hant")
        XCTAssertEqual(L10n.localized("共 18 笔"), "共 18 筆")
    }

    func testWarmDatabaseReopenUsesWALAndBatchedTabSnapshotsAreFast() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ledger-perf-boot-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let dbURL = dir.appendingPathComponent("ledger.sqlite")
        do {
            let initial = try DatabaseManager(url: dbURL)
            let mode = try await initial.read { db in try String.fetchOne(db, sql: "PRAGMA journal_mode") }
            XCTAssertEqual(mode?.lowercased(), "wal")

            // Seed 3,000 transactions across 6 months.
            try initial.write { db in
                let now = LedgerDateFormat.now()
                for i in 0..<3_000 {
                    let month = (i % 6) + 1
                    let day = (i % 28) + 1
                    let date = String(format: "2026-%02d-%02d", month, day)
                    let isIncome = i % 10 == 0
                    let catId = isIncome ? "cat-income-salary" : "cat-expense-lunch"
                    let tx = LedgerTransaction(
                        id: "perf-\(i)",
                        type: isIncome ? .income : .expense,
                        amountMinor: Int64((i % 200 + 1) * 100),
                        transactionDate: date,
                        categoryId: catId,
                        merchant: i % 3 == 0 ? "餐厅" : nil,
                        note: nil,
                        createdAt: now,
                        updatedAt: now
                    )
                    try tx.insert(db)
                }
            }
        }

        // Warm reopen should skip migrations & seeding write transactions.
        let reopenStart = CFAbsoluteTimeGetCurrent()
        let reopened = try DatabaseManager(url: dbURL)
        let reopenMs = (CFAbsoluteTimeGetCurrent() - reopenStart) * 1000
        XCTAssertLessThan(reopenMs, 1000, "Warm DB reopen took \(reopenMs) ms")

        let txRepo = TransactionRepository(manager: reopened)
        let analyticsRepo = AnalyticsRepository(manager: reopened)
        let categoryRepo = CategoryRepository(manager: reopened)

        let monthFilter = SearchFilter(
            startDate: DateOnly(string: "2026-06-01"),
            endDate: DateOnly(string: "2026-06-30")
        )
        let homeStart = CFAbsoluteTimeGetCurrent()
        let homeSnapshot = try await txRepo.fetchHomeSnapshotAsync(
            filter: monthFilter, typeFilter: nil, grouping: .day
        )
        let homeMs = (CFAbsoluteTimeGetCurrent() - homeStart) * 1000
        XCTAssertEqual(homeSnapshot.details.count, 500)
        XCTAssertEqual(homeSnapshot.bounds?.first.string, "2026-01-01")
        XCTAssertEqual(homeSnapshot.bounds?.last.string, "2026-06-28")
        XCTAssertFalse(homeSnapshot.groups.isEmpty)
        XCTAssertLessThan(homeMs, 1000, "Home snapshot took \(homeMs) ms")

        let range = TimeRangeSelection(kind: .month, anchor: DateOnly(string: "2026-06-15")!)
        let analyticsStart = CFAbsoluteTimeGetCurrent()
        let bootstrap = try await analyticsRepo.bootstrapAsync(
            range: range, granularity: .week, detailSort: .dateDesc, includeOverviewDetails: true
        )
        let analyticsMs = (CFAbsoluteTimeGetCurrent() - analyticsStart) * 1000
        XCTAssertEqual(bootstrap.baseSnapshot.transactionCount, 500)
        XCTAssertEqual(bootstrap.initialDetails?.count, 500)
        XCTAssertFalse(bootstrap.categories.isEmpty)
        XCTAssertLessThan(analyticsMs, 1000, "Analytics bootstrap took \(analyticsMs) ms")

        let overview = try await analyticsRepo.fetchManageOverviewAsync()
        XCTAssertEqual(overview.transactionCount, 3_000)
        XCTAssertGreaterThan(overview.expenseMinor, 0)
        XCTAssertGreaterThan(overview.incomeMinor, 0)

        let entryRefs = try await categoryRepo.fetchEntryReferencesAsync()
        XCTAssertFalse(entryRefs.categories.isEmpty)
        XCTAssertEqual(entryRefs.favorites.filter { $0.type == .expense }.count, 5)
        XCTAssertEqual(entryRefs.favorites.filter { $0.type == .income }.count, 5)

        let categoryList = try await categoryRepo.fetchCategoryListSnapshotAsync()
        XCTAssertFalse(categoryList.categories.isEmpty)
        XCTAssertFalse(categoryList.usageStats.isEmpty)
        print(String(format: "[PerfBoot] reopen=%.2fms home500=%.2fms analytics500=%.2fms",
                     reopenMs, homeMs, analyticsMs))
    }
}
