import XCTest
import QuartzCore
@testable import PersonalLedger

final class PerformanceTests: XCTestCase {
    private var manager: DatabaseManager!
    private var repository: TransactionRepository!
    private var analytics: AnalyticsRepository!

    private let expenseLeaves = [
        "cat-expense-breakfast", "cat-expense-lunch", "cat-expense-dinner", "cat-expense-snack",
        "cat-expense-bus", "cat-expense-metro", "cat-expense-taxi", "cat-expense-daily",
        "cat-expense-clothes", "cat-expense-digital", "cat-expense-rent", "cat-expense-utilities",
        "cat-expense-fun", "cat-expense-health", "cat-expense-education", "cat-expense-other"
    ]
    private let notes = ["午餐", "地铁通勤", "咖啡", "周末聚餐", "家庭日用品", "房租", "工资入账", "电影", "买书", "打车回家"]
    private let merchants = ["公司食堂", "地铁", "咖啡店", "餐馆", "超市", "房东", "公司", "电影院", "书店", "出租车"]

    override func setUpWithError() throws {
        manager = try DatabaseManager(inMemory: true)
        repository = TransactionRepository(manager: manager)
        analytics = AnalyticsRepository(manager: manager)
        let start = DateOnly(string: "2024-01-01")!
        let expenseLeaves = self.expenseLeaves
        let merchants = self.merchants
        let notes = self.notes
        // Bulk fixture in a single SQLite transaction; this measures queries,
        // not ten thousand individual UI save interactions.
        try manager.write { db in
            for index in 0..<10_000 {
                let income = index % 17 == 0
                let category = income ? "cat-income-salary" : expenseLeaves[index % expenseLeaves.count]
                let date = start.adding(days: index % 1096).string
                let amount: Int64 = income ? Int64(500_000 + (index % 9) * 50_000)
                    : Int64(500 + (index * 37 % 50_000))
                let transaction = LedgerTransaction(
                    id: "bench-\(String(format: "%05d", index))",
                    type: income ? .income : .expense,
                    amountMinor: amount,
                    transactionDate: date,
                    categoryId: category,
                    merchant: income ? "公司" : merchants[index % merchants.count],
                    note: income ? "月度工资" : notes[index % notes.count],
                    createdAt: "2026-01-01T00:00:00.000Z",
                    updatedAt: "2026-01-01T00:00:00.000Z",
                    importBatchId: nil,
                    sourceRecordId: nil
                )
                try transaction.insert(db)
                if index % 6 == 0 {
                    try TransactionTagRecord(
                        transactionId: transaction.id,
                        tagId: index % 12 == 0 ? "tag-family" : "tag-work"
                    ).insert(db)
                }
            }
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
    }
}
