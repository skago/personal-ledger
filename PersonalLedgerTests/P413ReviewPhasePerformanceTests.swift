import XCTest
import QuartzCore
@testable import PersonalLedger

/// P4.1.3: splits report time into the database query, category aggregation,
/// change-insight and streak calculations using the DEBUG-only timing
/// recorder. Samples are independent full report calls, 20 per size, after
/// three warm-up calls; p50/p95 use the nearest-rank method.
final class P413ReviewPhasePerformanceTests: XCTestCase {
    private let asOf = DateOnly(string: "2026-12-21")!
    private let anchor = DateOnly(string: "2026-11-15")!
    private let counts = [1_000, 10_000, 50_000]

    private let expenseCategories = [
        "cat-expense-breakfast", "cat-expense-lunch", "cat-expense-dinner",
        "cat-expense-snack", "cat-expense-bus", "cat-expense-metro",
        "cat-expense-taxi", "cat-expense-daily", "cat-expense-clothes",
        "cat-expense-digital", "cat-expense-rent", "cat-expense-utilities"
    ]

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: "reviewPerfTrace")
        UserDefaults.standard.removeObject(forKey: "reviewScenario")
        super.tearDown()
    }

    private func seed(_ manager: DatabaseManager, count: Int) throws {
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
                    id: String(format: "p413phase-%06d", index),
                    type: isIncome ? .income : .expense,
                    amountMinor: amount, transactionDate: date, categoryId: category,
                    merchant: nil, note: nil,
                    createdAt: "2024-01-01T00:00:00.000Z",
                    updatedAt: "2024-01-01T00:00:00.000Z",
                    importBatchId: nil, sourceRecordId: nil,
                    originalCurrency: "CNY", baseCurrency: "CNY",
                    baseAmountMinor: amount, exchangeRate: "1", rateSource: "base",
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

    private func number(_ value: Double) -> String {
        String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    private func phaseValues(_ events: [[String: Any]]) -> [String: [Double]] {
        var result: [String: [Double]] = [:]
        for event in events {
            guard let name = event["name"] as? String,
                  let milliseconds = event["milliseconds"] as? Double else { continue }
            result[name, default: []].append(milliseconds)
        }
        return result
    }

    func testPhaseBreakdownForOneThousandTenThousandAndFiftyThousandRows() throws {
        for count in counts {
            let manager = try DatabaseManager(inMemory: true)
            try seed(manager, count: count)
            let repository = FinancialReviewRepository(manager: manager)
            for _ in 0..<3 { _ = try repository.report(anchor: anchor, asOf: asOf) }

            UserDefaults.standard.set(true, forKey: "reviewPerfTrace")
            UserDefaults.standard.set("performance\(count)", forKey: "reviewScenario")
            FinancialReviewTimingRecorder.reset()
            var totals: [Double] = []
            for _ in 0..<20 {
                let start = CACurrentMediaTime()
                _ = try repository.report(anchor: anchor, asOf: asOf)
                totals.append((CACurrentMediaTime() - start) * 1000)
            }
            let phases = phaseValues(FinancialReviewTimingRecorder.snapshot())
            try XCTUnwrap(phases["report-db-query"], "db query phase missing")
            let names = ["report-db-query", "report-aggregation", "report-insight", "report-streak"]
            let phaseJSON = names.map { name in
                let values = phases[name] ?? []
                return "\"\(name)\":{\"p50_ms\":\(number(percentile(values, 0.50)))," +
                       "\"p95_ms\":\(number(percentile(values, 0.95))),\"n\":\(values.count)}"
            }.joined(separator: ",")
            print("P413_PHASE_PERF {\"rows\":\(count),\"total_p50_ms\":\(number(percentile(totals, 0.50)))," +
                  "\"total_p95_ms\":\(number(percentile(totals, 0.95)))," +
                  "\"samples\":\(totals.count),\(phaseJSON)}")
        }
    }
}
