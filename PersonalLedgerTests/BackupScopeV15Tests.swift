import XCTest
@testable import PersonalLedger

final class BackupScopeV15Tests: XCTestCase {
    private var directory: URL!
    private var source: DatabaseManager!
    private var target: DatabaseManager!

    override func setUpWithError() throws {
        directory = try TestSupport.makeTemporaryDirectory(prefix: "PLBackupScopeV15")
        source = try DatabaseManager(url: directory.appendingPathComponent("source.sqlite"))
        target = try DatabaseManager(url: directory.appendingPathComponent("target.sqlite"))
    }

    override func tearDownWithError() throws {
        source = nil
        target = nil
        if let directory { try? FileManager.default.removeItem(at: directory) }
    }

    private func backupAll(manager: DatabaseManager, scope: BackupExportScope = .all) throws
        -> (backup: LedgerBackup, data: Data) {
        let backup = try BackupService.makeScopedBackup(manager: manager, scope: scope)
        return (backup, try BackupService.encode(backup))
    }

    func testScopedBackupFiltersByDateTypeAndParentCategoryWithReferenceClosure() throws {
        let tagged = try TestSupport.addTransaction(
            manager: source, amount: 1000, date: "2024-01-01",
            categoryId: "cat-expense-breakfast", tags: ["tag-family"], note: "含标签的早餐"
        )
        _ = try TestSupport.addTransaction(
            manager: source, amount: 2300, date: "2024-08-01",
            categoryId: "cat-expense-lunch", note: "午餐"
        )
        _ = try TestSupport.addTransaction(
            manager: source, amount: 3000, date: "2025-01-01",
            categoryId: "cat-expense-dinner", note: "范围之外"
        )
        _ = try TestSupport.addTransaction(
            manager: source, type: .income, amount: 5000, date: "2024-04-01",
            categoryId: "cat-income-salary", note: "范围之外的收入"
        )
        var sourceSettings = try SettingsRepository(manager: source).fetch()
        sourceSettings.appearance = AppearanceMode.dark.rawValue
        sourceSettings.defaultType = .income
        sourceSettings.backupReminderDays = 7
        try SettingsRepository(manager: source).update(sourceSettings)
        let scope = BackupExportScope(
            dateFrom: "2024-01-01", dateTo: "2024-12-31", type: .expense,
            categoryIds: ["cat-expense-dining"]
        )
        let backup = try BackupService.makeScopedBackup(manager: source, scope: scope)
        XCTAssertEqual(backup.formatVersion, 2)
        XCTAssertEqual(backup.exportScope, scope)
        XCTAssertEqual(backup.counts.transactions, 2)
        XCTAssertEqual(Set(backup.transactions.map(\.type)), [.expense])
        XCTAssertEqual(Set(backup.transactions.map(\.note)), ["含标签的早餐", "午餐"])
        XCTAssertTrue(backup.categories.contains { $0.id == "cat-expense-dining" })
        XCTAssertTrue(backup.categories.contains { $0.id == "cat-expense-breakfast" })
        XCTAssertTrue(backup.categories.contains { $0.id == "cat-expense-lunch" })
        XCTAssertFalse(backup.categories.contains { $0.id == "cat-expense-fun" })
        XCTAssertTrue(backup.categories.contains { $0.id == SeedData.systemExpenseCategoryId })
        XCTAssertTrue(backup.categories.contains { $0.id == SeedData.systemIncomeCategoryId })
        XCTAssertEqual(backup.tags.map(\.id), ["tag-family"])
        XCTAssertEqual(backup.transactionTags.count, 1)
        XCTAssertEqual(backup.transactionTags.first?.transactionId, tagged.id)
        XCTAssertEqual(backup.favoriteCategories?.count, 0)
        XCTAssertEqual(backup.merchantPresets?.count, 0)
        // A scoped backup never carries user preferences; app_settings is a
        // neutral schema placeholder with only the base currency.
        XCTAssertEqual(backup.appSettings.appearance, AppearanceMode.system.rawValue)
        XCTAssertEqual(backup.appSettings.defaultType, .expense)
        XCTAssertEqual(backup.appSettings.backupReminderDays, 30)
        XCTAssertEqual(backup.exportScope?.includeSettings, false)
        XCTAssertEqual(backup.exportScope?.dateFrom, "2024-01-01")
        XCTAssertEqual(backup.exportScope?.dateTo, "2024-12-31")
        XCTAssertEqual(backup.exportScope?.type, .expense)
        XCTAssertEqual(backup.exportScope?.categoryIds, ["cat-expense-dining"])
        XCTAssertNoThrow(try BackupService.validate(data: try BackupService.encode(backup)))
    }

    func testScopedBackupIsRejectedByFullRestoreAndLegacyBackupRemainsV1() throws {
        _ = try TestSupport.addTransaction(manager: source, amount: 1000, date: "2024-01-01")
        let full = try BackupService.makeBackup(manager: source)
        XCTAssertEqual(full.formatVersion, 1)
        XCTAssertNil(full.exportScope)

        let scoped = try BackupService.makeScopedBackup(manager: source, scope: .all)
        let data = try BackupService.encode(scoped)
        _ = try TestSupport.addTransaction(manager: target, amount: 777, date: "2023-01-01")
        let before = try TransactionRepository(manager: target).totalCount()
        XCTAssertThrowsError(try BackupService.restore(data: data, manager: target))
        XCTAssertEqual(try TransactionRepository(manager: target).totalCount(), before)

        // v2 without export_scope is still rejected (the old regression tests
        // set formatVersion=2 without a scope).
        var invalid = try BackupService.makeBackup(manager: source)
        invalid.formatVersion = 2
        XCTAssertThrowsError(try BackupService.validate(invalid))
    }

    func testMergeDefaultsToSkipExistingAndCanOverwriteSameID() throws {
        let original = try TestSupport.addTransaction(
            manager: source, amount: 1234, date: "2024-05-01",
            categoryId: "cat-expense-breakfast", tags: ["tag-family"], note: "备份里的版本"
        )
        let backup = try BackupService.makeScopedBackup(manager: source, scope: .all)

        let targetOnly = try TestSupport.addTransaction(
            manager: target, amount: 888, date: "2023-02-02",
            categoryId: "cat-expense-fun", note: "当前账本独有"
        )
        // Changing appearance proves a merge does not copy app settings.
        var settings = try SettingsRepository(manager: target).fetch()
        settings.appearance = AppearanceMode.dark.rawValue
        try SettingsRepository(manager: target).update(settings)

        let preview1 = try BackupMergeService.preview(
            backup: backup, scope: .all, policy: .skipExisting, manager: target
        )
        XCTAssertEqual(preview1.selectedTransactions, 1)
        XCTAssertEqual(preview1.addedTransactions, 1)
        XCTAssertEqual(preview1.skippedTransactions, 0)

        _ = try BackupMergeService.merge(
            backup: backup, scope: .all, policy: .skipExisting, manager: target
        )
        XCTAssertEqual(try TransactionRepository(manager: target).totalCount(), 2)
        XCTAssertNotNil(try TransactionRepository(manager: target).fetch(id: targetOnly.id))
        XCTAssertNotNil(try TransactionRepository(manager: target).fetch(id: original.id))
        XCTAssertEqual(try SettingsRepository(manager: target).fetch().appearance,
                       AppearanceMode.dark.rawValue)

        // Change the target copy without changing its ID.
        try target.write { db in
            try db.execute(sql: "UPDATE transactions SET amount_minor = 999, note = '当前修改版' WHERE id = ?",
                           arguments: [original.id])
        }
        let previewSkip = try BackupMergeService.preview(
            backup: backup, scope: .all, policy: .skipExisting, manager: target
        )
        XCTAssertEqual(previewSkip.addedTransactions, 0)
        XCTAssertEqual(previewSkip.skippedTransactions, 1)
        XCTAssertEqual(previewSkip.overwrittenTransactions, 0)
        _ = try BackupMergeService.merge(
            backup: backup, scope: .all, policy: .skipExisting, manager: target
        )
        let afterSkip = try XCTUnwrap(try TransactionRepository(manager: target).fetch(id: original.id))
        XCTAssertEqual(afterSkip.transaction.amountMinor, 999)
        XCTAssertEqual(afterSkip.transaction.note, "当前修改版")

        let previewOverwrite = try BackupMergeService.preview(
            backup: backup, scope: .all, policy: .overwriteExisting, manager: target
        )
        XCTAssertEqual(previewOverwrite.overwrittenTransactions, 1)
        XCTAssertEqual(previewOverwrite.skippedTransactions, 0)
        let result = try BackupMergeService.merge(
            backup: backup, scope: .all, policy: .overwriteExisting, manager: target
        )
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.safetyBackupURL.path))
        let afterOverwrite = try XCTUnwrap(try TransactionRepository(manager: target).fetch(id: original.id))
        XCTAssertEqual(afterOverwrite.transaction.amountMinor, 1234)
        XCTAssertEqual(afterOverwrite.transaction.note, "备份里的版本")
        XCTAssertNotNil(try TransactionRepository(manager: target).fetch(id: targetOnly.id))
        XCTAssertEqual(try TransactionRepository(manager: target).totalCount(), 2)
        XCTAssertEqual(try SettingsRepository(manager: target).fetch().appearance,
                       AppearanceMode.dark.rawValue)
    }

    func testMergeCreatesMissingCategoriesByPathAndTagsByName() throws {
        let now = "2024-01-01T00:00:00.000Z"
        try source.write { db in
            try CategoryRecord(id: "sjs-test-travel", name: "旅行", type: .expense, parentId: nil,
                               icon: "airplane", color: "#5D8AA8", sortOrder: 80, isActive: true,
                               isSystem: false, createdAt: now, updatedAt: now).insert(db)
            try CategoryRecord(id: "sjs-test-flight", name: "机票", type: .expense,
                               parentId: "sjs-test-travel", icon: "airplane", color: "#5D8AA8",
                               sortOrder: 0, isActive: true, isSystem: false,
                               createdAt: now, updatedAt: now).insert(db)
            try TagRecord(id: "sjs-test-tag", name: "迁移测试", color: "#B46A7A", sortOrder: 20,
                          createdAt: now, updatedAt: now).insert(db)
        }
        let added = try TestSupport.addTransaction(
            manager: source, amount: 5000, date: "2024-05-05",
            categoryId: "sjs-test-flight", tags: ["sjs-test-tag"], note: "需要新建分类标签"
        )
        let backup = try BackupService.makeScopedBackup(manager: source, scope: .all)
        XCTAssertEqual(backup.categories.count(where: { $0.id.hasPrefix("sjs-test") }), 2)

        let preview = try BackupMergeService.preview(
            backup: backup, scope: .all, policy: .skipExisting, manager: target
        )
        XCTAssertEqual(preview.newCategories, 2)
        XCTAssertEqual(preview.newTags, 1)
        _ = try BackupMergeService.merge(
            backup: backup, scope: .all, policy: .skipExisting, manager: target
        )

        let cats = try CategoryRepository(manager: target).fetchAll()
        let travel = try XCTUnwrap(cats.first { $0.name == "旅行" })
        let flight = try XCTUnwrap(cats.first { $0.name == "机票" })
        XCTAssertNil(travel.parentId)
        XCTAssertEqual(flight.parentId, travel.id)
        let merged = try XCTUnwrap(try TransactionRepository(manager: target).fetch(id: added.id))
        XCTAssertEqual(merged.transaction.categoryId, flight.id)
        let tags = try TagRepository(manager: target).fetchAll()
        let tag = try XCTUnwrap(tags.first { $0.name == "迁移测试" })
        let detail = try XCTUnwrap(try TransactionRepository(manager: target).fetch(id: added.id))
        XCTAssertTrue(detail.tags.contains { $0.id == tag.id })
    }

    func testMergeHonoursScopeOnAFullBackup() throws {
        let inRange = try TestSupport.addTransaction(
            manager: source, amount: 1000, date: "2024-06-01",
            categoryId: "cat-expense-breakfast", note: "范围内"
        )
        _ = try TestSupport.addTransaction(
            manager: source, amount: 2000, date: "2025-06-01",
            categoryId: "cat-expense-breakfast", note: "范围外"
        )
        _ = try TestSupport.addTransaction(
            manager: source, type: .income, amount: 3000, date: "2024-06-02",
            categoryId: "cat-income-salary", note: "范围外收入"
        )
        let full = try BackupService.makeBackup(manager: source)
        XCTAssertEqual(full.formatVersion, 1)
        let scope = BackupExportScope(dateFrom: "2024-01-01", dateTo: "2024-12-31", type: .expense)
        let preview = try BackupMergeService.preview(
            backup: full, scope: scope, policy: .skipExisting, manager: target
        )
        XCTAssertEqual(preview.selectedTransactions, 1)
        XCTAssertEqual(preview.addedTransactions, 1)
        _ = try BackupMergeService.merge(
            backup: full, scope: scope, policy: .skipExisting, manager: target
        )
        XCTAssertEqual(try TransactionRepository(manager: target).totalCount(), 1)
        let fetched = try XCTUnwrap(try TransactionRepository(manager: target).fetch(id: inRange.id))
        XCTAssertEqual(fetched.transaction.note, "范围内")
    }

    func testMergeRejectsDifferentBaseCurrency() throws {
        _ = try TestSupport.addTransaction(manager: source, amount: 1000, date: "2024-01-01")
        let backup = try BackupService.makeScopedBackup(manager: source, scope: .all)
        try target.write { db in
            try db.execute(sql: "UPDATE app_settings SET currency = 'USD' WHERE id = 1")
        }
        XCTAssertThrowsError(try BackupMergeService.preview(
            backup: backup, scope: .all, policy: .skipExisting, manager: target
        ))
        XCTAssertThrowsError(try BackupMergeService.merge(
            backup: backup, scope: .all, policy: .skipExisting, manager: target
        ))
    }

    func testScopeValidationRejectsReversedDates() throws {
        let scope = BackupExportScope(dateFrom: "2024-12-31", dateTo: "2024-01-01")
        XCTAssertThrowsError(try BackupService.makeScopedBackup(manager: source, scope: scope))
        XCTAssertNotNil(scope.validationProblem())
    }

    func testScopedBackupRestoreIsFreeRegardlessOfEntitlement() throws {
        let original = try TestSupport.addTransaction(
            manager: source, amount: 1890, date: "2024-03-12",
            categoryId: "cat-expense-breakfast", note: "free scope restore"
        )
        let backup = try BackupService.makeScopedBackup(manager: source, scope: .all)
        // The access table is the only feature-permission source. This table
        // must stay free even when a person has no StoreKit entitlement.
        XCTAssertTrue(FeatureAccessPolicy.current.allows(.selectiveMerge, isPro: false))
        _ = try BackupMergeService.merge(
            backup: backup, scope: .all, policy: .skipExisting, manager: target
        )
        XCTAssertNotNil(try TransactionRepository(manager: target).fetch(id: original.id))
        XCTAssertEqual(try TransactionRepository(manager: target).totalCount(), 1)
    }
}
