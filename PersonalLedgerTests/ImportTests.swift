import XCTest
@testable import PersonalLedger

final class ImportTests: XCTestCase {
    private var manager: DatabaseManager!
    private var service: ImportService!
    private var directory: URL!

    private let checkCSV = """
    日期,类型,金额,一级分类,二级分类,标签,商户,备注,来源ID
    2026-03-01,支出,35.50,餐饮,早餐,家庭,店A,早餐,src-1
    2026-03-01,支出,35.50,餐饮,早餐,家庭,店A,早餐,src-1
    2026-03-02,支出,20.00,宠物,猫粮,宠物,店B,猫粮,src-2
    2026-13-40,支出,10.00,餐饮,早餐,,,,src-3
    2026-03-03,转账,100.00,餐饮,早餐,,,,src-4
    """

    override func setUpWithError() throws {
        // Import now writes a pre-import safety copy, so these tests use a real
        // file-backed isolated database instead of an in-memory database.
        directory = try TestSupport.makeTemporaryDirectory(prefix: "PLImportTests")
        manager = try DatabaseManager(url: directory.appendingPathComponent("ledger.sqlite"))
        service = ImportService(manager: manager)
    }

    override func tearDownWithError() throws {
        service = nil
        manager = nil
        if let directory { try FileManager.default.removeItem(at: directory) }
    }

    private func table(from csv: String, name: String = "账单.csv") throws -> TabularFile {
        let raw = try CSVCodec.parse(text: csv)
        return try TabularFile.make(fileName: name, format: .csv, rawRows: raw)
    }

    func testImportedCategoryLocalization() async throws {
        let locale = L10n.locale
        defer {
            L10n.locale = locale
        }
        let file = try table(from: """
        日期,类型,金额,一级分类,二级分类
        2026-03-01,支出,35.50,餐饮,早餐
        2026-03-02,支出,20.00,餐饮美食,早餐
        2026-03-03,支出,10.00,餐饮美食,私房早餐
        """)
        let choices = Dictionary(uniqueKeysWithValues: ["早餐", "私房早餐"].map {
            (ImportService.categoryKey(type: .expense, pathNames: ["餐饮美食", $0]), ImportCategoryChoice.create)
        })
        let analysis = try service.analyze(table: file, mapping: .guessed(headers: file.headers), categoryChoices: choices)
        let report = try service.execute(analysis, skippingPossibleDuplicates: true, excludingInvalid: true)
        XCTAssertEqual(report.importedCount, 3)
        XCTAssertEqual(report.createdCategoryCount, 3)
        let repo = TransactionRepository(manager: manager)
        let rows = try repo.allDetails(matching: SearchFilter())
        XCTAssertTrue(rows.contains { $0.category.id == "cat-expense-breakfast" })
        let row = try XCTUnwrap(rows.first { $0.parentCategoryName == "餐饮美食" && $0.category.name == "早餐" })
        XCTAssertNotEqual(row.category.id, "cat-expense-breakfast")
        L10n.locale = Locale(identifier: "en")
        XCTAssertEqual(row.displayCategoryPath, "Dining & food / Breakfast")
        XCTAssertTrue(rows.contains { $0.displayCategoryPath == "Dining & food / 私房早餐" })
        XCTAssertEqual(CategoryEditorNamePolicy.resolvedName(entered: "Breakfast", original: row.category), "早餐")
        XCTAssertEqual(CategoryEditorNamePolicy.resolvedName(entered: "Brunch", original: row.category), "Brunch")
        XCTAssertEqual(try repo.search(filter: SearchFilter(keyword: "Breakfast")).totalCount, 2)
        L10n.locale = Locale(identifier: "zh-Hant")
        XCTAssertEqual(row.displayCategoryPath, "餐飲美食 / 早餐")
        XCTAssertEqual(try repo.search(filter: SearchFilter(keyword: "餐飲美食")).totalCount, 2)
        XCTAssertEqual(Array(CSVExportService.row(for: row)[9...10]), ["餐饮美食", "早餐"])
        L10n.locale = Locale(identifier: "zh-Hans")
        XCTAssertEqual(row.displayCategoryPath, "餐饮美食 / 早餐")
    }

    private func checkTable() throws -> TabularFile {
        try table(from: checkCSV, name: "check.csv")
    }

    private func petKey() -> String {
        ImportService.categoryKey(type: .expense, pathNames: ["宠物", "猫粮"])
    }

    private func checkAnalysis(createPet: Bool = true) throws -> ImportAnalysis {
        let table = try checkTable()
        let mapping = ImportColumnMapping.guessed(headers: table.headers)
        let choices: [String: ImportCategoryChoice] = createPet
            ? [petKey(): .create]
            : [:]
        return try service.analyze(table: table, mapping: mapping, categoryChoices: choices)
    }

    // MARK: - CSV codec & export

    func testCSVParserHandlesQuotesCommasNewlinesAndCRLF() throws {
        let text = "a,b,c\r\n1,\"x,y\",\"line1\nline2\"\r\n2,\"quote \"\"inside\"\"\",z\n"
        let rows = try CSVCodec.parse(text: text)
        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(rows[0], ["a", "b", "c"])
        XCTAssertEqual(rows[1], ["1", "x,y", "line1\nline2"])
        XCTAssertEqual(rows[2], ["2", "quote \"inside\"", "z"])
    }

    func testHeaderSanitizationAndMappingGuess() throws {
        let raw = [
            [" 日期 ", "收支类型", "金额（元）", "一级分类", "子分类", "商户", "备注", "标签", "说明"],
            ["2026-03-01", "支出", "10.00", "餐饮", "早餐", "店", "x", "家庭", "duplicate"]
        ]
        let table = try TabularFile.make(fileName: "t.csv", format: .csv, rawRows: raw)
        XCTAssertEqual(table.headers.first, "日期")
        XCTAssertEqual(table.headers.last, "说明")
        let mapping = ImportColumnMapping.guessed(headers: table.headers)
        XCTAssertEqual(mapping.date, "日期")
        XCTAssertEqual(mapping.type, "收支类型")
        XCTAssertEqual(mapping.amount, "金额（元）")
        XCTAssertEqual(mapping.subcategory, "子分类")
        XCTAssertEqual(mapping.sourceId, nil)
    }

    // MARK: - Analyze

    func testAnalyzeReportsIssuesDuplicatesAndMappingsWithoutWriting() throws {
        let table = try checkTable()
        XCTAssertEqual(table.rows.count, 5)
        let mapping = ImportColumnMapping.guessed(headers: table.headers)
        XCTAssertEqual(mapping.date, "日期")
        XCTAssertEqual(mapping.type, "类型")
        XCTAssertEqual(mapping.amount, "金额")
        XCTAssertEqual(mapping.category, "一级分类")
        XCTAssertEqual(mapping.subcategory, "二级分类")
        XCTAssertEqual(mapping.sourceId, "来源ID")

        let countCategoriesBefore = try CategoryRepository(manager: manager).fetchAll().count
        let countTagsBefore = try TagRepository(manager: manager).fetchAll().count
        let analysis = try service.analyze(table: table, mapping: mapping)

        XCTAssertEqual(analysis.totalRowCount, 5)
        XCTAssertEqual(analysis.validCount, 3)
        XCTAssertEqual(analysis.invalidCount, 2)
        XCTAssertEqual(analysis.issues.map(\.kind), ["日期格式无法识别", "不支持的账单类型"])
        XCTAssertEqual(analysis.duplicateCount, 1)
        XCTAssertTrue(analysis.validRows.first(where: { $0.rowNumber == 1 })?.isDuplicate == false)
        XCTAssertTrue(analysis.validRows.first(where: { $0.rowNumber == 2 })?.isDuplicate == true)
        XCTAssertEqual(analysis.newTagNames, ["宠物"])
        XCTAssertEqual(analysis.newCategoryCount, 0)

        let breakfastKey = ImportService.categoryKey(type: .expense, pathNames: ["餐饮", "早餐"])
        let breakfast = analysis.prompts.first(where: { $0.key == breakfastKey })
        XCTAssertEqual(breakfast?.count, 2)
        XCTAssertTrue(breakfast?.resolutionLabel.contains("已有") == true)
        let pet = analysis.prompts.first(where: { $0.key == petKey() })
        XCTAssertEqual(pet?.count, 1)
        XCTAssertTrue(pet?.resolutionLabel.contains("待分类") == true)

        XCTAssertEqual(try TransactionRepository(manager: manager).totalCount(), 0)
        XCTAssertEqual(try CategoryRepository(manager: manager).fetchAll().count, countCategoriesBefore)
        XCTAssertEqual(try TagRepository(manager: manager).fetchAll().count, countTagsBefore)
        XCTAssertEqual(try service.recentBatches().count, 0)
    }

    func testExplicitCreatePlanAndSkipDuplicatesImport() throws {
        let analysis = try checkAnalysis(createPet: true)
        XCTAssertEqual(analysis.newCategoryCount, 2)
        let pet = analysis.prompts.first(where: { $0.key == petKey() })
        XCTAssertTrue(pet?.resolutionLabel.contains("将新建") == true)
        // Source IDs from an unknown provider are only a suspicion; they are
        // not globally unique identity evidence.
        XCTAssertEqual(analysis.certainDuplicateCount, 0)
        XCTAssertEqual(analysis.possibleDuplicateCount, 1)
        XCTAssertEqual(analysis.importableCount(skippingPossibleDuplicates: true), 2)
        XCTAssertEqual(analysis.importableCount(skippingPossibleDuplicates: false), 3)

        XCTAssertThrowsError(try service.execute(analysis, skippingPossibleDuplicates: true, excludingInvalid: false))
        XCTAssertEqual(try TransactionRepository(manager: manager).totalCount(), 0)

        let report = try service.execute(analysis, skippingPossibleDuplicates: true, excludingInvalid: true)
        XCTAssertEqual(report.importedCount, 2)
        XCTAssertEqual(report.skippedDuplicateCount, 1)
        XCTAssertEqual(report.invalidCount, 2)
        XCTAssertEqual(report.createdCategoryCount, 2)
        XCTAssertEqual(report.createdTagCount, 1)
        XCTAssertEqual(report.issues.count, 2)

        let txRepo = TransactionRepository(manager: manager)
        XCTAssertEqual(try txRepo.totalCount(), 2)
        let categories = try CategoryRepository(manager: manager).fetchAll()
        let petRoot = try XCTUnwrap(categories.first(where: { $0.name == "宠物" && $0.parentId == nil }))
        let petChild = try XCTUnwrap(categories.first(where: { $0.name == "猫粮" && $0.parentId == petRoot.id }))
        XCTAssertEqual(petChild.type, .expense)
        let petSearch = try txRepo.search(filter: SearchFilter(type: .expense).withCategory(petRoot.id))
        XCTAssertEqual(petSearch.totalCount, 1)
        let tags = try TagRepository(manager: manager).fetchAll()
        XCTAssertTrue(tags.contains(where: { $0.name == "宠物" }))
        XCTAssertEqual(try service.recentBatches().count, 1)
        XCTAssertEqual(try service.recentBatches().first?.importedCount, 2)

        let imported = try txRepo.search(filter: SearchFilter(keyword: "猫粮"))
        XCTAssertEqual(imported.totalCount, 1)
        XCTAssertEqual(imported.items.first?.transaction.importBatchId, report.batchId)
        XCTAssertEqual(imported.items.first?.transaction.sourceRecordId, "src-2")
        XCTAssertEqual(imported.items.first?.category.id, petChild.id)
    }

    func testUserMayChooseToImportSuspectedContentDuplicates() throws {
        let csv = """
        日期,类型,金额,一级分类,二级分类,商户,备注
        2026-03-01,支出,35.50,餐饮,早餐,店A,早餐
        2026-03-01,支出,35.50,餐饮,早餐,店A,早餐
        """
        let table = try self.table(from: csv)
        let analysis = try service.analyze(table: table, mapping: .guessed(headers: table.headers))
        XCTAssertEqual(analysis.validCount, 2)
        XCTAssertEqual(analysis.certainDuplicateCount, 0)
        XCTAssertEqual(analysis.possibleDuplicateCount, 1)
        XCTAssertEqual(analysis.importableCount(skippingPossibleDuplicates: false), 2)
        XCTAssertEqual(analysis.importableCount(skippingPossibleDuplicates: true), 1)

        // Legitimate identical purchases must not be auto-removed.
        let report = try service.execute(analysis, skippingPossibleDuplicates: false, excludingInvalid: true)
        XCTAssertEqual(report.importedCount, 2)
        XCTAssertEqual(report.skippedDuplicateCount, 0)
        XCTAssertEqual(try TransactionRepository(manager: manager).totalCount(), 2)

        let second = try service.analyze(table: table, mapping: .guessed(headers: table.headers))
        XCTAssertEqual(second.certainDuplicateCount, 0)
        XCTAssertEqual(second.possibleDuplicateCount, 2)
        XCTAssertThrowsError(try service.execute(second, skippingPossibleDuplicates: true,
                                                  excludingInvalid: true))
        XCTAssertEqual(try TransactionRepository(manager: manager).totalCount(), 2)
    }

    func testReanalysisFlagsExistingSourceIds() throws {
        let analysis = try checkAnalysis(createPet: true)
        _ = try service.execute(analysis, skippingPossibleDuplicates: true, excludingInvalid: true)
        let second = try service.analyze(
            table: try checkTable(), mapping: ImportColumnMapping.guessed(headers: try checkTable().headers),
            categoryChoices: [petKey(): .existing(
                try CategoryRepository(manager: manager).fetchAll()
                    .first(where: { $0.name == "猫粮" })!.id
            )]
        )
        XCTAssertEqual(second.validCount, 3)
        XCTAssertEqual(second.duplicateCount, 3)
        XCTAssertTrue(second.validRows.first?.duplicateReason?.contains("来源记录 ID") == true)
    }

    func testDuplicateDetectionByFingerprintWhenNoSourceID() throws {
        let existing = try TestSupport.addTransaction(
            manager: manager, amount: 3550, date: "2026-03-01",
            categoryId: "cat-expense-breakfast", merchant: "店A", note: "早餐"
        )
        let csv = """
        日期,类型,金额,一级分类,二级分类,商户,备注
        2026-03-01,支出,35.50,餐饮,早餐,店A,早餐
        """
        let table = try self.table(from: csv)
        let analysis = try service.analyze(table: table, mapping: .guessed(headers: table.headers))
        XCTAssertEqual(analysis.validCount, 1)
        XCTAssertEqual(analysis.duplicateCount, 1)
        XCTAssertTrue(analysis.validRows[0].duplicateReason?.contains("相同") == true)
        XCTAssertEqual(analysis.validRows[0].categoryKey,
                       ImportService.categoryKey(type: .expense, pathNames: ["餐饮", "早餐"]))
        XCTAssertNotEqual(existing.id, "")
    }

    func testUnmappedCategoryFallsBackToSystemCategory() throws {
        let csv = """
        日期,类型,金额,一级分类,二级分类
        2026-03-01,支出,15.00,未知分类,未知子类
        """
        let table = try self.table(from: csv)
        let analysis = try service.analyze(table: table, mapping: .guessed(headers: table.headers))
        XCTAssertEqual(analysis.validCount, 1)
        XCTAssertEqual(analysis.newCategoryCount, 0)
        let report = try service.execute(analysis, skippingPossibleDuplicates: true, excludingInvalid: true)
        XCTAssertEqual(report.importedCount, 1)
        let tx = try XCTUnwrap(try TransactionRepository(manager: manager).search(filter: SearchFilter()).items.first)
        XCTAssertEqual(tx.transaction.categoryId, SeedData.systemExpenseCategoryId)
    }

    func testExecuteRollsBackBatchNewCategoriesAndRowsOnFailure() throws {
        let analysis = try checkAnalysis(createPet: true)
        let existing = try XCTUnwrap(try CategoryRepository(manager: manager).fetchAll().first)
        let bad = ImportAnalysis(
            table: analysis.table, mapping: analysis.mapping, totalRowCount: analysis.totalRowCount,
            validRows: analysis.validRows, issues: analysis.issues, prompts: analysis.prompts,
            categoriesToCreate: analysis.categoriesToCreate + [existing],
            categoryTargetByKey: analysis.categoryTargetByKey, newTagNames: analysis.newTagNames,
            baseCurrency: analysis.baseCurrency,
            ledgerStateToken: analysis.ledgerStateToken
        )
        XCTAssertThrowsError(try service.execute(bad, skippingPossibleDuplicates: true, excludingInvalid: true))
        XCTAssertEqual(try TransactionRepository(manager: manager).totalCount(), 0)
        XCTAssertEqual(try service.recentBatches().count, 0)
        let categories = try CategoryRepository(manager: manager).fetchAll()
        XCTAssertFalse(categories.contains(where: { $0.name == "宠物" }))
        XCTAssertFalse(try TagRepository(manager: manager).fetchAll().contains(where: { $0.name == "宠物" }))
    }

    // MARK: - CSV & XLSX files

    private func fixtureURL(_ name: String, _ ext: String) throws -> URL {
        let bundle = Bundle(for: type(of: self))
        return try XCTUnwrap(bundle.url(forResource: name, withExtension: ext))
    }

    func testCSVFixtureLoadsQuotesAndImportsAllRows() throws {
        let url = try fixtureURL("import-valid", "csv")
        let table = try TabularFile.load(url: url)
        XCTAssertEqual(table.format, .csv)
        XCTAssertEqual(table.rows.count, 4)
        XCTAssertEqual(table.rows[1][7], "咖啡, 可颂")
        let mapping = ImportColumnMapping.guessed(headers: table.headers)
        let analysis = try service.analyze(table: table, mapping: mapping)
        XCTAssertEqual(analysis.validCount, 4)
        XCTAssertEqual(analysis.invalidCount, 0)
        XCTAssertEqual(analysis.duplicateCount, 0)
        XCTAssertEqual(analysis.newTagNames, [])
        let report = try service.execute(analysis, skippingPossibleDuplicates: true, excludingInvalid: true)
        XCTAssertEqual(report.importedCount, 4)
        XCTAssertEqual(try TransactionRepository(manager: manager).totalCount(), 4)
    }

    func testXLSXFixtureParsesSharedStringsAndDateStylesThenImports() throws {
        let url = try fixtureURL("import-valid", "xlsx")
        let table = try TabularFile.load(url: url)
        XCTAssertEqual(table.format, .xlsx)
        XCTAssertEqual(table.headers.count, 9)
        XCTAssertEqual(table.rows.count, 3)
        XCTAssertEqual(table.rows[0][0], "2026-03-01")
        XCTAssertEqual(table.rows[0][1], "支出")
        XCTAssertEqual(table.rows[0][2], "35.50")
        XCTAssertEqual(table.rows[0][3], "餐饮")
        XCTAssertEqual(table.rows[1][0], "2026-03-02")
        XCTAssertEqual(table.rows[2][0], "2026-03-03")
        XCTAssertEqual(table.rows[2][1], "收入")

        let mapping = ImportColumnMapping.guessed(headers: table.headers)
        let petKey = ImportService.categoryKey(type: .expense, pathNames: ["宠物", "猫粮"])
        let analysis = try service.analyze(table: table, mapping: mapping, categoryChoices: [petKey: .create])
        XCTAssertEqual(analysis.validCount, 3)
        XCTAssertEqual(analysis.invalidCount, 0)
        XCTAssertEqual(analysis.newCategoryCount, 2)
        XCTAssertEqual(analysis.newTagNames, ["宠物"])
        let report = try service.execute(analysis, skippingPossibleDuplicates: true, excludingInvalid: true)
        XCTAssertEqual(report.importedCount, 3)
        XCTAssertEqual(try TransactionRepository(manager: manager).totalCount(), 3)
        let income = try TransactionRepository(manager: manager).search(
            filter: SearchFilter(type: .income)
        )
        XCTAssertEqual(income.totalCount, 1)
        XCTAssertEqual(income.incomeMinor, 850000)
    }
}

private extension SearchFilter {
    func withCategory(_ id: String) -> SearchFilter {
        var copy = self
        copy.categoryIds = [id]
        return copy
    }
}
