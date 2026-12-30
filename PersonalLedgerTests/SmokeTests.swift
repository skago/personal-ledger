import XCTest
@testable import PersonalLedger

final class SmokeTests: XCTestCase {
    func testMoneyParsing() {
        XCTAssertEqual(Money.parse("35.56"), 3556)
    }
}

final class UncategorizedFallbackTests: XCTestCase {
    private func draft(type: TransactionType, categoryId: String?) -> TransactionDraft {
        TransactionDraft(type: type, amountMinor: 1234, transactionDate: "2026-03-01",
                         categoryId: categoryId, tagIds: [], merchant: "", note: "")
    }

    func testMissingCategoryUsesMatchingSystemUncategorizedForNewExpenseAndIncome() throws {
        let manager = try TestSupport.manager()
        let repository = TransactionRepository(manager: manager)

        let expense = try repository.save(draft: draft(type: .expense, categoryId: nil))
        XCTAssertEqual(expense.categoryId, SeedData.systemExpenseCategoryId)
        let expenseDetail = try XCTUnwrap(repository.fetch(id: expense.id))
        XCTAssertTrue(expenseDetail.category.isSystem)
        XCTAssertEqual(expenseDetail.category.type, .expense)
        XCTAssertEqual(expenseDetail.category.displayName, "待分类")

        let income = try repository.save(draft: draft(type: .income, categoryId: nil))
        XCTAssertEqual(income.categoryId, SeedData.systemIncomeCategoryId)
        let incomeDetail = try XCTUnwrap(repository.fetch(id: income.id))
        XCTAssertTrue(incomeDetail.category.isSystem)
        XCTAssertEqual(incomeDetail.category.type, .income)
        XCTAssertEqual(incomeDetail.category.displayName, "待分类")
    }

    func testExplicitCategoryIsPreservedAndUnknownCategoryIsStillRejected() throws {
        let manager = try TestSupport.manager()
        let repository = TransactionRepository(manager: manager)

        let explicit = try repository.save(
            draft: draft(type: .expense, categoryId: "cat-expense-breakfast")
        )
        XCTAssertEqual(explicit.categoryId, "cat-expense-breakfast")

        XCTAssertThrowsError(
            try repository.save(draft: draft(type: .expense, categoryId: "missing-category"))
        ) { error in
            XCTAssertEqual(error.localizedDescription, "选择的分类已不存在，请重新选择。")
        }
    }

    func testUncategorizedBillCanStillBeReclassified() throws {
        let manager = try TestSupport.manager()
        let repository = TransactionRepository(manager: manager)
        let saved = try repository.save(draft: draft(type: .expense, categoryId: nil))

        var updated = TransactionDraft(
            type: .expense, amountMinor: saved.amountMinor,
            transactionDate: saved.transactionDate,
            categoryId: "cat-expense-breakfast", tagIds: [], merchant: "", note: ""
        )
        updated.originalCurrency = saved.effectiveOriginalCurrency
        let reclassified = try repository.save(draft: updated, editing: saved.id)
        XCTAssertEqual(reclassified.categoryId, "cat-expense-breakfast")
    }
}

@MainActor
final class ToastOnceTests: XCTestCase {
    private func makeModel(defaults: UserDefaults) throws -> AppModel {
        AppModel(manager: try TestSupport.manager(), preferencesDefaults: defaults)
    }

    func testSuccessToastShowsOncePerActionTypeAndPersistsAcrossModels() throws {
        let suite = "ToastOnceTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let model = try makeModel(defaults: defaults)
        let deleted = L10n.localized("已删除账单")
        model.showSuccessToast("已删除账单", once: .deletedTransaction)
        XCTAssertEqual(model.toastMessage, deleted)
        XCTAssertEqual(model.toastStyle, .success)

        model.toastMessage = nil
        model.showSuccessToast("已删除账单", once: .deletedTransaction)
        XCTAssertNil(model.toastMessage, "the same completed action is silent after its first toast")

        // A different action has its own first-time confirmation.
        model.showSuccessToast("已保存账单", once: .savedTransaction)
        XCTAssertNotNil(model.toastMessage)

        // The marker survives an app relaunch (a fresh AppModel on the same preferences).
        let relaunched = try makeModel(defaults: defaults)
        relaunched.showSuccessToast("已删除账单", once: .deletedTransaction)
        XCTAssertNil(relaunched.toastMessage)
        relaunched.showSuccessToast("已更新账单", once: .updatedTransaction)
        XCTAssertNotNil(relaunched.toastMessage)
    }

    func testOppositeOperationsHaveIndependentFirstTimeToasts() throws {
        let suite = "ToastOnceTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let model = try makeModel(defaults: defaults)
        // Enabling App Lock must not consume the first-time toast for
        // disabling it (and vice versa).
        model.showSuccessToast("已启用应用锁", once: .enabledAppLock)
        XCTAssertNotNil(model.toastMessage)
        model.toastMessage = nil
        model.showSuccessToast("已关闭应用锁", once: .disabledAppLock)
        XCTAssertNotNil(model.toastMessage,
                        "the first disable must not be swallowed after the first enable")
        model.toastMessage = nil
        model.showSuccessToast("已启用应用锁", once: .enabledAppLock)
        XCTAssertNil(model.toastMessage)
        model.showSuccessToast("已关闭应用锁", once: .disabledAppLock)
        XCTAssertNil(model.toastMessage)

        // Category activation/deactivation are a separate opposite pair and
        // must not share a once marker either.
        model.showSuccessToast("已启用分类", once: .enabledCategory)
        XCTAssertNotNil(model.toastMessage)
        model.toastMessage = nil
        model.showSuccessToast("已停用分类", once: .disabledCategory)
        XCTAssertNotNil(model.toastMessage,
                        "the first deactivate must not be swallowed after the first activate")
        model.toastMessage = nil
        model.showSuccessToast("已启用分类", once: .enabledCategory)
        XCTAssertNil(model.toastMessage)
        model.showSuccessToast("已停用分类", once: .disabledCategory)
        XCTAssertNil(model.toastMessage)
    }

    func testWarningsErrorsAndInformationalToastsRemainRepeatable() throws {
        let suite = "ToastOnceTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let model = try makeModel(defaults: defaults)
        for style in [ToastStyle.info, .warning, .failure] {
            model.toastMessage = nil
            let message = L10n.localized("删除失败：测试")
            model.showToast("删除失败：测试", style: style)
            XCTAssertEqual(model.toastMessage, message)
            XCTAssertEqual(model.toastStyle, style)
            model.toastMessage = nil
            model.showToast("删除失败：测试", style: style)
            XCTAssertEqual(model.toastMessage, message, "errors and warnings always stay visible")
        }
    }
}

final class TransferFeedbackTests: XCTestCase {
    func testRepeatedExportsRestartTheConfirmation() throws {
        var feedback = TransferFeedback()
        for message in ["完整备份已导出", "CSV 已导出", "自定义备份已导出", "安全副本已导出", "自动备份已完成"] {
            feedback.show(message)
            let first = try XCTUnwrap(feedback.notice)
            feedback.show(message)
            let second = try XCTUnwrap(feedback.notice)
            XCTAssertNotEqual(first.id, second.id)
            feedback.clear(first.id)
            XCTAssertEqual(feedback.notice?.message, message)
            feedback.clear(second.id)
            XCTAssertNil(feedback.notice)
        }
    }

    func testDismissalRequiresCommittedResultAndConsumesItOnce() throws {
        var feedback = TransferFeedback()
        for message in ["导入 8 笔", "恢复完成", "合并恢复完成"] {
            feedback.presentPending()
            XCTAssertNil(feedback.notice)
            feedback.pending = message
            XCTAssertNil(feedback.notice)
            feedback.presentPending()
            let notice = try XCTUnwrap(feedback.notice)
            XCTAssertEqual(notice.message, message)
            XCTAssertNil(feedback.pending)
            feedback.clear(notice.id)
            feedback.presentPending()
            XCTAssertNil(feedback.notice)
        }
    }
}

@MainActor
final class EntryCacheTests: XCTestCase {
    func testEntryWarmupAndInvalidationAfterSave() async throws {
        let manager = try TestSupport.manager()
        let model = AppModel(manager: manager)
        let start = ContinuousClock.now
        let first = try await model.entryReferences()
        let fetched = ContinuousClock.now
        for _ in 0..<30 {
            let cached = try await model.entryReferences()
            XCTAssertEqual(cached.categories.count, first.categories.count)
        }
        let end = ContinuousClock.now
        print("ENTRY_REFERENCE_TIMING initial=\(start.duration(to: fetched)) warm30=\(fetched.duration(to: end))")
        XCTAssertTrue(first.usageStats.isEmpty)
        let row = try TestSupport.addTransaction(manager: manager)
        model.dataDidChange()
        let updated = try await model.entryReferences()
        XCTAssertEqual(updated.favorites.first(where: { $0.type == .expense })?.id, row.categoryId)
        try model.transactions.delete(id: row.id)
        model.dataDidChange()
        let afterDelete = try await model.entryReferences()
        XCTAssertEqual(afterDelete.favorites, first.favorites)
    }
}
