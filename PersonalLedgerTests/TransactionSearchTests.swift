import GRDB
import XCTest
@testable import PersonalLedger

final class TransactionSearchTests: XCTestCase {
    private var manager: DatabaseManager!
    private var repository: TransactionRepository!
    private var tx1: LedgerTransaction!
    private var tx2: LedgerTransaction!
    private var tx3: LedgerTransaction!
    private var tx4: LedgerTransaction!
    private var tx5: LedgerTransaction!
    private var tx6: LedgerTransaction!

    override func setUpWithError() throws {
        manager = try TestSupport.manager()
        repository = TransactionRepository(manager: manager)
        tx1 = try TestSupport.addTransaction(
            manager: manager, amount: 3550, date: "2026-03-02",
            categoryId: "cat-expense-breakfast", tags: ["tag-family"],
            merchant: "早餐店", note: "豆浆和包子"
        )
        tx2 = try TestSupport.addTransaction(
            manager: manager, type: .income, amount: 850000, date: "2026-03-05",
            categoryId: "cat-income-salary", note: "三月工资"
        )
        tx3 = try TestSupport.addTransaction(
            manager: manager, amount: 5000, date: "2026-03-10",
            categoryId: "cat-expense-taxi", tags: ["tag-work"], note: "打车回家"
        )
        tx4 = try TestSupport.addTransaction(
            manager: manager, amount: 3000, date: "2026-03-11",
            categoryId: "cat-expense-lunch", tags: ["tag-family", "tag-work"],
            merchant: "食堂"
        )
        tx5 = try TestSupport.addTransaction(
            manager: manager, amount: 1000, date: "2026-04-01",
            categoryId: "cat-expense-breakfast", note: "四月早餐"
        )
        tx6 = try TestSupport.addTransaction(
            manager: manager, amount: 1800, date: "2026-03-20",
            categoryId: "cat-expense-snack", merchant: "Starbucks", note: "COFFEE"
        )
    }

    func testHomeMonthFetchAndTotals() throws {
        let details = try repository.fetchAll(inMonthOf: DateOnly(string: "2026-03-15")!)
        XCTAssertEqual(details.count, 5)
        let income = details.filter { $0.transaction.type == .income }
            .reduce(Int64(0)) { $0 + $1.transaction.amountMinor }
        let expense = details.filter { $0.transaction.type == .expense }
            .reduce(Int64(0)) { $0 + $1.transaction.amountMinor }
        XCTAssertEqual(income, 850000)
        XCTAssertEqual(expense, 13350)
        XCTAssertEqual(income - expense, 836650)
        let dates = details.map(\.transaction.transactionDate)
        XCTAssertEqual(dates, dates.sorted(by: >), "Home list must be date descending")
        XCTAssertEqual(Set(details.map(\.id)).count, 5)
    }

    func testKeywordSearchesAllSupportedFieldsCaseInsensitively() throws {
        func count(_ keyword: String) throws -> Int {
            try repository.search(filter: SearchFilter(keyword: keyword)).totalCount
        }
        XCTAssertEqual(try count("豆浆"), 1)
        XCTAssertEqual(try count("早餐店"), 1)
        XCTAssertEqual(try count("早餐"), 2)
        XCTAssertEqual(try count("家庭"), 2)
        XCTAssertEqual(try count("食堂"), 1)
        XCTAssertEqual(try count("starbucks"), 1)
        XCTAssertEqual(try count("coffee"), 1)
        XCTAssertEqual(try count("不存在的关键词"), 0)
        var march = SearchFilter.month(DateOnly(string: "2026-03-01")!)
        march.keyword = "餐饮"
        XCTAssertEqual(try repository.search(filter: march).totalCount, 3)
    }

    func testDistinctDimensionsAreANDedAndCategoryAndTagSelectionsAreORed() throws {
        var filter = SearchFilter.month(DateOnly(string: "2026-03-01")!)
        filter.type = .expense
        filter.categoryIds = ["cat-expense-dining"]
        XCTAssertEqual(try repository.search(filter: filter).totalCount, 3)

        filter.categoryIds = ["cat-expense-dining", "cat-expense-transport"]
        XCTAssertEqual(try repository.search(filter: filter).totalCount, 4)

        var tags = SearchFilter.month(DateOnly(string: "2026-03-01")!)
        tags.type = .expense
        tags.tagIds = ["tag-family", "tag-work"]
        XCTAssertEqual(try repository.search(filter: tags).totalCount, 3)
    }

    func testAmountAndDateBoundsAreInclusive() throws {
        var filter = SearchFilter.month(DateOnly(string: "2026-03-01")!)
        filter.type = .expense
        filter.minAmountMinor = 3000
        filter.maxAmountMinor = 5000
        XCTAssertEqual(try repository.search(filter: filter).totalCount, 3)

        filter = SearchFilter(startDate: DateOnly(string: "2026-03-10"),
                             endDate: DateOnly(string: "2026-03-11"))
        XCTAssertEqual(try repository.search(filter: filter).totalCount, 2)
    }

    func testSearchSummaryMatchesFilteredRows() throws {
        var filter = SearchFilter.month(DateOnly(string: "2026-03-01")!)
        filter.type = .expense
        let page = try repository.search(filter: filter)
        XCTAssertEqual(page.totalCount, 4)
        XCTAssertEqual(page.incomeMinor, 0)
        XCTAssertEqual(page.expenseMinor, 13350)
        XCTAssertEqual(page.netMinor, -13350)
        XCTAssertEqual(page.items.reduce(Int64(0)) { $0 + $1.transaction.amountMinor },
                       page.expenseMinor)
    }

    func testSortOrdersAndPaging() throws {
        let descending = try repository.search(filter: SearchFilter(sort: .amountDesc), limit: 2)
        XCTAssertEqual(descending.totalCount, 6)
        XCTAssertEqual(descending.items.count, 2)
        XCTAssertTrue(descending.hasMore)
        XCTAssertEqual(descending.items.first?.transaction.id, tx2.id)
        XCTAssertEqual(descending.items.last?.transaction.id, tx3.id)

        let ascending = try repository.search(filter: SearchFilter(sort: .amountAsc), limit: 1)
        XCTAssertEqual(ascending.items.first?.transaction.id, tx5.id)

        let oldest = try repository.search(filter: SearchFilter(sort: .dateAsc), limit: 1)
        XCTAssertEqual(oldest.items.first?.transaction.id, tx1.id)
        let newest = try repository.search(filter: SearchFilter(sort: .dateDesc), limit: 1)
        XCTAssertEqual(newest.items.first?.transaction.id, tx5.id)

        let secondPage = try repository.search(filter: SearchFilter(sort: .dateDesc), limit: 2, offset: 4)
        XCTAssertEqual(secondPage.items.count, 2)
        XCTAssertFalse(secondPage.hasMore)
        XCTAssertEqual(Set(secondPage.items.map(\.id)).count, 2)
    }

    func testEditUpdatesOriginalRowAndSearchImmediately() throws {
        Thread.sleep(forTimeInterval: 0.01)
        var before = try repository.fetch(id: tx1.id)!
        let originalCreatedAt = before.transaction.createdAt
        let draft = TestSupport.draft(
            amount: 4000, date: "2026-03-03", categoryId: "cat-expense-taxi",
            tags: ["tag-work"], merchant: "新商户", note: "改过的备注"
        )
        let updated = try repository.save(draft: draft, editing: tx1.id)
        XCTAssertEqual(updated.id, tx1.id)
        XCTAssertEqual(updated.amountMinor, 4000)
        XCTAssertEqual(updated.createdAt, originalCreatedAt)
        XCTAssertNotEqual(updated.updatedAt, before.transaction.updatedAt)
        XCTAssertEqual(try repository.search(filter: SearchFilter(keyword: "豆浆")).totalCount, 0)
        XCTAssertEqual(try repository.search(filter: SearchFilter(keyword: "新商户")).totalCount, 1)
        before = try repository.fetch(id: tx1.id)!
        XCTAssertEqual(before.category.id, "cat-expense-taxi")
        XCTAssertEqual(Set(before.tags.map(\.id)), ["tag-work"])
        XCTAssertEqual(try repository.totalCount(), 6)
    }

    func testDeleteRemovesTransactionAndItsTagLinks() throws {
        try repository.delete(id: tx4.id)
        XCTAssertNil(try repository.fetch(id: tx4.id))
        XCTAssertEqual(try repository.totalCount(), 5)
        XCTAssertEqual(try repository.search(filter: SearchFilter(tagIds: ["tag-family"])).totalCount, 1)
        XCTAssertThrowsError(try repository.delete(id: tx4.id))
    }

    func testDraftValidationRejectsParentZeroAndInactiveCategories() throws {
        XCTAssertThrowsError(try repository.save(draft: TestSupport.draft(
            amount: 0, categoryId: "cat-expense-fun"
        )))
        XCTAssertThrowsError(try repository.save(draft: TestSupport.draft(
            categoryId: "cat-expense-dining"
        )))
        XCTAssertThrowsError(try repository.save(draft: TestSupport.draft(
            type: .income, categoryId: "cat-expense-breakfast"
        )))
        let categoryRepository = CategoryRepository(manager: manager)
        try categoryRepository.setActive(id: "cat-expense-fun", isActive: false)
        XCTAssertThrowsError(try repository.save(draft: TestSupport.draft(
            categoryId: "cat-expense-fun"
        )))
    }

    func testUnchangedInactiveHistoricalCategoryCanStillBeEdited() throws {
        let funTransaction = try TestSupport.addTransaction(
            manager: manager, amount: 6600, date: "2026-03-22", categoryId: "cat-expense-fun"
        )
        try CategoryRepository(manager: manager).setActive(id: "cat-expense-fun", isActive: false)
        var draft = TransactionDraft(transaction: funTransaction, tagIds: [])
        draft.note = "仍可修改备注"
        XCTAssertNoThrow(try repository.save(draft: draft, editing: funTransaction.id))
        XCTAssertEqual(try repository.fetch(id: funTransaction.id)?.category.name, "娱乐")
    }

    func testRecentCategoriesAreLimitedAndMostRecentFirst() throws {
        _ = try TestSupport.addTransaction(
            manager: manager, amount: 500, date: "2026-05-01", categoryId: "cat-expense-metro"
        )
        _ = try TestSupport.addTransaction(
            manager: manager, amount: 650, date: "2026-05-02", categoryId: "cat-expense-health"
        )
        let recent = try repository.recentCategories(type: .expense, limit: 8)
        XCTAssertEqual(recent.first?.id, "cat-expense-health")
        XCTAssertTrue(recent.contains { $0.id == "cat-expense-metro" })
        XCTAssertFalse(recent.contains { $0.id == "cat-expense-dining" })
        XCTAssertTrue(recent.allSatisfy { $0.isActive })
        XCTAssertLessThanOrEqual(recent.count, 8)
    }
}
