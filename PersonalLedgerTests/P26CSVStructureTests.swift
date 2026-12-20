import XCTest
@testable import PersonalLedger

/// P2.6: a CSV field-count mismatch may silently shift a comma-split amount
/// into the note or a generated extra column. Such a file must fail at file
/// parse time, before table normalization and before any import write.
final class P26CSVStructureTests: XCTestCase {
    private var directory: URL!
    private var manager: DatabaseManager!
    private var service: ImportService!

    override func setUpWithError() throws {
        directory = try TestSupport.makeTemporaryDirectory(prefix: "PLP26CSVStructure")
        manager = try DatabaseManager(url: directory.appendingPathComponent("ledger.sqlite"))
        service = ImportService(manager: manager)
    }

    override func tearDownWithError() throws {
        manager = nil
        service = nil
        if let directory { try? FileManager.default.removeItem(at: directory) }
    }

    private func writeCSV(_ text: String, name: String = "structure.csv") throws -> URL {
        let url = directory.appendingPathComponent(name)
        try Data(text.utf8).write(to: url)
        return url
    }

    private func count() throws -> Int {
        try TransactionRepository(manager: manager).totalCount()
    }

    /// Try the actual load → analyze → execute path so a regression which only
    /// rejects in a helper, or still writes a wrong amount, cannot pass.
    private func attemptImport(_ text: String, name: String = "structure.csv") throws -> Error? {
        let url = try writeCSV(text, name: name)
        do {
            let table = try TabularFile.load(url: url)
            let mapping = ImportColumnMapping.guessed(headers: table.headers)
            let analysis = try service.analyze(table: table, mapping: mapping)
            if analysis.validCount > 0 && analysis.invalidCount == 0 {
                _ = try service.execute(analysis, skippingPossibleDuplicates: false,
                                        excludingInvalid: true)
            }
            return nil
        } catch {
            return error
        }
    }

    func testUnquotedCommaAmountsAreRejectedBeforeAnyDatabaseWrite() throws {
        // The exact audit examples. The header has 5 fields and the data row 6.
        let inputs = [
            "日期,类型,币种,金额,备注\n2026-10-10,支出,CNY,1,234.56,午餐\n",
            "日期,类型,币种,金额,备注\n2026-10-10,支出,CNY,12,34,午餐\n"
        ]
        for (index, text) in inputs.enumerated() {
            let error = try attemptImport(text, name: "bad-\(index).csv")
            XCTAssertNotNil(error, "comma-split amount row must be rejected at file parse time")
            XCTAssertEqual(try count(), 0, "no wrongly parsed 1.00 / 12.00 transaction may be written")
            XCTAssertEqual(try service.recentBatches().count, 0, "no import batch may be written")
            if let error {
                XCTAssertTrue(error.localizedDescription.contains("列"),
                              "error should explain the column-count problem: \(error.localizedDescription)")
            }
        }
    }

    func testColumnCountErrorIncludesLogicalRecordPhysicalLineAndActualCount() throws {
        // Record 2 spans physical lines 2–3 (quoted multiline note); the bad
        // record 3 starts at physical line 4 with 6 fields while the header has 5.
        let text = """
        日期,类型,原始金额,原始币种,备注
        2026-10-10,支出,12.34,CNY,"第一行
        第二行"
        2026-10-11,支出,CNY,1,234.56,午餐
        """
        let url = try writeCSV(text, name: "mismatch-line.csv")
        XCTAssertThrowsError(try TabularFile.load(url: url)) { error in
            guard let parseError = error as? CSVCodec.ParseError else {
                return XCTFail("expected CSVCodec.ParseError, got \(error)")
            }
            XCTAssertEqual(parseError.kind, .inconsistentFieldCount)
            XCTAssertEqual(parseError.recordNumber, 3)
            XCTAssertEqual(parseError.physicalLine, 4)
            XCTAssertEqual(parseError.expectedColumnCount, 5)
            XCTAssertEqual(parseError.actualColumnCount, 6)
            XCTAssertTrue(parseError.detail.contains("6"))
            XCTAssertTrue(parseError.detail.contains("5"))
            XCTAssertTrue(parseError.detail.contains("第 3 个逻辑记录"))
            XCTAssertTrue(parseError.detail.contains("第 4 个物理行"))
            XCTAssertTrue(parseError.detail.contains("已停止导入"))
        }
        XCTAssertEqual(try count(), 0)
    }

    func testShorterRowIsAlsoRejectedRatherThanPaddedWithEmptyFields() throws {
        let text = "日期,类型,原始金额,原始币种,备注\n2026-10-10,支出,10.00,CNY\n"
        let error = try attemptImport(text, name: "short-row.csv")
        XCTAssertNotNil(error)
        XCTAssertEqual(try count(), 0)
        guard let parseError = error as? CSVCodec.ParseError else {
            return XCTFail("expected CSVCodec.ParseError, got \(String(describing: error))")
        }
        XCTAssertEqual(parseError.kind, .inconsistentFieldCount)
        XCTAssertEqual(parseError.expectedColumnCount, 5)
        XCTAssertEqual(parseError.actualColumnCount, 4)
        XCTAssertTrue(parseError.detail.contains("4"))
        XCTAssertTrue(parseError.detail.contains("5"))
    }

    func testValidQuotedCommaEmptyTrailingFieldsAndMultilineTextStillLoad() throws {
        let text = """
        日期,类型,原始金额,原始币种,备注
        2026-10-10,支出,"1,234.56",CNY,"午餐, 好吃
        第二行"
        2026-10-11,支出,10.00,CNY,
        2026-10-12,支出,,CNY,""
        """
        let url = try writeCSV(text, name: "valid-fields.csv")
        let table = try TabularFile.load(url: url)
        XCTAssertEqual(table.headers, ["日期", "类型", "原始金额", "原始币种", "备注"])
        XCTAssertEqual(table.rows.count, 3)
        XCTAssertEqual(table.rows[0][2], "1,234.56")
        XCTAssertEqual(table.rows[0][4], "午餐, 好吃\n第二行")
        XCTAssertEqual(table.rows[1][4], "")
        XCTAssertEqual(table.rows[2][2], "")
        let analysis = try service.analyze(table: table,
                                           mapping: .guessed(headers: table.headers))
        XCTAssertEqual(analysis.validCount, 2)
        XCTAssertEqual(analysis.invalidCount, 1)
        XCTAssertEqual(analysis.validRows.first?.amountMinor, 123_456)
        XCTAssertEqual(analysis.issues.first?.rowNumber, 3)
        XCTAssertEqual(analysis.issues.first?.field, "原始金额")
    }

    func testServiceDoesNotAutoImportConflictWithoutExplicitPerRowDecision() throws {
        let existing = try TestSupport.addTransaction(
            manager: manager, amount: 1_000, date: "2026-01-05",
            categoryId: SeedData.systemExpenseCategoryId
        )
        try manager.write { db in
            try db.execute(sql: "UPDATE transactions SET id = ? WHERE id = ?",
                           arguments: ["stable-conflict", existing.id])
        }
        let table = try TabularFile.make(
            fileName: "conflict.csv", format: .csv,
            rawRows: [
                ["日期", "类型", "原始金额", "原始币种", "记录ID"],
                ["2025-03-01", "支出", "500.00", "CNY", "stable-conflict"]
            ]
        )
        let analysis = try service.analyze(table: table,
                                           mapping: .guessed(headers: table.headers))
        XCTAssertEqual(analysis.conflictCount, 1)
        XCTAssertEqual(analysis.importableCount(skippingPossibleDuplicates: false), 0,
                       "service default must match the UI default and exclude conflicts")
        XCTAssertThrowsError(try service.execute(analysis, skippingPossibleDuplicates: false,
                                                  excludingInvalid: true))
        XCTAssertEqual(try count(), 1, "a conflict cannot be written without an explicit choice")

        let original = try XCTUnwrap(try manager.read { db in
            try LedgerTransaction.fetchOne(db, key: "stable-conflict")
        })
        XCTAssertEqual(original.amountMinor, 1_000)
        let report = try service.execute(
            analysis, skippingPossibleDuplicates: false, excludingInvalid: true,
            rowDecisions: [analysis.validRows[0].rowNumber: true]
        )
        XCTAssertEqual(report.importedCount, 1)
        XCTAssertEqual(try count(), 2)
        let kept = try XCTUnwrap(try manager.read { db in
            try LedgerTransaction.fetchOne(db, key: "stable-conflict")
        })
        XCTAssertEqual(kept.amountMinor, 1_000, "keeping a conflict must never overwrite the original")
    }

    func testXLSXFactoryStillAllowsItsOwnIndependentRowShapes() throws {
        // The CSV structural gate must not change XLSX's independent handling.
        let raw: [[String]] = [["日期", "类型", "金额"], ["2026-10-10", "支出"]]
        let table = try TabularFile.make(fileName: "legacy.xlsx", format: .xlsx, rawRows: raw)
        XCTAssertEqual(table.rows.count, 1)
        XCTAssertEqual(table.rows[0].count, 3)
        XCTAssertEqual(table.rows[0][2], "")
    }
}
