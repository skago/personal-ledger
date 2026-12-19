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

    func testAnalyticsTotalsRespectConvertedAndUnconvertedRules() throws {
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
}
