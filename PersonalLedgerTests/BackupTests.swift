import XCTest
@testable import PersonalLedger

final class BackupTests: XCTestCase {
    private var manager: DatabaseManager!
    private var directory: URL!

    override func setUpWithError() throws {
        directory = try TestSupport.makeTemporaryDirectory(prefix: "PLBackupTests")
        manager = try DatabaseManager(url: directory.appendingPathComponent("ledger.sqlite"))
    }

    override func tearDownWithError() throws {
        manager = nil
        if let directory { try? FileManager.default.removeItem(at: directory) }
    }

    func testBackupEncodeDecodeValidateAndCounts() throws {
        _ = try TestSupport.addTransaction(
            manager: manager, amount: 3550, date: "2026-03-01",
            categoryId: "cat-expense-breakfast", tags: ["tag-family"],
            merchant: "早餐店", note: "豆浆和包子"
        )
        let backup = try BackupService.makeBackup(manager: manager)
        XCTAssertEqual(backup.formatVersion, 1)
        XCTAssertEqual(backup.schemaVersion, 7)
        XCTAssertEqual(backup.currency, "CNY")
        XCTAssertEqual(backup.counts.transactions, 1)
        XCTAssertEqual(backup.counts.categories, backup.categories.count)
        XCTAssertEqual(backup.counts.tags, backup.tags.count)
        XCTAssertEqual(backup.counts.templates, backup.templates?.count)
        XCTAssertNotNil(backup.templates)
        XCTAssertEqual(backup.counts.favoriteCategories, backup.favoriteCategories?.count)
        XCTAssertEqual(backup.counts.merchantPresets, backup.merchantPresets?.count)
        XCTAssertNotNil(backup.favoriteCategories)
        XCTAssertNotNil(backup.merchantPresets)
        XCTAssertEqual(backup.transactionTags.count, 1)
        XCTAssertEqual(backup.transactions.first?.amountMinor, 3550)
        XCTAssertEqual(backup.transactions.first?.categoryId, "cat-expense-breakfast")

        let data = try BackupService.encode(backup)
        let decoded = try BackupService.decode(data: data)
        XCTAssertEqual(decoded.counts, backup.counts)
        XCTAssertEqual(decoded.transactions.first?.id, backup.transactions.first?.id)
        XCTAssertNoThrow(try BackupService.validate(decoded))
        let text = String(data: data, encoding: .utf8) ?? ""
        XCTAssertTrue(text.contains("\"format_version\""))
        XCTAssertTrue(text.contains("\"transaction_date\""))
        XCTAssertFalse(text.contains("\"transactionDate\""))
    }

    func testRestoreReplacesCurrentDataAndCreatesSafetyBackup() throws {
        let original = try TestSupport.addTransaction(
            manager: manager, amount: 3550, date: "2026-03-01",
            categoryId: "cat-expense-breakfast", tags: ["tag-family"], note: "原账单"
        )
        let snapshot = try BackupService.makeBackup(manager: manager)
        let data = try BackupService.encode(snapshot)

        let added = try TestSupport.addTransaction(
            manager: manager, amount: 9900, date: "2026-03-02",
            categoryId: "cat-expense-fun", note: "恢复后会消失"
        )
        _ = try TagRepository(manager: manager).create(name: "恢复后会消失的标签", color: "#112233")
        XCTAssertEqual(try TransactionRepository(manager: manager).totalCount(), 2)

        let result = try BackupService.restore(data: data, manager: manager)
        let repo = TransactionRepository(manager: manager)
        XCTAssertEqual(try repo.totalCount(), 1)
        XCTAssertNotNil(try repo.fetch(id: original.id))
        XCTAssertNil(try repo.fetch(id: added.id))
        XCTAssertTrue(try TagRepository(manager: manager).fetchAll().allSatisfy { $0.name != "恢复后会消失的标签" })
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.safetyBackupURL.path))
        let safetyData = try Data(contentsOf: result.safetyBackupURL)
        let safetyBackup = try BackupService.validate(data: safetyData)
        XCTAssertEqual(safetyBackup.counts.transactions, 2)
        XCTAssertTrue(result.summary.contains("1 笔账单"))

        // The live manager/service objects are reused after the atomic queue swap.
        let restoredSnapshot = try BackupService.makeBackup(manager: manager)
        XCTAssertEqual(restoredSnapshot.counts.transactions, 1)
        _ = try TestSupport.addTransaction(
            manager: manager, amount: 500, date: "2026-03-03",
            categoryId: "cat-expense-metro"
        )
        XCTAssertEqual(try repo.totalCount(), 2)
    }

    func testImportProvenanceRoundTripsThroughBackup() throws {
        let batch = ImportBatchRecord(
            id: "batch-test", source: "CSV", fileName: "fixture.csv",
            importedAt: "2026-03-01T00:00:00.000Z", totalCount: 1,
            importedCount: 1, skippedDuplicateCount: 0, errorCount: 0,
            resultSummary: "ok"
        )
        try manager.write { db in
            try batch.insert(db)
            let transaction = LedgerTransaction(
                id: "imported-tx", type: .expense, amountMinor: 1234,
                transactionDate: "2026-03-01", categoryId: "cat-expense-snack",
                merchant: "店", note: "导入", createdAt: LedgerDateFormat.now(),
                updatedAt: LedgerDateFormat.now(), importBatchId: batch.id,
                sourceRecordId: "source-123"
            )
            try transaction.insert(db)
        }
        let backup = try BackupService.makeBackup(manager: manager)
        XCTAssertEqual(backup.importBatches.count, 1)
        XCTAssertEqual(backup.transactions.first?.sourceRecordId, "source-123")
        XCTAssertEqual(backup.transactions.first?.importBatchId, "batch-test")
        let restored = try BackupService.restore(data: try BackupService.encode(backup), manager: manager)
        XCTAssertTrue(FileManager.default.fileExists(atPath: restored.safetyBackupURL.path))
        let fetch = try TransactionRepository(manager: manager).fetch(id: "imported-tx")
        XCTAssertEqual(fetch?.transaction.sourceRecordId, "source-123")
        XCTAssertEqual(fetch?.transaction.importBatchId, "batch-test")
    }

    func testInvalidBackupsAreRejectedWithoutTouchingLiveData() throws {
        _ = try TestSupport.addTransaction(
            manager: manager, amount: 1000, date: "2026-03-01",
            categoryId: "cat-expense-breakfast"
        )
        let live = try BackupService.makeBackup(manager: manager)
        let repo = TransactionRepository(manager: manager)

        var future = live
        future.formatVersion = 2
        XCTAssertThrowsError(try BackupService.validate(future))
        XCTAssertThrowsError(try BackupService.restore(data: try BackupService.encode(future), manager: manager))

        var wrongCounts = live
        wrongCounts.counts.transactions = 99
        XCTAssertThrowsError(try BackupService.validate(wrongCounts))

        var brokenReference = live
        brokenReference.transactions[0].categoryId = "category-does-not-exist"
        XCTAssertThrowsError(try BackupService.validate(brokenReference))

        var duplicateID = live
        duplicateID.transactions.append(live.transactions[0])
        XCTAssertThrowsError(try BackupService.validate(duplicateID))

        var wrongCurrency = live
        wrongCurrency.currency = "USD"
        XCTAssertThrowsError(try BackupService.validate(wrongCurrency))

        XCTAssertEqual(try repo.totalCount(), 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.url!.deletingLastPathComponent()
            .appendingPathComponent("SafetyBackups").path))
        XCTAssertThrowsError(try BackupService.decode(data: Data("not json".utf8)))
    }

    func testBackupValidatesPerTypeFavoriteLimitAndDecodesUTF8BOM() throws {
        let categories = CategoryRepository(manager: manager)
        let expenseLeaves = try categories.fetchAll()
            .filter { $0.type == .expense && !$0.isSystem && $0.parentId != nil }
        let incomeLeaves = try categories.fetchAll()
            .filter { $0.type == .income && !$0.isSystem }
        XCTAssertGreaterThanOrEqual(expenseLeaves.count, 5)
        XCTAssertGreaterThanOrEqual(incomeLeaves.count, 3)

        // 5 expense favorites + 3 income favorites = 8 total (valid per-type <= 5)
        try categories.replaceFavoriteCategories(
            type: .expense,
            orderedIds: Array(expenseLeaves.prefix(5).map(\.id))
        )
        try categories.replaceFavoriteCategories(
            type: .income,
            orderedIds: Array(incomeLeaves.prefix(3).map(\.id))
        )

        let backup = try BackupService.makeBackup(manager: manager)
        XCTAssertEqual(backup.favoriteCategories?.count, 8)
        XCTAssertNoThrow(try BackupService.validate(backup))

        // UTF-8 BOM-prefixed JSON backup must still decode and restore cleanly
        let encoded = try BackupService.encode(backup)
        var bomData = Data([0xEF, 0xBB, 0xBF])
        bomData.append(encoded)
        let decoded = try BackupFileCodec.decode(bomData)
        XCTAssertEqual(decoded.backup.favoriteCategories?.count, 8)
        let result = try BackupService.restore(data: decoded.raw, manager: manager)
        XCTAssertFalse(result.summary.isEmpty)

        // Exceeding 5 favorites within a single type must still be rejected
        var invalid = backup
        if expenseLeaves.count >= 6 {
            let now = LedgerDateFormat.now()
            invalid.favoriteCategories?.append(
                FavoriteCategoryRecord(categoryId: expenseLeaves[5].id, sortOrder: 5, createdAt: now)
            )
            invalid.counts.favoriteCategories = invalid.favoriteCategories?.count
            XCTAssertThrowsError(try BackupService.validate(invalid))
        }
    }

    func testSelectiveMergeRejectsHierarchyConflictBeforeWriting() throws {
        let categories = CategoryRepository(manager: manager)
        let txRepo = TransactionRepository(manager: manager)

        // Create a standalone root category and record a bill on it, then back up.
        let standalone = try categories.create(CategoryDraft(
            name: "独立大类", type: .expense, parentId: nil, icon: "tag.fill", color: "#1C564A"
        ))
        let tx = try txRepo.save(draft: TransactionDraft(
            type: .expense, amountMinor: 5_000, transactionDate: "2026-04-01",
            categoryId: standalone.id, tagIds: [], merchant: "", note: "旧账单"
        ))
        let backup = try BackupService.makeBackup(manager: manager)

        // Later in live ledger: delete the bill and add a child under standalone,
        // turning `standalone` into a parent category.
        try txRepo.delete(id: tx.id)
        _ = try categories.create(CategoryDraft(
            name: "新二级", type: .expense, parentId: standalone.id, icon: "tag.fill", color: "#1C564A"
        ))

        // Merging the old backup transaction targeting `standalone` must fail
        // cleanly instead of violating the leaf-only category invariant.
        XCTAssertThrowsError(try BackupMergeService.merge(
            backup: backup,
            scope: BackupExportScope(),
            policy: .skipExisting,
            manager: manager
        ))
        XCTAssertEqual(try txRepo.totalCount(), 0)
    }
}
