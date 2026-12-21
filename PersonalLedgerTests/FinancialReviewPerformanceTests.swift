import XCTest
import QuartzCore
import GRDB
@testable import PersonalLedger

final class FinancialReviewPerformanceTests: XCTestCase {
    private let asOf = DateOnly(string: "2026-12-21")!
    private let anchor = DateOnly(string: "2026-11-15")!
    private let counts = [1_000, 10_000, 50_000]
    private let anchors = ["2026-11", "2026-10", "2026-09", "2026-08",
                           "2026-07", "2026-06"]

    private let expenseCategories = [
        "cat-expense-breakfast", "cat-expense-lunch", "cat-expense-dinner",
        "cat-expense-snack", "cat-expense-bus", "cat-expense-metro",
        "cat-expense-taxi", "cat-expense-daily", "cat-expense-clothes",
        "cat-expense-digital", "cat-expense-rent", "cat-expense-utilities"
    ]

    private func seedPerformanceRows(_ manager: DatabaseManager, count: Int) throws {
        let start = DateOnly(string: "2024-01-01")!
        let end = DateOnly(string: "2026-11-30")!
        let totalDays = start.days(to: end) + 1
        try manager.write { db in
            for index in 0..<count {
                let isIncome = index % 20 == 0
                let date = start.adding(days: (index * totalDays) / count).string
                let amount = isIncome
                    ? Int64(800_000 + (index % 7) * 100_000)
                    : Int64(100 + (index * 37 % 50_000))
                let category = isIncome ? "cat-income-salary"
                    : self.expenseCategories[index % self.expenseCategories.count]
                let transaction = LedgerTransaction(
                    id: String(format: "p411perf-%06d", index),
                    type: isIncome ? .income : .expense,
                    amountMinor: amount,
                    transactionDate: date,
                    categoryId: category,
                    merchant: nil,
                    note: nil,
                    createdAt: "2024-01-01T00:00:00.000Z",
                    updatedAt: "2024-01-01T00:00:00.000Z",
                    importBatchId: nil,
                    sourceRecordId: nil,
                    originalCurrency: "CNY",
                    baseCurrency: "CNY",
                    baseAmountMinor: amount,
                    exchangeRate: "1",
                    rateSource: "base",
                    rateRecordedAt: "2024-01-01T00:00:00.000Z",
                    conversionStatus: "converted"
                )
                try transaction.insert(db)
            }
        }
    }

    private func percentile(_ values: [Double], _ p: Double) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let rank = Int(ceil(Double(sorted.count) * p)) - 1
        return sorted[min(sorted.count - 1, max(0, rank))]
    }

    private func measure(_ block: () throws -> Void, samples: Int) throws -> [Double] {
        var values: [Double] = []
        values.reserveCapacity(samples)
        for _ in 0..<samples {
            let start = CACurrentMediaTime()
            try block()
            values.append((CACurrentMediaTime() - start) * 1000)
        }
        return values
    }

    private func traced<T>(_ manager: DatabaseManager,
                           _ body: @escaping (Database) throws -> T) throws -> (result: T, statements: Int) {
        var count = 0
        let result = try manager.read { db in
            db.trace { _ in count += 1 }
            defer { db.trace(nil) }
            return try body(db)
        }
        return (result, count)
    }

    private func number(_ value: Double) -> String {
        String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    func testOneThousandTenThousandFiftyThousandRows() throws {
        for count in counts {
            let manager = try DatabaseManager(inMemory: true)
            try seedPerformanceRows(manager, count: count)
            XCTAssertEqual(try TransactionRepository(manager: manager).totalCount(), count)
            let repository = FinancialReviewRepository(manager: manager)

            let firstStart = CACurrentMediaTime()
            let firstReport = try repository.report(anchor: anchor, asOf: asOf)
            let firstMilliseconds = (CACurrentMediaTime() - firstStart) * 1000
            XCTAssertEqual(firstReport.totals.includedRecordCount, firstReport.totals.allRecordCount)
            XCTAssertGreaterThan(firstReport.totals.expenseMinor, 0)

            for _ in 0..<3 { _ = try repository.report(anchor: anchor, asOf: asOf) }
            let repeated = try measure({
                _ = try repository.report(anchor: anchor, asOf: asOf)
            }, samples: 30)
            var switching: [Double] = []
            for _ in 0..<4 {
                for key in anchors {
                    let month = DateOnly(string: key + "-15")!
                    let switchStart = CACurrentMediaTime()
                    _ = try repository.report(anchor: month, asOf: asOf)
                    switching.append((CACurrentMediaTime() - switchStart) * 1000)
                }
            }
            let streakTimings = try measure({
                _ = try repository.streakInsight(anchor: anchor, asOf: asOf)
            }, samples: 30)
            let query = try XCTUnwrap(firstReport.categories.first?.currentBillsQuery)
            let billTimings = try measure({
                _ = try repository.relatedBills(query, limit: 50, offset: 0)
            }, samples: 30)

            let reportCount = try traced(manager) {
                try FinancialReviewRepository.loadReport($0, anchor: self.anchor, asOf: self.asOf)
            }.statements
            let streakCount = try traced(manager) {
                try FinancialReviewRepository.loadStreakOutcome($0, anchor: self.anchor, asOf: self.asOf)
            }.statements
            let billCount = try traced(manager) {
                try TransactionRepository.searchEligiblePage($0, filter: query.searchFilter,
                                                              limit: 50, offset: 0)
            }.statements

            let repeatedFlat = repeated
            let switchingFlat = switching
            let streakFlat = streakTimings
            let billsFlat = billTimings
            print("P411_PERF {\"rows\":\(count),\"first_ms\":\(number(firstMilliseconds))," +
                  "\"repeat_p50_ms\":\(number(percentile(repeatedFlat, 0.50)))," +
                  "\"repeat_p95_ms\":\(number(percentile(repeatedFlat, 0.95)))," +
                  "\"switch_p50_ms\":\(number(percentile(switchingFlat, 0.50)))," +
                  "\"switch_p95_ms\":\(number(percentile(switchingFlat, 0.95)))," +
                  "\"streak_p50_ms\":\(number(percentile(streakFlat, 0.50)))," +
                  "\"streak_p95_ms\":\(number(percentile(streakFlat, 0.95)))," +
                  "\"bills_p50_ms\":\(number(percentile(billsFlat, 0.50)))," +
                  "\"bills_p95_ms\":\(number(percentile(billsFlat, 0.95)))," +
                  "\"repeat_samples\":\(repeated.count)," +
                  "\"switch_samples\":\(switching.count),\"streak_samples\":\(streakTimings.count)," +
                  "\"bills_samples\":\(billTimings.count)," +
                  "\"report_statements\":\(reportCount),\"streak_statements\":\(streakCount)," +
                  "\"bill_statements\":\(billCount)}")

            XCTAssertGreaterThan(switching.count, 0)
            XCTAssertGreaterThan(streakTimings.count, 0)
            XCTAssertGreaterThan(billTimings.count, 0)
        }
    }
}
