import XCTest
@testable import PersonalLedger

final class CSVMultiCurrencyTests: XCTestCase {
    private var directory: URL!
    private var manager: DatabaseManager!
    private var service: ImportService!

    override func setUpWithError() throws {
        directory = try TestSupport.makeTemporaryDirectory(prefix: "PLCSVMultiCurrency")
        manager = try DatabaseManager(url: directory.appendingPathComponent("ledger.sqlite"))
        service = ImportService(manager: manager)
        CurrencyDisplay.baseCurrency = "CNY"
    }

    override func tearDownWithError() throws {
        manager = nil
        service = nil
        CurrencyDisplay.baseCurrency = "CNY"
        if let directory { try? FileManager.default.removeItem(at: directory) }
    }

    private func save(_ amount: Int64, currency: String, rate: String?,
                      date: String = "2026-03-01", category: String = "cat-expense-breakfast",
                      tags: Set<String> = [], merchant: String = "", note: String = "",
                      type: TransactionType = .expense) throws -> LedgerTransaction {
        try TransactionRepository(manager: manager).save(draft: TransactionDraft(
            type: type, amountMinor: amount, transactionDate: date,
            categoryId: category, tagIds: tags, merchant: merchant, note: note,
            originalCurrency: currency, exchangeRate: rate
        ))
    }

    func testUnconvertedBucketsSeparateCurrencyAndDirection() throws {
        let rows = [
            try save(105, currency: "USD", rate: nil),
            try save(200, currency: "USD", rate: nil),
            try save(780, currency: "JPY", rate: nil),
            try save(400, currency: "USD", rate: nil, category: "cat-income-salary", type: .income),
            try save(500, currency: "CNY", rate: nil)
        ]
        let buckets = UnconvertedCurrencyAggregation.buckets(from: rows)
        XCTAssertEqual(buckets.count, 3)
        XCTAssertEqual(Set(buckets.map(\.id)).count, 3)
        let usd = try XCTUnwrap(buckets.first { $0.currencyCode == "USD" && $0.type == .expense })
        XCTAssertEqual(usd.count, 2)
        XCTAssertEqual(usd.amountMinor, 305)
        XCTAssertEqual(buckets.first { $0.currencyCode == "JPY" }?.amountMinor, 780)
        XCTAssertEqual(buckets.first { $0.type == .income }?.amountMinor, 400)
    }

    private func exportRows() throws -> [[String]] {
        let details = try TransactionRepository(manager: manager)
            .allDetails(matching: SearchFilter(sort: .dateAsc))
        let data = CSVExportService.makeCSV(details: details)
        XCTAssertEqual(Array(data.prefix(3)), [0xEF, 0xBB, 0xBF])
        return try CSVCodec.parse(text: try CSVCodec.decodeText(data))
    }

    private func index(_ header: String) throws -> Int {
        try XCTUnwrap(CSVExportService.headers.firstIndex(of: header), "Missing CSV header \(header)")
    }

    private func table(fromCSV text: String) throws -> TabularFile {
        try TabularFile.make(fileName: "bill.csv", format: .csv,
                             rawRows: try CSVCodec.parse(text: text))
    }

    // MARK: - Export precision and snapshots

    func testCSVExportUsesCurrencyPrecisionAndStoredSnapshots() throws {
        let cny = try save(10000, currency: "CNY", rate: nil)
        let usd = try save(10000, currency: "USD", rate: "7.2")
        let jpy = try save(1500, currency: "JPY", rate: "0.05")
        let krw = try save(10000, currency: "KRW", rate: "0.005")
        let kwd = try save(1234, currency: "KWD", rate: "10")
        let rows = try exportRows()
        XCTAssertEqual(rows.first, CSVExportService.headers)
        let idIndex = try index("记录ID")
        let amountIndex = try index("原始金额")
        let currencyIndex = try index("原始币种")
        let baseCurrencyIndex = try index("基准币种")
        let baseAmountIndex = try index("基准金额")
        let rateIndex = try index("汇率")
        let statusIndex = try index("换算状态")
        let byID = Dictionary(uniqueKeysWithValues: rows.dropFirst().map { ($0[idIndex], $0) })

        func row(_ tx: LedgerTransaction) throws -> [String] {
            try XCTUnwrap(byID[tx.id], "No CSV row for \(tx.id)")
        }

        XCTAssertEqual(try row(cny)[amountIndex], "100.00")
        XCTAssertEqual(try row(cny)[currencyIndex], "CNY")
        XCTAssertEqual(try row(cny)[baseCurrencyIndex], "CNY")
        XCTAssertEqual(try row(cny)[baseAmountIndex], "100.00")
        XCTAssertEqual(try row(cny)[rateIndex], "1")
        XCTAssertEqual(try row(cny)[statusIndex], "converted")

        XCTAssertEqual(try row(usd)[amountIndex], "100.00")
        XCTAssertEqual(try row(usd)[currencyIndex], "USD")
        XCTAssertEqual(try row(usd)[baseAmountIndex], "720.00")
        XCTAssertEqual(try row(usd)[rateIndex], "7.2")
        XCTAssertEqual(try row(usd)[statusIndex], "converted")

        XCTAssertEqual(try row(jpy)[amountIndex], "1500")
        XCTAssertEqual(try row(jpy)[currencyIndex], "JPY")
        XCTAssertEqual(try row(jpy)[baseAmountIndex], "75.00")
        XCTAssertEqual(try row(jpy)[rateIndex], "0.05")

        XCTAssertEqual(try row(krw)[amountIndex], "10000")
        XCTAssertEqual(try row(krw)[currencyIndex], "KRW")
        XCTAssertEqual(try row(krw)[baseAmountIndex], "50.00")

        XCTAssertEqual(try row(kwd)[amountIndex], "1.234")
        XCTAssertEqual(try row(kwd)[currencyIndex], "KWD")
        XCTAssertEqual(try row(kwd)[baseAmountIndex], "12.34")
        XCTAssertEqual(try row(kwd)[rateIndex], "10")

        XCTAssertEqual(usd.originalCurrency, "USD")
        XCTAssertEqual(usd.amountMinor, 10_000)
        XCTAssertEqual(usd.baseAmountMinor, 72_000)
        XCTAssertEqual(jpy.amountMinor, 1_500)
        XCTAssertEqual(kwd.amountMinor, 1_234)
    }

    func testUnconvertedForeignCurrencyLeavesBaseAmountBlankInsteadOfUsingCurrentRate() throws {
        let usd = try save(10000, currency: "USD", rate: nil)
        XCTAssertEqual(usd.conversionStatus, "unconverted")
        XCTAssertNil(usd.baseAmountMinor)
        let rows = try exportRows()
        let idIndex = try index("记录ID")
        let baseAmountIndex = try index("基准金额")
        let rateIndex = try index("汇率")
        let statusIndex = try index("换算状态")
        let row = try XCTUnwrap(rows.dropFirst().first(where: { $0[idIndex] == usd.id }))
        XCTAssertEqual(row[statusIndex], "unconverted")
        XCTAssertEqual(row[baseAmountIndex], "")
        XCTAssertEqual(row[rateIndex], "")
    }

    // MARK: - Full export -> import round trip

    func testExportThenImportRoundTripsCurrenciesTextTagsAndFormulaProtection() throws {
        // A tag name with a comma forces the unambiguous JSON-array form in the
        // tag column. Import must recover the same names.
        let now = LedgerDateFormat.now()
        let trickyTag = TagRecord(id: "tag-comma-p2", name: "逗号,标签", color: "blue", sortOrder: 99,
                                  createdAt: now, updatedAt: now)
        try manager.write { db in try trickyTag.insert(db) }

        let note = "中/English/繁體/😀, \"引号\"\n第二行 =1+1"
        let merchant = "=HYPERLINK(\"x\") 店,名\n第二行"
        let original = try save(10000, currency: "USD", rate: "7.2", date: "2026-03-01",
                                tags: ["tag-family", "tag-comma-p2"],
                                merchant: merchant, note: note)
        let jpy = try save(1500, currency: "JPY", rate: nil, date: "2026-03-02",
                           category: "cat-expense-snack", note: "=1+1")
        let kwd = try save(1234, currency: "KWD", rate: "10", date: "2026-03-03",
                           merchant: "空备注测试", note: "")
        let salary = try save(500_000, currency: "CNY", rate: nil, date: "2026-03-04",
                              category: "cat-income-salary", merchant: "公司", note: "工资",
                              type: .income)

        let data = CSVExportService.makeCSV(details: try TransactionRepository(manager: manager)
            .allDetails(matching: SearchFilter(sort: .dateAsc)))
        let text = try CSVCodec.decodeText(data)
        let rawRows = try CSVCodec.parse(text: text)
        let noteIndex = try index("备注")
        let merchantIndex = try index("商户")
        let idIndex = try index("记录ID")
        let rawUsd = try XCTUnwrap(rawRows.dropFirst().first(where: { $0[idIndex] == original.id }))
        XCTAssertEqual(rawUsd[noteIndex], note, "ordinary text keeps its exact CSV value")
        XCTAssertTrue(rawUsd[merchantIndex].hasPrefix("'"), "Formula-dangerous merchant text must be prefixed")
        XCTAssertEqual(CSVCodec.restoreSpreadsheetText(rawUsd[noteIndex]), note)
        let rawJPY = try XCTUnwrap(rawRows.dropFirst().first(where: { $0[idIndex] == jpy.id }))
        XCTAssertTrue(rawJPY[noteIndex].hasPrefix("'"))

        let importDirectory = try TestSupport.makeTemporaryDirectory(prefix: "PLCSVMultiCurrencyImport")
        defer { try? FileManager.default.removeItem(at: importDirectory) }
        let target = try DatabaseManager(url: importDirectory.appendingPathComponent("ledger.sqlite"))
        let targetService = ImportService(manager: target)
        let table = try TabularFile.make(fileName: "export.csv", format: .csv, rawRows: rawRows)
        let mapping = ImportColumnMapping.guessed(headers: table.headers)
        XCTAssertEqual(mapping.currency, "原始币种")
        XCTAssertEqual(mapping.baseCurrency, "基准币种")
        XCTAssertEqual(mapping.baseAmount, "基准金额")
        XCTAssertEqual(mapping.exchangeRate, "汇率")
        XCTAssertEqual(mapping.conversionStatus, "换算状态")
        XCTAssertEqual(mapping.recordId, "记录ID")
        XCTAssertEqual(mapping.sourceId, "来源记录ID")

        let analysis = try targetService.analyze(table: table, mapping: mapping)
        XCTAssertEqual(analysis.validCount, 4)
        XCTAssertEqual(analysis.invalidCount, 0)
        XCTAssertEqual(analysis.certainDuplicateCount, 0)
        XCTAssertEqual(analysis.possibleDuplicateCount, 0)
        XCTAssertEqual(analysis.unconvertedCount, 1)
        XCTAssertEqual(analysis.validRows.first(where: { $0.rowNumber == 2 })?.originalCurrency, "JPY")
        XCTAssertEqual(analysis.validRows.first(where: { $0.rowNumber == 2 })?.conversionStatus, "unconverted")

        let report = try targetService.execute(analysis, skippingPossibleDuplicates: true,
                                               excludingInvalid: true)
        XCTAssertEqual(report.importedCount, 4)
        XCTAssertEqual(report.skippedDuplicateCount, 0)
        XCTAssertNotNil(report.safetyBackupURL)
        XCTAssertNotNil(try report.safetyBackupURL.map { try BackupFileCodec.decode(Data(contentsOf: $0)) })

        let targetRepo = TransactionRepository(manager: target)
        let details = try targetRepo.allDetails(matching: SearchFilter(sort: .dateAsc))
        XCTAssertEqual(details.count, 4)
        let byID = Dictionary(uniqueKeysWithValues: details.map { ($0.transaction.id, $0) })
        let imported = try XCTUnwrap(byID[original.id])
        XCTAssertEqual(imported.transaction.amountMinor, 10000)
        XCTAssertEqual(imported.transaction.originalCurrency, "USD")
        XCTAssertEqual(imported.transaction.baseCurrency, "CNY")
        XCTAssertEqual(imported.transaction.baseAmountMinor, 72000)
        XCTAssertEqual(imported.transaction.exchangeRate, "7.2")
        XCTAssertEqual(imported.transaction.conversionStatus, "converted")
        XCTAssertEqual(imported.transaction.merchant, merchant)
        XCTAssertEqual(imported.transaction.note, note)
        XCTAssertEqual(imported.transaction.transactionDate, "2026-03-01")
        XCTAssertEqual(imported.parentCategoryName, "餐饮")
        XCTAssertEqual(imported.category.name, "早餐")
        XCTAssertEqual(Set(imported.tags.map(\.name)), Set(["家庭", "逗号,标签"]))

        let importedJPY = try XCTUnwrap(byID[jpy.id])
        XCTAssertEqual(importedJPY.transaction.amountMinor, 1500)
        XCTAssertEqual(importedJPY.transaction.originalCurrency, "JPY")
        XCTAssertNil(importedJPY.transaction.baseAmountMinor)
        XCTAssertEqual(importedJPY.transaction.conversionStatus, "unconverted")
        XCTAssertEqual(importedJPY.transaction.note, "=1+1")
        XCTAssertEqual(importedJPY.parentCategoryName, "餐饮")
        XCTAssertEqual(importedJPY.category.name, "零食")

        let importedKWD = try XCTUnwrap(byID[kwd.id])
        XCTAssertEqual(importedKWD.transaction.amountMinor, 1234)
        XCTAssertEqual(importedKWD.transaction.originalCurrency, "KWD")
        XCTAssertEqual(importedKWD.transaction.baseAmountMinor, 1234)
        XCTAssertEqual(importedKWD.transaction.exchangeRate, "10")
        XCTAssertEqual(importedKWD.transaction.note, nil)

        let importedSalary = try XCTUnwrap(byID[salary.id])
        XCTAssertEqual(importedSalary.transaction.type, .income)
        XCTAssertEqual(importedSalary.transaction.amountMinor, 500_000)
        XCTAssertEqual(importedSalary.transaction.originalCurrency, "CNY")
        XCTAssertEqual(importedSalary.transaction.baseAmountMinor, 500_000)
        XCTAssertEqual(importedSalary.transaction.note, "工资")
        XCTAssertEqual(importedSalary.category.id, "cat-income-salary")

        // A second import of the same exported file is a certain duplicate by
        // preserved record ID. No rows are imported and no data changes.
        let second = try targetService.analyze(table: table, mapping: mapping)
        XCTAssertEqual(second.validCount, 4)
        XCTAssertEqual(second.certainDuplicateCount, 4)
        XCTAssertEqual(second.importableCount(skippingPossibleDuplicates: true), 0)
        XCTAssertThrowsError(try targetService.execute(second, skippingPossibleDuplicates: true,
                                                       excludingInvalid: true))
        XCTAssertEqual(try targetRepo.totalCount(), 4)
    }

    // MARK: - Ambiguity, precision and default currency

    func testCurrencyProblemsReportTheExactRowAndReason() throws {
        let csv = """
        日期,类型,金额,原始币种
        2026-03-01,支出,10.00,USD
        2026-03-02,支出,1500.00,JPY
        2026-03-03,支出,10.00,
        2026-03-04,支出,10.00,ZZZ
        """
        let table = try table(fromCSV: csv)
        let analysis = try service.analyze(table: table, mapping: .guessed(headers: table.headers))
        XCTAssertEqual(analysis.validCount, 1)
        XCTAssertEqual(analysis.unconvertedCount, 1)
        XCTAssertEqual(analysis.issues.map(\.rowNumber), [2, 3, 4])
        XCTAssertEqual(analysis.issues[0].kind, "原始金额无效")
        XCTAssertEqual(analysis.issues[0].field, "原始金额")
        XCTAssertEqual(analysis.issues[1].kind, "原始币种为空")
        XCTAssertEqual(analysis.issues[2].kind, "币种无法识别")
        XCTAssertEqual(analysis.validRows[0].originalCurrency, "USD")
        XCTAssertEqual(analysis.validRows[0].conversionStatus, "unconverted")
    }

    func testBaseAmountWithoutBaseCurrencyIsRejectedInsteadOfGuessing() throws {
        let csv = """
        日期,类型,金额,原始币种,基准金额
        2026-03-01,支出,10.00,USD,72.00
        """
        let table = try table(fromCSV: csv)
        let analysis = try service.analyze(table: table, mapping: .guessed(headers: table.headers))
        XCTAssertEqual(analysis.validCount, 0)
        XCTAssertEqual(analysis.issues.first?.rowNumber, 1)
        XCTAssertEqual(analysis.issues.first?.kind, "缺少基准币种")
    }

    func testMissingCurrencyColumnUsesOnlyTheExplicitlyProvidedDefault() throws {
        let csv = """
        日期,类型,金额
        2026-03-01,支出,10.00
        """
        let table = try table(fromCSV: csv)
        let mapping = ImportColumnMapping.guessed(headers: table.headers)
        XCTAssertNil(mapping.currency)
        let usd = try service.analyze(table: table, mapping: mapping, defaultCurrency: "USD")
        XCTAssertEqual(usd.validRows.first?.originalCurrency, "USD")
        XCTAssertEqual(usd.validRows.first?.conversionStatus, "unconverted")
        XCTAssertThrowsError(try service.analyze(table: table, mapping: mapping, defaultCurrency: "NOT_A_CODE"))
    }

    func testBaseCurrencyMismatchIsRejectedWithRowNumber() throws {
        let csv = """
        日期,类型,金额,原始币种,基准币种,基准金额
        2026-03-01,支出,10.00,USD,USD,10.00
        """
        let table = try table(fromCSV: csv)
        let analysis = try service.analyze(table: table, mapping: .guessed(headers: table.headers))
        XCTAssertEqual(analysis.validCount, 0)
        XCTAssertEqual(analysis.issues.first?.rowNumber, 1)
        XCTAssertEqual(analysis.issues.first?.kind, "基准币种不一致")
    }

    func testSpreadsheetFormulaProtectionIsReversibleForOriginalText() {
        let values = ["=1+1", "+SUM(A1)", "-2+3", "@cmd", " =1+1", "\t=1+1",
                      "'=1+1", "'hello", "''", "普通文字", "has, comma", "has\nnewline"]
        for value in values {
            let protected = CSVCodec.escapeSpreadsheetText(value)
            XCTAssertEqual(CSVCodec.restoreSpreadsheetText(protected), value,
                           "formula protection must round-trip \(value.debugDescription)")
        }
        XCTAssertTrue(CSVCodec.escapeSpreadsheetText("=1+1").hasPrefix("'"))
        XCTAssertTrue(CSVCodec.escapeSpreadsheetText(" =1+1").hasPrefix("'"))
        XCTAssertFalse(CSVCodec.escapeSpreadsheetText("普通文字").hasPrefix("'"))
    }

    func testTagColumnRoundTripsNamesContainingSeparatorsQuotesAndBrackets() throws {
        let names = ["逗号,标签", "引号\"标签", "[方括号]", "普通标签"]
        let encoded = CSVExportService.encodeTags(names)
        XCTAssertEqual(ImportService.parseTags(encoded), names)
        let simple = CSVExportService.encodeTags(["家庭", "工作"])
        XCTAssertEqual(simple, "家庭、工作")
        XCTAssertEqual(ImportService.parseTags(simple), ["家庭", "工作"])
    }
}
