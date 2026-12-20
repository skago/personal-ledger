import XCTest
@testable import PersonalLedger

/// P2.5 independent-review regressions. The first run of these tests was made
/// before the fixes to record the failing behaviour; see
/// docs/product/P2.5-REVIEW-FIX.md.
final class P25ReviewRegressionTests: XCTestCase {
    private var directory: URL!
    private var manager: DatabaseManager!
    private var service: ImportService!

    override func setUpWithError() throws {
        directory = try TestSupport.makeTemporaryDirectory(prefix: "PLP25Review")
        manager = try DatabaseManager(url: directory.appendingPathComponent("ledger.sqlite"))
        service = ImportService(manager: manager)
    }

    override func tearDownWithError() throws {
        manager = nil
        service = nil
        if let directory { try? FileManager.default.removeItem(at: directory) }
    }

    private func table(_ rows: [[String]], name: String = "review.csv") throws -> TabularFile {
        try TabularFile.make(fileName: name, format: .csv, rawRows: rows)
    }

    private func amountAnalysis(_ raw: String, currency: String) throws -> ImportAnalysis {
        let table = try table([
            ["日期", "类型", "原始金额", "原始币种"],
            ["2026-03-01", "支出", raw, currency]
        ])
        return try service.analyze(table: table, mapping: .guessed(headers: table.headers))
    }

    private func baseAmountAnalysis(_ raw: String) throws -> ImportAnalysis {
        let table = try table([
            ["日期", "类型", "原始金额", "原始币种", "基准币种", "基准金额"],
            ["2026-03-01", "支出", "10.00", "USD", "CNY", raw]
        ])
        return try service.analyze(table: table, mapping: .guessed(headers: table.headers))
    }

    private func simpleTable(id: String? = nil, source: String? = nil,
                             amount: String = "12.34", date: String = "2026-04-01",
                             type: String = "支出", name: String = "review.csv") throws -> TabularFile {
        var headers = ["日期", "类型", "原始金额", "原始币种"]
        var row = [date, type, amount, "CNY"]
        if let id { headers.append("记录ID"); row.append(id) }
        if let source { headers.append("来源ID"); row.append(source) }
        return try table([headers, row], name: name)
    }

    private func analyze(_ table: TabularFile) throws -> ImportAnalysis {
        try service.analyze(table: table, mapping: .guessed(headers: table.headers))
    }

    private func count() throws -> Int {
        try TransactionRepository(manager: manager).totalCount()
    }

    private func writeCSV(_ text: String, name: String) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try Data(text.utf8).write(to: url)
        return url
    }

    // MARK: - 1. Strict CSV amount parsing

    func testCSVAmountAcceptsOnlyUnambiguousWesternDecimalAndValidThousands() throws {
        let valid: [(raw: String, currency: String, expected: Int64)] = [
            ("100.00", "CNY", 10_000),
            ("1,234.56", "CNY", 123_456),
            ("1,234", "CNY", 123_400),
            ("1.234", "KWD", 1_234),
            ("9999999999.99", "CNY", Money.maxMinor)
        ]
        for item in valid {
            let analysis = try amountAnalysis(item.raw, currency: item.currency)
            XCTAssertEqual(analysis.validCount, 1,
                           "\(item.raw) \(item.currency) should be a valid amount: \(analysis.issues.map(\.message))")
            XCTAssertEqual(analysis.validRows.first?.amountMinor, item.expected,
                           "\(item.raw) \(item.currency) must not change value or round")
        }
    }

    func testCSVAmountRejectsMalformedAmbiguousSignedAndOutOfPrecisionValues() throws {
        let invalid: [(raw: String, currency: String)] = [
            ("12,34", "CNY"),
            ("1.234,56", "CNY"),
            ("1 234,56", "CNY"),
            ("1e3", "CNY"),
            ("12abc34", "CNY"),
            ("12-34", "CNY"),
            ("--100", "CNY"),
            ("+100.00", "CNY"),
            ("-100.00", "CNY"),
            ("1,2,3", "CNY"),
            ("100..00", "CNY"),
            ("1,,234", "CNY"),
            ("1,234.", "CNY"),
            (".50", "CNY"),
            ("100.", "CNY"),
            ("NaN", "CNY"),
            ("Infinity", "CNY"),
            ("1e-3", "CNY"),
            ("100.001", "CNY"),
            ("100.50", "JPY"),
            ("", "CNY"),
            ("0.00", "CNY"),
            ("999999999999999999999999999999", "CNY")
        ]
        for item in invalid {
            let analysis = try amountAnalysis(item.raw, currency: item.currency)
            XCTAssertEqual(analysis.validCount, 0,
                           "\(item.raw) \(item.currency) must be rejected, not reparsed")
            XCTAssertEqual(analysis.invalidCount, 1)
            XCTAssertEqual(analysis.issues.first?.rowNumber, 1)
            XCTAssertEqual(analysis.issues.first?.rawValue, item.raw)
            XCTAssertEqual(analysis.issues.first?.field, "原始金额")
            XCTAssertEqual(analysis.issues.first?.kind, "原始金额无效")
            XCTAssertFalse((analysis.issues.first?.message ?? "").isEmpty)
        }
    }

    func testStrictAmountParserReportsTypedReasonsAndDoesNotUseFloatingPoint() throws {
        XCTAssertEqual(try CSVAmountParser.parse("1,234.56", fractionDigits: 2), 123_456)
        XCTAssertThrowsError(try CSVAmountParser.parse("12,34", fractionDigits: 2)) { error in
            XCTAssertEqual(error as? CSVAmountParseError, .invalidThousandsGrouping)
        }
        XCTAssertThrowsError(try CSVAmountParser.parse("1e3", fractionDigits: 2)) { error in
            XCTAssertEqual(error as? CSVAmountParseError, .scientificNotation)
        }
        XCTAssertThrowsError(try CSVAmountParser.parse("12-34", fractionDigits: 2)) { error in
            XCTAssertEqual(error as? CSVAmountParseError, .signNotAllowed)
        }
        XCTAssertThrowsError(try CSVAmountParser.parse("12abc34", fractionDigits: 2)) { error in
            XCTAssertEqual(error as? CSVAmountParseError, .invalidCharacter("a"))
        }
        XCTAssertThrowsError(try CSVAmountParser.parse("100.50", fractionDigits: 0)) { error in
            XCTAssertEqual(error as? CSVAmountParseError, .fractionTooManyDigits(allowed: 0))
        }
        let values: [(String, Int, Int64)] = [
            ("100.00", 2, 10_000), ("1,234.56", 2, 123_456),
            ("1500", 0, 1_500), ("1.234", 3, 1_234), ("10000", 0, 10_000)
        ]
        for (raw, digits, expected) in values {
            XCTAssertEqual(try CSVAmountParser.parse(raw, fractionDigits: digits), expected)
        }
    }

    func testCSVBaseAmountUsesTheSameStrictParser() throws {
        let invalid = ["12,34", "1e3", "12abc34", "--100", "1,2,3", "100.001"]
        for raw in invalid {
            let analysis = try baseAmountAnalysis(raw)
            XCTAssertEqual(analysis.validCount, 0, "base amount \(raw) must be rejected")
            XCTAssertEqual(analysis.invalidCount, 1)
            XCTAssertEqual(analysis.issues.first?.rawValue, raw)
            XCTAssertEqual(analysis.issues.first?.field, "基准金额")
            XCTAssertEqual(analysis.issues.first?.kind, "基准金额无效")
        }
        let valid = try baseAmountAnalysis("1,234.56")
        XCTAssertEqual(valid.validCount, 1)
        XCTAssertEqual(valid.validRows.first?.baseAmountMinor, 123_456)
    }

    // MARK: - 2. Malformed CSV quoting is a file-level error, never a partial import

    func testMalformedCSVQuotesAreRejectedBeforeAnyDatabaseWrite() throws {
        let header = "日期,类型,原始金额,原始币种,备注"
        let cases: [(String, String)] = [
            ("unclosed-quote.csv",
             "\(header)\r\n2026-10-10,支出,10.00,CNY,\"午餐\r\n2026-10-11,支出,20.00,CNY,晚餐\r\n"),
            ("quote-in-unquoted.csv",
             "\(header)\n2026-10-10,支出,10.00,CNY,午\"餐\n"),
            ("char-after-quote.csv",
             "\(header)\n2026-10-10,支出,10.00,CNY,\"午餐\"x\n"),
            ("space-and-char-after-quote.csv",
             "\(header)\n2026-10-10,支出,10.00,CNY,\"午餐\" x\n")
        ]
        for (name, text) in cases {
            let url = try writeCSV(text, name: name)
            let before = try count()
            var caught: Error?
            do {
                let loaded = try TabularFile.load(url: url)
                let mapping = ImportColumnMapping.guessed(headers: loaded.headers)
                let analysis = try service.analyze(table: loaded, mapping: mapping)
                if analysis.validCount > 0 && analysis.invalidCount == 0 {
                    _ = try service.execute(analysis, skippingPossibleDuplicates: false,
                                            excludingInvalid: true)
                }
            } catch {
                caught = error
            }
            XCTAssertNotNil(caught, "\(name) must fail before import instead of swallowing later rows")
            XCTAssertEqual(try count(), before, "\(name) must not write any ledger row")
            XCTAssertEqual(try service.recentBatches().count, 0,
                           "\(name) must not create an import batch")
        }
    }

    func testValidQuotesCommasNewlinesAndAllLineEndingsStillParse() throws {
        let expected: [[String]] = [
            ["a", "b"],
            ["1", "x,y"],
            ["2", "line1\nline2"],
            ["3", "quote \"inside\""]
        ]
        for terminator in ["\r\n", "\n", "\r"] {
            let text = ["a,b", "1,\"x,y\"", "2,\"line1\nline2\"", "3,\"quote \"\"inside\"\"\""]
                .joined(separator: terminator) + terminator
            XCTAssertEqual(try CSVCodec.parse(text: text), expected,
                           "valid CSV must stay compatible with terminator \(terminator.debugDescription)")
        }
    }

    func testMalformedQuotesExposeLogicalRecordAndPhysicalLine() throws {
        let header = "日期,类型,原始金额,原始币种,备注"
        let unclosed = "\(header)\r\n2026-10-10,支出,10.00,CNY,\"午餐\r\n2026-10-11,支出,20.00,CNY,晚餐\r\n"
        let inUnquoted = "\(header)\n2026-10-10,支出,10.00,CNY,午\"餐\n"
        let afterQuote = "\(header)\n2026-10-10,支出,10.00,CNY,\"午餐\"x\n"
        let cases: [(String, CSVCodec.ParseError.Kind, Int, Int)] = [
            (unclosed, .unterminatedQuote, 2, 2),
            (inUnquoted, .quoteInUnquotedField, 2, 2),
            (afterQuote, .invalidCharacterAfterClosingQuote, 2, 2)
        ]
        for (text, kind, record, line) in cases {
            XCTAssertThrowsError(try CSVCodec.parse(text: text)) { error in
                let parseError = error as? CSVCodec.ParseError
                XCTAssertEqual(parseError?.kind, kind)
                XCTAssertEqual(parseError?.recordNumber, record)
                XCTAssertEqual(parseError?.physicalLine, line)
                XCTAssertTrue(parseError?.detail.contains("第 2 个逻辑记录") == true)
                XCTAssertTrue(parseError?.detail.contains("已停止导入") == true)
            }
        }
    }

    // MARK: - 3. Header names stay globally unique

    func testHeaderDeduplicationNeverLeavesDuplicateNames() throws {
        let cases: [[String]] = [
            ["A", "A", "A (2)"],
            ["A", "A (2)", "A"],
            ["金额", "金额", "金额 (2)"],
            ["", "列 1", "列 1 (2)"],
            ["日期", "日期", "date", "date", "收支类型", "类型", "金额", "amount", "金额 (2)"]
        ]
        for headers in cases {
            let rows = [headers, Array(repeating: "1", count: headers.count)]
            let table = try table(rows)
            XCTAssertEqual(table.headers.count, headers.count, "no column may disappear")
            XCTAssertEqual(Set(table.headers).count, table.headers.count,
                           "headers must be globally unique for \(headers): \(table.headers)")
            XCTAssertFalse(table.headers.contains(""))
        }
    }

    func testDuplicateHeadersDoNotCrashAnalysisAndTheUserCanStillChooseColumns() throws {
        let table = try table([
            ["日期", "日期", "类型", "类型", "原始金额", "原始金额", "原始币种", "原始币种"],
            ["2026-03-01", "2026-03-02", "支出", "支出", "12.34", "99.99", "CNY", "CNY"]
        ])
        let mapping = ImportColumnMapping.guessed(headers: table.headers)
        XCTAssertEqual(mapping.date, "日期")
        XCTAssertEqual(mapping.type, "类型")
        XCTAssertEqual(mapping.amount, "原始金额")
        XCTAssertEqual(mapping.currency, "原始币种")
        XCTAssertEqual(Set(mapping.mappedColumns).count, mapping.mappedColumns.count)
        let analysis = try service.analyze(table: table, mapping: mapping)
        XCTAssertEqual(analysis.validCount, 1)
        XCTAssertEqual(analysis.validRows.first?.amountMinor, 1_234)
    }

    // MARK: - 4. Identity and source IDs are not interchangeable

    func testSameSourceIDWithDifferentContentIsNotACertainDuplicate() throws {
        let existing = try TestSupport.addTransaction(manager: manager, amount: 3_000,
                                                      date: "2024-01-01")
        try manager.write { db in
            try db.execute(sql: "UPDATE transactions SET source_record_id = ? WHERE id = ?",
                           arguments: ["10001", existing.id])
        }
        let imported = try simpleTable(source: "10001", amount: "500.00", date: "2025-03-01")
        let analysis = try analyze(imported)
        XCTAssertEqual(analysis.validCount, 1)
        XCTAssertEqual(analysis.certainDuplicateCount, 0,
                       "a third-party source ID without source identity is only a hint")
        XCTAssertEqual(analysis.duplicateCount, 1)
        XCTAssertTrue(analysis.validRows[0].isDuplicate)
        XCTAssertFalse(analysis.validRows[0].isCertainDuplicate)
        XCTAssertFalse(analysis.validRows[0].isConflict)
        XCTAssertEqual(analysis.conflictCount, 0)
        XCTAssertEqual(analysis.importableCount(skippingPossibleDuplicates: false), 1)
        let report = try service.execute(analysis, skippingPossibleDuplicates: false,
                                         excludingInvalid: true)
        XCTAssertEqual(report.importedCount, 1)
        XCTAssertEqual(try count(), 2)
    }

    func testSameSourceIDInsideOneFileIsOnlySuspectedNotCertain() throws {
        let table = try table([
            ["日期", "类型", "原始金额", "原始币种", "来源ID"],
            ["2026-04-01", "支出", "10.00", "CNY", "same"],
            ["2026-04-02", "支出", "20.00", "CNY", "same"]
        ])
        let analysis = try analyze(table)
        XCTAssertEqual(analysis.validCount, 2)
        XCTAssertEqual(analysis.certainDuplicateCount, 0)
        XCTAssertEqual(analysis.duplicateCount, 1)
        XCTAssertFalse(analysis.validRows[1].isCertainDuplicate)
        XCTAssertFalse(analysis.validRows[1].isConflict)
        XCTAssertEqual(analysis.importableCount(skippingPossibleDuplicates: false), 2)
    }

    func testInternalRecordIDWithDifferentContentIsConflictNotCertainDuplicate() throws {
        let existing = try TestSupport.addTransaction(manager: manager, amount: 1_000,
                                                      date: "2026-03-01")
        try manager.write { db in
            try db.execute(sql: "UPDATE transactions SET id = ? WHERE id = ?",
                           arguments: ["stable-conflict", existing.id])
        }
        let imported = try simpleTable(id: "stable-conflict", amount: "500.00", date: "2025-03-01")
        let analysis = try analyze(imported)
        XCTAssertEqual(analysis.validCount, 1)
        XCTAssertEqual(analysis.certainDuplicateCount, 0)
        XCTAssertEqual(analysis.duplicateCount, 1)
        XCTAssertTrue(analysis.validRows[0].isDuplicate)
        XCTAssertFalse(analysis.validRows[0].isCertainDuplicate)
        XCTAssertTrue(analysis.validRows[0].isConflict)
        XCTAssertEqual(analysis.conflictCount, 1)
        XCTAssertEqual(analysis.possibleDuplicateCount, 0)
        // P2.6: without an explicit per-row decision the service must match the
        // UI default and never auto-import a same-ID content conflict.
        XCTAssertEqual(analysis.importableCount(skippingPossibleDuplicates: false), 0)
        XCTAssertThrowsError(try service.execute(analysis, skippingPossibleDuplicates: false,
                                                  excludingInvalid: true))
        XCTAssertEqual(try count(), 1, "a skipped conflict must not write")

        let report = try service.execute(analysis, skippingPossibleDuplicates: false,
                                         excludingInvalid: true,
                                         rowDecisions: [analysis.validRows[0].rowNumber: true])
        XCTAssertEqual(report.importedCount, 1)
        XCTAssertEqual(try count(), 2)
        let all = try manager.read { db in try LedgerTransaction.fetchAll(db) }
        XCTAssertEqual(all.filter { $0.id == "stable-conflict" }.count, 1,
                       "the existing transaction must not be overwritten")
        XCTAssertEqual(all.count, 2)
    }

    func testInternalRecordIDWithIdenticalContentRemainsACertainDuplicate() throws {
        _ = try TestSupport.addTransaction(manager: manager, amount: 1_000, date: "2026-03-01")
        let details = try XCTUnwrap(try TransactionRepository(manager: manager)
            .allDetails(matching: SearchFilter()).first)
        let table = try table([CSVExportService.headers, CSVExportService.row(for: details)])
        let analysis = try analyze(table)
        XCTAssertEqual(analysis.validCount, 1)
        XCTAssertEqual(analysis.certainDuplicateCount, 1)
        XCTAssertTrue(analysis.validRows[0].isCertainDuplicate)
        XCTAssertFalse(analysis.validRows[0].isConflict)
    }

    func testInternalRecordIDWithUncategorizedFallbackStillMatchesTheStoredRecord() throws {
        _ = try TestSupport.addTransaction(
            manager: manager, amount: 1_000, date: "2026-03-01",
            categoryId: SeedData.systemExpenseCategoryId
        )
        let existing = try XCTUnwrap(try TransactionRepository(manager: manager)
            .allDetails(matching: SearchFilter()).first)
        let table = try table([
            ["日期", "类型", "原始金额", "原始币种", "记录ID"],
            ["2026-03-01", "支出", "10.00", "CNY", existing.transaction.id]
        ])
        let analysis = try analyze(table)
        XCTAssertEqual(analysis.validCount, 1)
        XCTAssertEqual(analysis.certainDuplicateCount, 1)
        XCTAssertTrue(analysis.validRows[0].isCertainDuplicate)
        XCTAssertFalse(analysis.validRows[0].isConflict)
    }

    func testFileInternalRecordIDWithDifferentContentIsConflict() throws {
        let table = try table([
            ["日期", "类型", "原始金额", "原始币种", "记录ID"],
            ["2026-04-01", "支出", "10.00", "CNY", "same-record"],
            ["2026-04-02", "支出", "20.00", "CNY", "same-record"]
        ])
        let analysis = try analyze(table)
        XCTAssertEqual(analysis.validCount, 2)
        XCTAssertEqual(analysis.certainDuplicateCount, 0)
        XCTAssertEqual(analysis.conflictCount, 1)
        XCTAssertTrue(analysis.validRows[1].isConflict)
        XCTAssertEqual(analysis.importableCount(skippingPossibleDuplicates: false), 1)
        let report = try service.execute(analysis, skippingPossibleDuplicates: false,
                                         excludingInvalid: true,
                                         rowDecisions: [analysis.validRows[1].rowNumber: true])
        XCTAssertEqual(report.importedCount, 2)
        let all = try manager.read { db in try LedgerTransaction.fetchAll(db) }
        XCTAssertEqual(all.count, 2)
        XCTAssertEqual(Set(all.map(\.id)).count, 2)
    }

    // MARK: - 5. Analysis snapshot must be revalidated before writing

    func testPerRowDecisionsCanSkipAConflictAndKeepASuspectedRow() throws {
        let existing = try TestSupport.addTransaction(manager: manager, amount: 1_000,
                                                      date: "2026-01-01")
        try manager.write { db in
            try db.execute(sql: "UPDATE transactions SET source_record_id = ? WHERE id = ?",
                           arguments: ["shared-source", existing.id])
        }
        let table = try table([
            ["日期", "类型", "原始金额", "原始币种", "记录ID", "来源ID"],
            ["2025-03-01", "支出", "500.00", "CNY", existing.id, ""],
            ["2025-03-02", "支出", "10.00", "CNY", "", "shared-source"],
            ["2025-04-01", "支出", "20.00", "CNY", "", ""]
        ])
        let analysis = try analyze(table)
        XCTAssertEqual(analysis.validCount, 3)
        XCTAssertEqual(analysis.conflictCount, 1)
        XCTAssertEqual(analysis.possibleDuplicateCount, 1)
        XCTAssertEqual(analysis.certainDuplicateCount, 0)
        let decisions = [1: false, 2: true] // skip the ID conflict; keep the source-ID suspicion
        XCTAssertEqual(analysis.importableCount(skippingPossibleDuplicates: false,
                                                rowDecisions: decisions), 2)
        let report = try service.execute(analysis, skippingPossibleDuplicates: false,
                                         excludingInvalid: true, rowDecisions: decisions)
        XCTAssertEqual(report.importedCount, 2)
        XCTAssertEqual(report.skippedConflictDuplicateCount, 1)
        XCTAssertEqual(report.skippedPossibleDuplicateCount, 0)
        XCTAssertEqual(try count(), 3)
        let all = try manager.read { db in try LedgerTransaction.fetchAll(db) }
        XCTAssertEqual(all.filter { $0.transactionDate == "2025-03-02" }.count, 1)
        XCTAssertEqual(all.filter { $0.transactionDate == "2025-03-01" }.count, 0)
    }

    func testSameAnalysisCannotBeExecutedTwice() throws {
        let input = try simpleTable(amount: "12.34", date: "2026-04-01")
        let analysis = try analyze(input)
        XCTAssertEqual(analysis.validCount, 1)
        XCTAssertEqual(try service.execute(analysis, skippingPossibleDuplicates: false,
                                           excludingInvalid: true).importedCount, 1)
        XCTAssertThrowsError(try service.execute(analysis, skippingPossibleDuplicates: false,
                                                  excludingInvalid: true))
        XCTAssertEqual(try count(), 1)
        XCTAssertEqual(try service.recentBatches().count, 1)
    }

    func testConcurrentIdenticalCSVWithoutStableIDsImportsOnlyOnce() throws {
        let input = try simpleTable(amount: "12.34", date: "2026-04-01")
        let first = try analyze(input)
        let second = try analyze(input)
        let outcomes = concurrentlyExecute([first, second])
        XCTAssertEqual(outcomes.successes, 1)
        XCTAssertEqual(outcomes.failures, 1)
        XCTAssertEqual(try count(), 1)
    }

    func testConcurrentSourceIDOnlyCSVImportsOnlyOnce() throws {
        let input = try simpleTable(source: "third-party-10001", amount: "12.34", date: "2026-04-01")
        let first = try analyze(input)
        let second = try analyze(input)
        let outcomes = concurrentlyExecute([first, second])
        XCTAssertEqual(outcomes.successes, 1)
        XCTAssertEqual(outcomes.failures, 1)
        XCTAssertEqual(try count(), 1)
    }

    func testNewTransactionAfterAnalysisMakesTheSnapshotStale() throws {
        let input = try simpleTable(amount: "12.34", date: "2026-04-01")
        let analysis = try analyze(input)
        _ = try TestSupport.addTransaction(manager: manager, amount: 999, date: "2026-02-01",
                                           note: "preview 后新增")
        XCTAssertThrowsError(try service.execute(analysis, skippingPossibleDuplicates: false,
                                                  excludingInvalid: true))
        XCTAssertEqual(try count(), 1)
        XCTAssertEqual(try service.recentBatches().count, 0)
    }

    func testEditedTransactionAfterAnalysisMakesTheSnapshotStale() throws {
        let existing = try TestSupport.addTransaction(manager: manager, amount: 1_000,
                                                      date: "2026-02-01")
        let input = try simpleTable(amount: "12.34", date: "2026-04-01")
        let analysis = try analyze(input)
        try manager.write { db in
            try db.execute(sql: "UPDATE transactions SET amount_minor = amount_minor + 1 WHERE id = ?",
                           arguments: [existing.id])
        }
        XCTAssertThrowsError(try service.execute(analysis, skippingPossibleDuplicates: false,
                                                  excludingInvalid: true))
        XCTAssertEqual(try count(), 1)
        XCTAssertEqual(try service.recentBatches().count, 0)
    }

    private func concurrentlyExecute(_ analyses: [ImportAnalysis]) -> (successes: Int, failures: Int) {
        let group = DispatchGroup()
        let lock = NSLock()
        var successes = 0
        var failures = 0
        for analysis in analyses {
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async { [self] in
                defer { group.leave() }
                do {
                    _ = try service.execute(analysis, skippingPossibleDuplicates: false,
                                            excludingInvalid: true)
                    lock.lock(); successes += 1; lock.unlock()
                } catch {
                    lock.lock(); failures += 1; lock.unlock()
                }
            }
        }
        group.wait()
        return (successes, failures)
    }
}
