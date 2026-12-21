import XCTest
@testable import PersonalLedger

/// P4.1.2-C data refresher coverage: edits that happen through the shared
/// detail / edit flow must be visible to the next report and related-bills read.
final class P412ReviewDataChangeTests: XCTestCase {
    private let anchor = DateOnly(string: "2026-11-15")!
    private let previousAnchor = DateOnly(string: "2026-10-15")!
    private let asOf = DateOnly(string: "2026-12-21")!

    private func seededManager() throws -> DatabaseManager {
        let manager = try DatabaseManager(inMemory: true)
        try FinancialReviewUISeed.seed(scenario: "standard", manager: manager)
        return manager
    }

    func testMovingBillToAnotherMonthUpdatesBothReportsAndRelatedBills() throws {
        let manager = try seededManager()
        let repository = FinancialReviewRepository(manager: manager)
        let before = try repository.report(anchor: anchor, asOf: asOf)
        let beforePrevious = try repository.report(anchor: previousAnchor, asOf: asOf)
        let shopping = try XCTUnwrap(before.categories.first { $0.id == "cat-expense-shopping" })
        let page = try repository.relatedBills(shopping.currentBillsQuery, limit: 50, offset: 0)
        XCTAssertEqual(page.totalCount, 13)
        let item = try XCTUnwrap(page.items.first)
        let moved = item.transaction
        let amount = moved.amountMinor

        var draft = TransactionDraft(transaction: moved, tagIds: [])
        draft.transactionDate = "2026-10-15"
        try TransactionRepository(manager: manager).save(draft: draft, editing: moved.id)

        let after = try repository.report(anchor: anchor, asOf: asOf)
        let afterPrevious = try repository.report(anchor: previousAnchor, asOf: asOf)
        XCTAssertEqual(after.totals.expenseMinor, before.totals.expenseMinor - amount)
        XCTAssertEqual(after.totals.expenseCount, before.totals.expenseCount - 1)
        XCTAssertEqual(afterPrevious.totals.expenseMinor, beforePrevious.totals.expenseMinor + amount)
        XCTAssertEqual(afterPrevious.totals.expenseCount, beforePrevious.totals.expenseCount + 1)

        // The report's old query object (still period-bound) must no longer
        // return the moved bill, and its total must match the refreshed report.
        let refreshed = try XCTUnwrap(after.categories.first { $0.id == "cat-expense-shopping" })
        let updatedPage = try repository.relatedBills(shopping.currentBillsQuery, limit: 50, offset: 0)
        XCTAssertEqual(updatedPage.totalCount, 12)
        XCTAssertEqual(updatedPage.totalCount, refreshed.currentCount)
        XCTAssertEqual(updatedPage.totalExpenseMinor, refreshed.currentAmountMinor)
        XCTAssertFalse(updatedPage.items.contains { $0.transaction.id == moved.id })
    }

    func testCategoryTypeAndAmountEditsRecomputeReportAndStreakState() throws {
        let manager = try seededManager()
        let repository = FinancialReviewRepository(manager: manager)
        let transactions = TransactionRepository(manager: manager)
        let before = try repository.report(anchor: anchor, asOf: asOf)
        let beforeShopping = try XCTUnwrap(before.categories.first { $0.id == "cat-expense-shopping" })
        let shoppingPage = try repository.relatedBills(beforeShopping.currentBillsQuery,
                                                       limit: 50, offset: 0)
        let shoppingItem = try XCTUnwrap(shoppingPage.items.first)

        // Change category (same type and amount): totals stay, the two roots move.
        var categoryDraft = TransactionDraft(transaction: shoppingItem.transaction, tagIds: [])
        categoryDraft.categoryId = "cat-expense-lunch"
        try transactions.save(draft: categoryDraft, editing: shoppingItem.transaction.id)
        let afterCategory = try repository.report(anchor: anchor, asOf: asOf)
        XCTAssertEqual(afterCategory.totals.expenseMinor, before.totals.expenseMinor)
        XCTAssertEqual(afterCategory.totals.expenseCount, before.totals.expenseCount)
        XCTAssertEqual(afterCategory.categories.first { $0.id == "cat-expense-shopping" }?.currentCount,
                       beforeShopping.currentCount - 1)
        XCTAssertEqual(afterCategory.categories.first { $0.id == "cat-expense-dining" }?.currentCount,
                       (before.categories.first { $0.id == "cat-expense-dining" }?.currentCount ?? 0) + 1)

        // Change direction: the same bill moves from expense into income.
        var typeDraft = TransactionDraft(transaction: shoppingItem.transaction, tagIds: [])
        typeDraft.type = .income
        typeDraft.categoryId = "cat-income-salary"
        try transactions.save(draft: typeDraft, editing: shoppingItem.transaction.id)
        let afterType = try repository.report(anchor: anchor, asOf: asOf)
        XCTAssertEqual(afterType.totals.expenseMinor,
                       before.totals.expenseMinor - shoppingItem.transaction.amountMinor)
        XCTAssertEqual(afterType.totals.expenseCount, before.totals.expenseCount - 1)
        XCTAssertEqual(afterType.totals.incomeMinor,
                       before.totals.incomeMinor + shoppingItem.transaction.amountMinor)
        XCTAssertEqual(afterType.totals.incomeCount, before.totals.incomeCount + 1)
        XCTAssertTrue(afterType.categories.first { $0.id == "cat-expense-shopping" }?.currentBillsQuery
            .searchFilter.type == .expense)

        // Break the transportation streak by raising one September transport bill.
        let beforeStreak = try XCTUnwrap(before.streakInsight.analysisValue)
        let september = try XCTUnwrap(beforeStreak.months.first { $0.month == DateOnly(string: "2026-09-01") })
        let septemberPage = try repository.relatedBills(september.billsQuery, limit: 50, offset: 0)
        let septemberBill = try XCTUnwrap(septemberPage.items.first)
        var streakDraft = TransactionDraft(transaction: septemberBill.transaction, tagIds: [])
        streakDraft.amountMinor = 100_000
        try transactions.save(draft: streakDraft, editing: septemberBill.transaction.id)
        let afterStreak = try repository.report(anchor: anchor, asOf: asOf)
        XCTAssertNotEqual(afterStreak.streakInsight, before.streakInsight,
                          "four strict decreases must no longer be reported after a non-monotonic edit")
        if case .analysis(let analysis) = afterStreak.streakInsight {
            XCTAssertNotEqual(analysis.category.id, "cat-expense-transport")
        }
    }

    func testDeletingEveryBillInACategoryLeavesNoStaleRelatedRows() throws {
        let manager = try seededManager()
        let repository = FinancialReviewRepository(manager: manager)
        let transactions = TransactionRepository(manager: manager)
        let before = try repository.report(anchor: anchor, asOf: asOf)
        let shopping = try XCTUnwrap(before.categories.first { $0.id == "cat-expense-shopping" })
        let oldQuery = shopping.currentBillsQuery
        let page = try repository.relatedBills(oldQuery, limit: 50, offset: 0)
        XCTAssertEqual(page.totalCount, 13)
        for item in page.items {
            try transactions.delete(id: item.transaction.id)
        }

        let after = try repository.report(anchor: anchor, asOf: asOf)
        XCTAssertEqual(after.totals.expenseCount, before.totals.expenseCount - 13)
        let afterShopping = try XCTUnwrap(after.categories.first { $0.id == "cat-expense-shopping" })
        XCTAssertEqual(afterShopping.currentCount, 0)
        XCTAssertEqual(afterShopping.currentAmountMinor, 0)
        let empty = try repository.relatedBills(oldQuery, limit: 50, offset: 0)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.totalExpenseMinor, 0)
        XCTAssertTrue(empty.items.isEmpty)
        XCTAssertFalse(empty.hasMore)
    }
}

private extension FinancialReviewStreakOutcome {
    var analysisValue: FinancialReviewStreakAnalysis? {
        if case .analysis(let value) = self { return value }
        return nil
    }
}
