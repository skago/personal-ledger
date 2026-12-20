import XCTest
import QuartzCore
import Darwin
import GRDB
@testable import PersonalLedger

/// P2 measurements. These run against isolated simulators/temporary files only.
/// RSS is the test process's peak RSS (ru_maxrss), so it includes XCTest and is
/// a conservative process-level number, not an Instruments app-only profile.
final class P2PerformanceAuditTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = try TestSupport.makeTemporaryDirectory(prefix: "PLP2Perf")
    }

    override func tearDownWithError() throws {
        if let root { try? FileManager.default.removeItem(at: root) }
    }

    private func maxRSSBytes() -> Int64 {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Int64(usage.ru_maxrss)
    }

    private static func seed(_ manager: DatabaseManager, count: Int) throws {
        guard count > 0 else { return }
        let now = LedgerDateFormat.now()
        let longNote = String(repeating: "长备注, \"引号\"\nEmoji 😀 / 繁體 ", count: 12)
        let expenseCategories = ["cat-expense-breakfast", "cat-expense-lunch",
                                 "cat-expense-dinner", "cat-expense-snack"]
        try manager.write { db in
            for index in 0..<count {
                let income = index % 11 == 0
                let type: TransactionType = income ? .income : .expense
                let currency: String
                let amount: Int64
                let rate: String?
                switch index % 10 {
                case 0:
                    currency = "USD"; amount = 10_000 + Int64(index % 97); rate = "7.2"
                case 1:
                    currency = "JPY"; amount = 1_500 + Int64(index % 97); rate = nil
                case 2:
                    currency = "KWD"; amount = 1_234 + Int64(index % 97); rate = "10"
                default:
                    currency = "CNY"; amount = 10_000 + Int64(index % 97); rate = nil
                }
                var baseAmount: Int64?
                var usedRate: String?
                var status: String
                if currency == "CNY" {
                    baseAmount = amount; usedRate = "1"; status = "converted"
                } else if let rate,
                          let converted = CurrencyMath.convert(amountMinor: amount,
                                                               originalCurrency: currency,
                                                               baseCurrency: "CNY",
                                                               rateText: rate) {
                    baseAmount = converted; usedRate = rate; status = "converted"
                } else {
                    baseAmount = nil; usedRate = nil; status = "unconverted"
                }
                let date = DateOnly(string: "2024-01-01")!.adding(days: index % 1100).string
                let note: String
                if index % 1000 == 0 {
                    note = longNote
                } else if index % 10 == 0 {
                    note = "备注 \(index), \"引号\"\n下一行 😀"
                } else {
                    note = "备注 \(index)"
                }
                var transaction = LedgerTransaction(
                    id: "p2perf-\(index)", type: type, amountMinor: amount,
                    transactionDate: date,
                    categoryId: income ? "cat-income-salary" : expenseCategories[index % expenseCategories.count],
                    merchant: index % 100 == 0 ? "商户, \"引号\"\n第二行" : "商户 \(index % 20)",
                    note: note, createdAt: now, updatedAt: now,
                    importBatchId: nil, sourceRecordId: nil
                )
                transaction.originalCurrency = currency
                transaction.baseCurrency = "CNY"
                transaction.baseAmountMinor = baseAmount
                transaction.exchangeRate = currency == "JPY" ? nil : usedRate
                transaction.rateSource = status == "converted" ? (currency == "CNY" ? "base" : "manual") : nil
                transaction.rateRecordedAt = status == "converted" ? now : nil
                transaction.conversionStatus = status
                try transaction.insert(db)
                if index % 5 == 0 {
                    try TransactionTagRecord(transactionId: transaction.id,
                                             tagId: index % 2 == 0 ? "tag-family" : "tag-work").insert(db)
                }
                if index % 37 == 0 {
                    try TransactionTagRecord(transactionId: transaction.id, tagId: "tag-fixed").insert(db)
                }
            }
        }
    }

    private func aggregate(_ manager: DatabaseManager) throws -> [String] {
        try manager.read { db in
            let rows = try Row.fetchAll(db, sql: """
                SELECT type, original_currency, conversion_status, COUNT(*) AS n,
                       SUM(amount_minor) AS original_sum,
                       COALESCE(SUM(base_amount_minor), 0) AS base_sum
                FROM transactions
                GROUP BY type, original_currency, conversion_status
                ORDER BY type, original_currency, conversion_status
                """)
            return rows.map { row in
                [
                    row["type"] as String, row["original_currency"] as String? ?? "",
                    row["conversion_status"] as String? ?? "", String(row["n"] as Int),
                    String(row["original_sum"] as Int64), String(row["base_sum"] as Int64)
                ].joined(separator: "|")
            }
        }
    }

    func testCSVExportAndImportScaleTimingsAndMetadataTotals() throws {
        print(String(format: "[P2Perf] process baseline maxRSS %.1f MiB",
                     Double(maxRSSBytes()) / 1_048_576))
        for count in [0, 100, 10_000, 50_000] {
            let directory = root.appendingPathComponent("scale-\(count)", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let source = try DatabaseManager(url: directory.appendingPathComponent("source.sqlite"))
            let seedStart = CACurrentMediaTime()
            try Self.seed(source, count: count)
            let seedSeconds = CACurrentMediaTime() - seedStart

            let before = try aggregate(source)
            let exportStart = CACurrentMediaTime()
            let details = try TransactionRepository(manager: source)
                .allDetails(matching: SearchFilter(sort: .dateAsc))
            let csv = CSVExportService.makeCSV(details: details)
            let exportSeconds = CACurrentMediaTime() - exportStart
            XCTAssertEqual(details.count, count)
            XCTAssertEqual(Array(csv.prefix(3)), [0xEF, 0xBB, 0xBF])

            var analyzeSeconds = 0.0
            var executeSeconds = 0.0
            var after: [String] = []
            if count > 0 {
                let target = try DatabaseManager(url: directory.appendingPathComponent("target.sqlite"))
                let importService = ImportService(manager: target)
                let importStart = CACurrentMediaTime()
                let text = try CSVCodec.decodeText(csv)
                let table = try TabularFile.make(fileName: "export-\(count).csv", format: .csv,
                                                 rawRows: try CSVCodec.parse(text: text))
                let mapping = ImportColumnMapping.guessed(headers: table.headers)
                let analysis = try importService.analyze(table: table, mapping: mapping)
                analyzeSeconds = CACurrentMediaTime() - importStart
                XCTAssertEqual(analysis.validCount, count)
                XCTAssertEqual(analysis.invalidCount, 0)
                XCTAssertEqual(analysis.certainDuplicateCount, 0)
                let executeStart = CACurrentMediaTime()
                let report = try importService.execute(analysis, skippingPossibleDuplicates: true,
                                                       excludingInvalid: true)
                executeSeconds = CACurrentMediaTime() - executeStart
                XCTAssertEqual(report.importedCount, count)
                XCTAssertEqual(try TransactionRepository(manager: target).totalCount(), count)
                after = try aggregate(target)
                XCTAssertEqual(after, before, "CSV round trip changed currency/type totals at \(count) rows")
            } else {
                XCTAssertEqual(try TransactionRepository(manager: source).totalCount(), 0)
            }
            print(String(format: "[P2Perf] rows=%d seed=%.3fs export=%.3fs csv=%.2f MiB analyze=%.3fs execute=%.3fs maxRSS=%.1f MiB",
                         count, seedSeconds, exportSeconds, Double(csv.count) / 1_048_576,
                         analyzeSeconds, executeSeconds, Double(maxRSSBytes()) / 1_048_576))
        }
    }

    /// Simulates the view's `Task.detached` pattern with a 10 ms heartbeat on
    /// the main actor. The main actor must remain responsive while 50k CSV data
    /// is parsed and validated off it.
    @MainActor
    func testLargeCSVParsingAndAnalysisLeavesMainActorResponsive() async throws {
        let directory = root.appendingPathComponent("heartbeat", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let source = try DatabaseManager(url: directory.appendingPathComponent("source.sqlite"))
        try await Task.detached(priority: .userInitiated) {
            try Self.seed(source, count: 50_000)
        }.value
        let exportData = try await Task.detached(priority: .userInitiated) { () -> Data in
            let details = try TransactionRepository(manager: source)
                .allDetails(matching: SearchFilter(sort: .dateAsc))
            return CSVExportService.makeCSV(details: details)
        }.value
        let target = try DatabaseManager(url: directory.appendingPathComponent("target.sqlite"))
        let service = ImportService(manager: target)
        var maxGap: TimeInterval = 0
        let ticker = Task { @MainActor in
            var last = CACurrentMediaTime()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 10_000_000)
                let now = CACurrentMediaTime()
                maxGap = max(maxGap, now - last)
                last = now
            }
        }
        await Task.yield()
        let start = CACurrentMediaTime()
        let analysis = try await Task.detached(priority: .userInitiated) {
            let text = try CSVCodec.decodeText(exportData)
            let table = try TabularFile.make(fileName: "heartbeat.csv", format: .csv,
                                             rawRows: try CSVCodec.parse(text: text))
            return try service.analyze(table: table, mapping: .guessed(headers: table.headers))
        }.value
        let report = try await Task.detached(priority: .userInitiated) {
            try service.execute(analysis, skippingPossibleDuplicates: true, excludingInvalid: true)
        }.value
        let elapsed = CACurrentMediaTime() - start
        ticker.cancel()
        _ = await ticker.value
        XCTAssertEqual(analysis.validCount, 50_000)
        XCTAssertEqual(report.importedCount, 50_000)
        print(String(format: "[P2Perf] heartbeat parse+analyze+transactional import 50k=%.3fs maxMainActorGap=%.1f ms",
                     elapsed, maxGap * 1000))
        XCTAssertLessThan(maxGap, 0.25, "CSV work must not synchronously block the main actor")
    }
}
