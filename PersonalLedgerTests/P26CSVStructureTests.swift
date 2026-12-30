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
            XCTAssertTrue(parseError.detail.contains("第 3 条记录"))
            XCTAssertTrue(parseError.detail.contains("从文件第 4 行开始"))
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

    func testSuiShouJiV5ExportWithLeadingBannerBOMMultilineNotesAndTransfersImportsCleanly() throws {
        let csv = """
        \u{FEFF}随手记导出文件(headers:v5; iPhone; MyMoney; 13.2.65; 20261225)
        交易类型,日期,类别,子类别,项目,账户,账户币种,金额,成员,商家,备注,关联Id
        支出,2025-05-01 09:55:50,金融保险,按揭还款,,商贷本金,CNY,6461.56,,,,
        收入,2025-03-06 18:22:25,人情收礼,寿辰收礼,,银行卡,CNY,2200.00,,,,
        转入,2021-09-15 14:15:56,,,,公积金本金,CNY,700000.00,,,#借入: 工商银行#,0F1A7369-79AB-43DE-ADE7-E1F9B7F4A0D7
        转出,2021-09-15 14:15:56,,,,应付款项,CNY,700000.00,,,#借入: 工商银行#,0F1A7369-79AB-43DE-ADE7-E1F9B7F4A0D7
        支出,2021-07-06 15:58:13,金融保险,房屋首付,,首付,CNY,1220000.00,,,"【贝壳找房APP】付款成功通知！

        已累计支付金额：1,220,000.00元。",
        """
        let url = try writeCSV(csv, name: "suishouji.csv")
        let table = try TabularFile.load(url: url)
        XCTAssertEqual(table.headers.count, 12)
        XCTAssertEqual(table.headers.first, "交易类型")
        XCTAssertEqual(table.rows.count, 5)

        let mapping = ImportColumnMapping.guessed(headers: table.headers)
        XCTAssertEqual(mapping.type, "交易类型")
        XCTAssertEqual(mapping.date, "日期")
        XCTAssertEqual(mapping.category, "类别")
        XCTAssertEqual(mapping.subcategory, "子类别")
        XCTAssertEqual(mapping.currency, "账户币种")
        XCTAssertEqual(mapping.amount, "金额")
        XCTAssertEqual(mapping.merchant, "商家")
        XCTAssertEqual(mapping.note, "备注")
        XCTAssertEqual(mapping.sourceId, "关联Id")

        let analysis = try service.analyze(table: table, mapping: mapping)
        XCTAssertEqual(analysis.validCount, 3)
        XCTAssertEqual(analysis.invalidCount, 2)
        XCTAssertEqual(analysis.issues.map(\.kind), ["不支持的账单类型", "不支持的账单类型"])
        XCTAssertTrue(analysis.issues[0].message.contains("转入"))
        XCTAssertTrue(analysis.issues[1].message.contains("转出"))
        XCTAssertEqual(analysis.validRows[0].transactionDate, "2025-05-01")
        XCTAssertEqual(analysis.validRows[0].amountMinor, 646_156)
        XCTAssertEqual(analysis.validRows[1].type, .income)
        XCTAssertEqual(analysis.validRows[1].amountMinor, 220_000)
        XCTAssertEqual(analysis.validRows[2].amountMinor, 122_000_000)
        XCTAssertTrue(analysis.validRows[2].note?.contains("\n\n") == true)

        let report = try service.execute(analysis, skippingPossibleDuplicates: false,
                                         excludingInvalid: true)
        XCTAssertEqual(report.importedCount, 3)
        XCTAssertEqual(try count(), 3)
    }

    func testPreambleBannerStillEnforcesStrictColumnCountOnDataRows() throws {
        let broken = """
        随手记导出文件(headers:v5; iPhone; MyMoney; 13.2.65; 20261225)
        日期,类型,原始币种,金额,备注
        2026-10-10,支出,CNY,1,234.56,午餐
        """
        let url = try writeCSV(broken, name: "suishouji-broken.csv")
        XCTAssertThrowsError(try TabularFile.load(url: url)) { error in
            guard let parseError = error as? CSVCodec.ParseError else {
                return XCTFail("expected CSVCodec.ParseError, got \(error)")
            }
            XCTAssertEqual(parseError.kind, .inconsistentFieldCount)
            XCTAssertEqual(parseError.recordNumber, 3)
            XCTAssertEqual(parseError.physicalLine, 3)
            XCTAssertEqual(parseError.expectedColumnCount, 5)
            XCTAssertEqual(parseError.actualColumnCount, 6)
        }
        XCTAssertEqual(try count(), 0)
    }

    func testMultiLineMetadataPreambleAndExcelSeparatorDirectiveAndXLSXPreambleWork() throws {
        // Multi-line metadata block (WeChat/Alipay style) + Excel `sep=;`
        let semicolonWithPreamble = """
        sep=;
        微信支付账单明细
        微信昵称：测试用户
        起始时间：2026-01-01
        ----------------------
        交易时间;收/支;金额(元);交易对方;备注
        2026-03-01 12:00:00;支出;45.50;咖啡店;美式
        """
        let url = try writeCSV(semicolonWithPreamble, name: "wechat-sep.csv")
        let table = try TabularFile.load(url: url)
        XCTAssertEqual(table.headers, ["交易时间", "收/支", "金额(元)", "交易对方", "备注"])
        XCTAssertEqual(table.rows.count, 1)
        XCTAssertEqual(table.rows[0][2], "45.50")

        // XLSX with a leading 1-cell banner row padded with empty cells
        let xlsxRaw: [[String]] = [
            ["随手记导出文件(headers:v5)", "", "", ""],
            ["日期", "交易类型", "账户币种", "金额"],
            ["2026-03-01", "支出", "CNY", "88.00"]
        ]
        let xlsxTable = try TabularFile.make(fileName: "banner.xlsx", format: .xlsx, rawRows: xlsxRaw)
        XCTAssertEqual(xlsxTable.headers, ["日期", "交易类型", "账户币种", "金额"])
        XCTAssertEqual(xlsxTable.rows.count, 1)
        XCTAssertEqual(xlsxTable.rows[0][3], "88.00")
    }
}
