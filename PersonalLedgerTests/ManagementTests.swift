import XCTest
@testable import PersonalLedger

final class ManagementTests: XCTestCase {
    private var manager: DatabaseManager!
    private var categories: CategoryRepository!
    private var transactions: TransactionRepository!

    override func setUpWithError() throws {
        manager = try TestSupport.manager()
        categories = CategoryRepository(manager: manager)
        transactions = TransactionRepository(manager: manager)
    }

    private func newCategoryDraft(name: String, type: TransactionType = .expense,
                                  parentId: String? = nil) -> CategoryDraft {
        CategoryDraft(name: name, type: type, parentId: parentId,
                      icon: "tag.fill", color: "#5D8AA8", isActive: true)
    }

    func testCategoryHierarchyUniquenessAndMaxTwoLevels() throws {
        let root = try categories.create(newCategoryDraft(name: "测试分类"))
        XCTAssertNil(root.parentId)
        let child = try categories.create(newCategoryDraft(name: "测试子类", parentId: root.id))
        XCTAssertEqual(child.parentId, root.id)
        XCTAssertThrowsError(try categories.create(newCategoryDraft(name: "测试子类", parentId: root.id)))
        XCTAssertThrowsError(try categories.create(newCategoryDraft(name: "孙分类", parentId: child.id)))
        XCTAssertThrowsError(try categories.create(newCategoryDraft(name: "测试分类")))
        XCTAssertThrowsError(try categories.create(newCategoryDraft(name: "收入测试", type: .income, parentId: root.id)))

        XCTAssertThrowsError(try transactions.save(draft: TestSupport.draft(
            amount: 500, date: "2026-03-01", categoryId: root.id
        )))
        let childTransaction = try transactions.save(draft: TestSupport.draft(
            amount: 500, date: "2026-03-01", categoryId: child.id
        ))
        XCTAssertEqual(childTransaction.categoryId, child.id)
    }

    func testAddingChildToReferencedParentIsBlocked() throws {
        XCTAssertThrowsError(try categories.create(newCategoryDraft(
            name: "测试子类", parentId: "cat-expense-lunch"
        )))
        _ = try TestSupport.addTransaction(
            manager: manager, amount: 2000, date: "2026-03-01", categoryId: "cat-expense-fun"
        )
        XCTAssertThrowsError(try categories.create(newCategoryDraft(
            name: "电影分级", parentId: "cat-expense-fun"
        )))
    }

    func testInactiveCategoryStillParticipatesInHistoryAndSearchButNotNewEntries() throws {
        _ = try TestSupport.addTransaction(
            manager: manager, amount: 5000, date: "2026-03-12", categoryId: "cat-expense-fun"
        )
        try categories.setActive(id: "cat-expense-fun", isActive: false)
        let fetched = try transactions.fetchAll(inMonthOf: DateOnly(string: "2026-03-01")!)
        XCTAssertEqual(fetched.first?.transaction.categoryId, "cat-expense-fun")
        let search = try transactions.search(filter: SearchFilter.month(
            DateOnly(string: "2026-03-01")!, type: .expense
        )
        .withCategory("cat-expense-fun"))
        XCTAssertEqual(search.totalCount, 1)
        let snapshot = try AnalyticsRepository(manager: manager).snapshot(
            for: .make(kind: .month, anchor: DateOnly(string: "2026-03-01")!)
        )
        XCTAssertEqual(snapshot.expenseMinor, 5000)
        XCTAssertEqual(snapshot.expenseCategories.first?.name, "娱乐")
        XCTAssertThrowsError(try transactions.save(draft: TestSupport.draft(
            amount: 100, date: "2026-03-13", categoryId: "cat-expense-fun"
        )))
        try categories.setActive(id: "cat-expense-fun", isActive: true)
        XCTAssertNoThrow(try transactions.save(draft: TestSupport.draft(
            amount: 100, date: "2026-03-13", categoryId: "cat-expense-fun"
        )))
    }

    func testDeleteBlocksReferencesChildrenAndSystemCategoryThenMigrationWorks() throws {
        let tx = try TestSupport.addTransaction(
            manager: manager, amount: 5000, date: "2026-03-12", categoryId: "cat-expense-fun"
        )
        XCTAssertThrowsError(try categories.delete(id: "cat-expense-fun"))
        XCTAssertThrowsError(try categories.delete(id: "cat-expense-dining"))
        XCTAssertThrowsError(try categories.delete(id: SeedData.systemExpenseCategoryId))
        XCTAssertThrowsError(try categories.setActive(id: SeedData.systemExpenseCategoryId, isActive: false))

        let target = try categories.create(newCategoryDraft(name: "迁移目标"))
        let counts = try categories.referenceCounts(id: "cat-expense-fun")
        XCTAssertEqual(counts.transactions, 1)
        XCTAssertEqual(counts.children, 0)
        try categories.migrateAndDelete(sourceId: "cat-expense-fun", targetId: target.id)
        XCTAssertNil(try categories.fetch(id: "cat-expense-fun"))
        XCTAssertEqual(try transactions.fetch(id: tx.id)?.transaction.categoryId, target.id)
        XCTAssertNoThrow(try transactions.fetch(id: tx.id))

        XCTAssertThrowsError(try categories.migrateAndDelete(
            sourceId: "cat-expense-health", targetId: "cat-expense-dining"
        ))
        XCTAssertThrowsError(try categories.migrateAndDelete(
            sourceId: "cat-expense-health", targetId: "cat-income-salary"
        ))
    }

    func testDeletingUnreferencedCategorySucceeds() throws {
        let category = try categories.create(newCategoryDraft(name: "可删分类"))
        try categories.delete(id: category.id)
        XCTAssertNil(try categories.fetch(id: category.id))
    }

    func testTagUniquenessDeletionKeepsTransactionsAndDetachesRelations() throws {
        let tags = TagRepository(manager: manager)
        let created = try tags.create(name: "出行", color: "#123456")
        XCTAssertThrowsError(try tags.create(name: "出行", color: "#ABCDEF"))
        XCTAssertThrowsError(try tags.create(name: "出行", color: "#ABCDEF"))
        let tx = try TestSupport.addTransaction(
            manager: manager, amount: 1200, date: "2026-03-01",
            categoryId: "cat-expense-breakfast", tags: ["tag-family", created.id]
        )
        XCTAssertEqual(try tags.fetchAllWithUsage().first(where: { $0.tag.id == created.id })?.transactionCount, 1)
        try tags.delete(id: "tag-family")
        let detail = try transactions.fetch(id: tx.id)
        XCTAssertNotNil(detail)
        XCTAssertEqual(detail?.tags.map(\.id), [created.id])
        XCTAssertTrue(try tags.fetchAll().allSatisfy { $0.id != "tag-family" })
    }

    func testTagAndCategorySortOrderPersist() throws {
        let tags = TagRepository(manager: manager)
        let original = try tags.fetchAll()
        let reversed = Array(original.reversed()).map(\.id)
        try tags.reorder(orderedIds: reversed)
        XCTAssertEqual(try tags.fetchAll().map(\.id), reversed)

        var childDraft = newCategoryDraft(name: "排序子类", parentId: "cat-expense-health")
        // cat-expense-health is a leaf root, so adding a child is allowed.
        _ = try categories.create(childDraft)
        childDraft.name = "排序子类二"
        _ = try categories.create(childDraft)
        let children = try categories.fetchAll().filter { $0.parentId == "cat-expense-health" }
        let childIds = children.map(\.id).reversed().map { $0 }
        try categories.reorder(type: .expense, parentId: "cat-expense-health", orderedIds: Array(childIds))
        let reordered = try categories.fetchAll().filter { $0.parentId == "cat-expense-health" }
            .sorted { $0.sortOrder < $1.sortOrder }.map(\.id)
        XCTAssertEqual(reordered, Array(childIds))
    }

    func testCategoryUsageStatsAndParentEffectiveCountRollup() throws {
        _ = try TestSupport.addTransaction(
            manager: manager, amount: 1500, date: "2026-03-01", categoryId: "cat-expense-breakfast"
        )
        _ = try TestSupport.addTransaction(
            manager: manager, amount: 2800, date: "2026-03-05", categoryId: "cat-expense-lunch"
        )
        _ = try TestSupport.addTransaction(
            manager: manager, amount: 3200, date: "2026-03-10", categoryId: "cat-expense-lunch"
        )
        _ = try TestSupport.addTransaction(
            manager: manager, amount: 4500, date: "2026-03-08", categoryId: "cat-expense-fun"
        )

        let all = try categories.fetchAll()
        let stats = try categories.fetchUsageStats()
        XCTAssertEqual(stats["cat-expense-breakfast"]?.transactionCount, 1)
        XCTAssertEqual(stats["cat-expense-breakfast"]?.lastUsedDate, "2026-03-01")
        XCTAssertEqual(stats["cat-expense-lunch"]?.transactionCount, 2)
        XCTAssertEqual(stats["cat-expense-lunch"]?.lastUsedDate, "2026-03-10")
        XCTAssertEqual(stats["cat-expense-fun"]?.transactionCount, 1)
        XCTAssertNil(stats["cat-expense-dining"])

        let dining = try XCTUnwrap(all.first(where: { $0.id == "cat-expense-dining" }))
        let fun = try XCTUnwrap(all.first(where: { $0.id == "cat-expense-fun" }))
        XCTAssertEqual(CategoryRepository.effectiveUsageCount(for: dining, in: all, stats: stats), 3)
        XCTAssertEqual(CategoryRepository.effectiveUsageCount(for: fun, in: all, stats: stats), 1)
    }

    func testDuplicateCategoryNameGroupsAndDisambiguationKeys() throws {
        // Create two same-type duplicate name collisions across levels:
        // 1) "娱乐" as primary (cat-expense-fun) and "餐饮 / 娱乐"
        // 2) "电影" under "餐饮" and "电影" under "交通"
        let diningFun = try categories.create(newCategoryDraft(name: "娱乐", parentId: "cat-expense-dining"))
        let diningMovie = try categories.create(newCategoryDraft(name: "电影", parentId: "cat-expense-dining"))
        let transportMovie = try categories.create(newCategoryDraft(name: "电影", parentId: "cat-expense-transport"))
        // Same name in income must NOT collide with expense.
        _ = try categories.create(newCategoryDraft(name: "娱乐", type: .income, parentId: nil))

        _ = try TestSupport.addTransaction(
            manager: manager, amount: 5000, date: "2026-03-02", categoryId: "cat-expense-fun"
        )
        _ = try TestSupport.addTransaction(
            manager: manager, amount: 3000, date: "2026-03-03", categoryId: "cat-expense-fun"
        )
        _ = try TestSupport.addTransaction(
            manager: manager, amount: 1800, date: "2026-03-04", categoryId: diningFun.id
        )
        _ = try TestSupport.addTransaction(
            manager: manager, amount: 4200, date: "2026-03-05", categoryId: diningMovie.id
        )

        let all = try categories.fetchAll()
        let stats = try categories.fetchUsageStats()
        let expenseGroups = CategoryRepository.duplicateNameGroups(in: all, type: .expense, stats: stats)
        let incomeGroups = CategoryRepository.duplicateNameGroups(in: all, type: .income, stats: stats)

        XCTAssertTrue(incomeGroups.isEmpty)
        XCTAssertEqual(expenseGroups.count, 2)
        // Sorted by totalTransactions desc: "娱乐" (3) before "电影" (1).
        XCTAssertEqual(expenseGroups[0].displayName, "娱乐")
        XCTAssertEqual(expenseGroups[0].totalTransactions, 3)
        XCTAssertEqual(expenseGroups[0].categories.map(\.id), ["cat-expense-fun", diningFun.id])

        XCTAssertEqual(expenseGroups[1].displayName, "电影")
        XCTAssertEqual(expenseGroups[1].totalTransactions, 1)
        XCTAssertEqual(expenseGroups[1].categories.map(\.id), [diningMovie.id, transportMovie.id])

        let duplicateKeys = CategoryRepository.duplicateDisplayNameKeys(in: all, type: .expense)
        XCTAssertTrue(duplicateKeys.contains("娱乐"))
        XCTAssertTrue(duplicateKeys.contains("电影"))
        XCTAssertFalse(duplicateKeys.contains("午餐"))
    }

    func testCategoryQueryMatchesNameParentAndFullPathTokens() throws {
        let all = try categories.fetchAll()
        let byId = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        let lunch = try XCTUnwrap(byId["cat-expense-lunch"])
        let fun = try XCTUnwrap(byId["cat-expense-fun"])

        XCTAssertEqual(CategoryRepository.fullPath(of: lunch, byId: byId), "餐饮 / 午餐")
        XCTAssertEqual(CategoryRepository.fullPath(of: fun, byId: byId), "娱乐")

        XCTAssertTrue(CategoryRepository.matchesQuery("午餐", category: lunch, byId: byId))
        XCTAssertTrue(CategoryRepository.matchesQuery("餐饮", category: lunch, byId: byId))
        XCTAssertTrue(CategoryRepository.matchesQuery("餐饮 午餐", category: lunch, byId: byId))
        XCTAssertTrue(CategoryRepository.matchesQuery("餐饮/午餐", category: lunch, byId: byId))
        XCTAssertFalse(CategoryRepository.matchesQuery("餐饮 地铁", category: lunch, byId: byId))
        XCTAssertFalse(CategoryRepository.matchesQuery("餐饮", category: fun, byId: byId))
    }

    func testDuplicateCategoryMergeMigratesTransactionsAndEliminatesCollision() throws {
        let diningFun = try categories.create(newCategoryDraft(name: "娱乐", parentId: "cat-expense-dining"))
        let txA = try TestSupport.addTransaction(
            manager: manager, amount: 2200, date: "2026-03-09", categoryId: diningFun.id
        )
        let txB = try TestSupport.addTransaction(
            manager: manager, amount: 3500, date: "2026-03-10", categoryId: "cat-expense-fun"
        )

        let before = CategoryRepository.duplicateNameGroups(
            in: try categories.fetchAll(), type: .expense, stats: try categories.fetchUsageStats()
        )
        XCTAssertEqual(before.count, 1)

        try categories.migrateAndDelete(sourceId: diningFun.id, targetId: "cat-expense-fun")

        let afterAll = try categories.fetchAll()
        let afterStats = try categories.fetchUsageStats()
        XCTAssertTrue(CategoryRepository.duplicateNameGroups(in: afterAll, type: .expense, stats: afterStats).isEmpty)
        XCTAssertNil(try categories.fetch(id: diningFun.id))
        XCTAssertEqual(try transactions.fetch(id: txA.id)?.transaction.categoryId, "cat-expense-fun")
        XCTAssertEqual(try transactions.fetch(id: txB.id)?.transaction.categoryId, "cat-expense-fun")
        XCTAssertEqual(afterStats["cat-expense-fun"]?.transactionCount, 2)
    }

    func testCategoryCreatedDateFormattingHandlesISOAndFallback() throws {
        let shanghai = TimeZone(identifier: "Asia/Shanghai")!
        let utc = TimeZone(secondsFromGMT: 0)!

        XCTAssertEqual(
            LedgerDateFormat.localDateString(from: "2026-03-01T18:30:15.123Z", timeZone: utc),
            "2026-03-01"
        )
        // 2026-03-01T18:30:15Z is 2026-03-02 02:30 in Asia/Shanghai (+08:00).
        XCTAssertEqual(
            LedgerDateFormat.localDateString(from: "2026-03-01T18:30:15.123Z", timeZone: shanghai),
            "2026-03-02"
        )
        XCTAssertEqual(
            LedgerDateFormat.localDateTimeString(from: "2026-03-01T18:30:15Z", timeZone: shanghai),
            "2026-03-02 02:30"
        )
        XCTAssertEqual(
            LedgerDateFormat.localDateString(from: "2025-11-08", timeZone: shanghai),
            "2025-11-08"
        )
        XCTAssertNil(LedgerDateFormat.localDateString(from: "", timeZone: shanghai))
        XCTAssertNil(LedgerDateFormat.localDateString(from: "not-a-date", timeZone: shanghai))

        let created = try categories.create(newCategoryDraft(name: "带创建日期测试"))
        XCTAssertNotNil(created.createdDateText(timeZone: shanghai))
        XCTAssertNotNil(created.createdDateTimeText(timeZone: shanghai))
    }

    func testFetchManageOverviewReturnsAccurateCounts() async throws {
        try DemoDataSeeder.seedIfEmpty(manager: manager)
        let analytics = AnalyticsRepository(manager: manager)
        let counts = try await analytics.fetchManageCountsAsync()
        XCTAssertEqual([counts.transactionCount, counts.categoryCount, counts.tagCount, counts.merchantCount], [28, 36, 6, 5])
        let snapshot = try await analytics.fetchManageOverviewAsync()
        XCTAssertEqual(snapshot.transactionCount, 28)
        XCTAssertEqual(snapshot.categoryCount, 36)
        XCTAssertEqual(snapshot.tagCount, 6)
        XCTAssertEqual(snapshot.merchantCount, 5)
        XCTAssertGreaterThan(snapshot.incomeMinor, 0)
        XCTAssertGreaterThan(snapshot.expenseMinor, 0)
    }
}

private extension SearchFilter {
    func withCategory(_ id: String) -> SearchFilter {
        var copy = self
        copy.categoryIds = [id]
        return copy
    }
}
