#if DEBUG
import Foundation
import GRDB

/// Deterministic 10,000-row fixture used only by Debug performance tests.
/// UI tests opt in with `-seedPerformance YES`; production launches never
/// compile this file and normal UI-test data is unchanged.
enum PerformanceFixtureSeeder {
    static let transactionCount = 10_000
    static let tagLinkCount = 1_667

    private static let expenseLeaves = [
        "cat-expense-breakfast", "cat-expense-lunch", "cat-expense-dinner", "cat-expense-snack",
        "cat-expense-bus", "cat-expense-metro", "cat-expense-taxi", "cat-expense-daily",
        "cat-expense-clothes", "cat-expense-digital", "cat-expense-rent", "cat-expense-utilities",
        "cat-expense-fun", "cat-expense-health", "cat-expense-education", "cat-expense-other"
    ]
    private static let notes = [
        "午餐", "地铁通勤", "咖啡", "周末聚餐", "家庭日用品", "房租",
        "工资入账", "电影", "买书", "打车回家"
    ]
    private static let merchants = [
        "公司食堂", "地铁", "咖啡店", "餐馆", "超市", "房东", "公司", "电影院", "书店", "出租车"
    ]

    static func seedIfNeeded(manager: DatabaseManager) throws {
        let isEmpty = try manager.read { db in
            try LedgerTransaction.fetchCount(db) == 0
        }
        guard isEmpty else { return }
        try manager.write { db in
            try insertFixture(into: db)
        }
    }

    /// Unit benchmarks pass a fixed anchor so their date-specific queries are
    /// deterministic. The UI fixture follows the device day, keeping its
    /// default current-month/year ranges populated whenever the test runs.
    static func insertFixture(into db: Database, start fixedStart: DateOnly? = nil) throws {
        let start = fixedStart ?? DateOnly.today().adding(days: -1095)
        for index in 0..<transactionCount {
            let income = index % 17 == 0
            let category = income
                ? "cat-income-salary"
                : expenseLeaves[index % expenseLeaves.count]
            let date = start.adding(days: index % 1096).string
            let amount: Int64 = income
                ? Int64(500_000 + (index % 9) * 50_000)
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
}
#endif
