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
}

private extension SearchFilter {
    func withCategory(_ id: String) -> SearchFilter {
        var copy = self
        copy.categoryIds = [id]
        return copy
    }
}
