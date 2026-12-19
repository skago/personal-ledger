import XCTest
import QuartzCore
@testable import PersonalLedger

final class PerformanceTests: XCTestCase {
    private var manager: DatabaseManager!
    private var repository: TransactionRepository!
    private var analytics: AnalyticsRepository!

    override func setUpWithError() throws {
        manager = try DatabaseManager(inMemory: true)
        repository = TransactionRepository(manager: manager)
        analytics = AnalyticsRepository(manager: manager)
        // Bulk fixture in a single SQLite transaction; this measures queries,
        // not ten thousand individual UI save interactions.
        try manager.write { db in
            try PerformanceFixtureSeeder.insertFixture(
                into: db, start: DateOnly(string: "2024-01-01")!
            )
        }
        XCTAssertEqual(try repository.totalCount(), 10_000)
    }

    override func tearDownWithError() throws {
        manager = nil
    }

    private func p95(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let index = min(sorted.count - 1, Int(ceil(Double(sorted.count) * 0.95)) - 1)
        return sorted[max(0, index)]
    }

    private func p50(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        return sorted[sorted.count / 2]
    }

    func testTenThousandRowSearchAndAnalyticsLatency() throws {
        let march = DateOnly(string: "2026-03-10")!
        let marchPeriod = AnalyticsPeriod.make(kind: .month, anchor: march)
        let yearPeriod = AnalyticsPeriod.make(kind: .year, anchor: march)
        var searchFilters: [SearchFilter] = []

        var lunchKeyword = SearchFilter.month(march, type: .expense)
        lunchKeyword.keyword = "午餐"
        searchFilters.append(lunchKeyword)

        var diningYear = SearchFilter(type: .expense)
        diningYear.startDate = yearPeriod.start
        diningYear.endDate = yearPeriod.end
        diningYear.categoryIds = ["cat-expense-dining"]
        searchFilters.append(diningYear)

        var amountRange = SearchFilter(startDate: DateOnly(string: "2026-03-01"),
                                      endDate: DateOnly(string: "2026-12-15"), minAmountMinor: 3000,
                                      maxAmountMinor: 5000)
        amountRange.type = .expense
        amountRange.categoryIds = ["cat-expense-dining", "cat-expense-transport"]
        searchFilters.append(amountRange)

        var tagFilter = SearchFilter.month(march)
        tagFilter.tagIds = ["tag-family", "tag-work"]
        searchFilters.append(tagFilter)

        // Warm up SQLite caches and prepared statements.
        for filter in searchFilters { _ = try repository.search(filter: filter) }
        _ = try analytics.snapshot(for: marchPeriod)
        _ = try analytics.snapshot(for: yearPeriod)

        var searchTimings: [Double] = []
        for _ in 0..<20 {
            for filter in searchFilters {
                let start = CACurrentMediaTime()
                let page = try repository.search(filter: filter)
                let elapsed = (CACurrentMediaTime() - start) * 1000
                searchTimings.append(elapsed)
                XCTAssertLessThanOrEqual(page.totalCount, 10_000)
            }
        }

        var statsTimings: [Double] = []
        for _ in 0..<20 {
            for period in [marchPeriod, yearPeriod] {
                let start = CACurrentMediaTime()
                let snapshot = try analytics.snapshot(for: period)
                let elapsed = (CACurrentMediaTime() - start) * 1000
                statsTimings.append(elapsed)
                XCTAssertGreaterThan(snapshot.transactionCount, 0)
                XCTAssertEqual(snapshot.incomeMinor - snapshot.expenseMinor, snapshot.netMinor)
            }
        }

        var listTimings: [Double] = []
        for _ in 0..<20 {
            let start = CACurrentMediaTime()
            let allDetails = try repository.allDetails(matching: SearchFilter(type: .expense))
            let groups = TimeGroupingBuilder.build(details: allDetails, grouping: .day)
            let elapsed = (CACurrentMediaTime() - start) * 1000
            listTimings.append(elapsed)
            XCTAssertEqual(groups.reduce(Int64(0)) { $0 + $1.expenseMinor },
                           allDetails.reduce(Int64(0)) { $0 + $1.transaction.amountMinor })
        }

        let searchP95 = p95(searchTimings)
        let statsP95 = p95(statsTimings)
        let listP95 = p95(listTimings)
        print(String(format: "[Benchmark] 10,000 rows — search P95 %.2f ms over %d queries; analytics P95 %.2f ms over %d queries",
                     searchP95, searchTimings.count, statsP95, statsTimings.count))
        print(String(format: "[Benchmark] 10,000 rows — allDetails + day grouping P95 %.2f ms over %d runs; search max %.2f ms; analytics max %.2f ms",
                     listP95, listTimings.count, searchTimings.max() ?? 0, statsTimings.max() ?? 0))
        XCTAssertLessThanOrEqual(searchP95, 300, "Search P95 target is 300ms at 10,000 rows")
        XCTAssertLessThanOrEqual(statsP95, 500, "Analytics P95 target is 500ms at 10,000 rows")
        XCTAssertLessThanOrEqual(listP95, 1000, "List grouping P95 target is 1000ms at 10,000 rows")

        // Keep the end-to-end list timer above for continuity, and isolate the
        // pure grouping cost so a query optimization cannot hide a regression
        // in the hierarchy builder.
        let groupingInput = try repository.allDetails(matching: SearchFilter(type: .expense))
        var groupingTimings: [Double] = []
        for _ in 0..<20 {
            let start = CACurrentMediaTime()
            let groups = TimeGroupingBuilder.build(details: groupingInput, grouping: .day)
            groupingTimings.append((CACurrentMediaTime() - start) * 1000)
            XCTAssertEqual(groups.reduce(Int64(0)) { $0 + $1.expenseMinor },
                           groupingInput.reduce(Int64(0)) { $0 + $1.transaction.amountMinor })
        }
        let groupingP95 = p95(groupingTimings)
        print(String(format: "[Benchmark] 10,000 rows — pure day grouping P95 %.2f ms; P50 %.2f ms",
                     groupingP95, p50(groupingTimings)))
        XCTAssertLessThanOrEqual(groupingP95, 500, "Pure grouping P95 target is 500ms at 10,000 rows")

        // Saving and exporting are measured last because they intentionally add
        // rows to the fixture. Drafts use the normal repository write path.
        var saveTimings: [Double] = []
        var savedIDs: [String] = []
        for index in 0..<20 {
            let draft = TransactionDraft(
                type: .expense, amountMinor: Int64(10_000 + index),
                transactionDate: "2026-03-11", categoryId: "cat-expense-breakfast",
                tagIds: ["tag-work"], merchant: "性能测试商户", note: "保存性能测试"
            )
            let start = CACurrentMediaTime()
            let saved = try repository.save(draft: draft)
            saveTimings.append((CACurrentMediaTime() - start) * 1000)
            savedIDs.append(saved.id)
        }
        var editTimings: [Double] = []
        for (index, id) in savedIDs.enumerated() {
            var draft = TransactionDraft(
                type: .expense, amountMinor: Int64(20_000 + index),
                transactionDate: "2026-03-12", categoryId: "cat-expense-lunch",
                tagIds: ["tag-family"], merchant: "性能测试商户", note: "编辑性能测试"
            )
            draft.amountMinor = Int64(20_000 + index)
            let start = CACurrentMediaTime()
            _ = try repository.save(draft: draft, editing: id)
            editTimings.append((CACurrentMediaTime() - start) * 1000)
        }
        let saveP95 = p95(saveTimings)
        let editP95 = p95(editTimings)

        var backupTimings: [Double] = []
        var validateTimings: [Double] = []
        var encodedSize = 0
        for _ in 0..<3 {
            let start = CACurrentMediaTime()
            let backup = try BackupService.makeBackup(manager: manager)
            let data = try BackupService.encode(backup)
            backupTimings.append((CACurrentMediaTime() - start) * 1000)
            encodedSize = data.count
            let validateStart = CACurrentMediaTime()
            _ = try BackupService.validate(data: data)
            validateTimings.append((CACurrentMediaTime() - validateStart) * 1000)
        }
        let backupP95 = p95(backupTimings)
        let validateP95 = p95(validateTimings)
        print(String(format: "[Benchmark] 10k rows — save P95 %.2f ms; edit P95 %.2f ms; backup+JSON encode P95 %.2f ms (%d bytes); JSON validate P95 %.2f ms",
                     saveP95, editP95, backupP95, encodedSize, validateP95))
        XCTAssertLessThanOrEqual(saveP95, 250, "Save P95 target is 250ms at 10,000 rows")
        XCTAssertLessThanOrEqual(editP95, 250, "Edit P95 target is 250ms at 10,000 rows")
        XCTAssertLessThanOrEqual(backupP95, 5_000, "Backup P95 target is 5s at 10,000 rows")
        XCTAssertLessThanOrEqual(validateP95, 5_000, "Backup validation P95 target is 5s at 10,000 rows")
    }
}
