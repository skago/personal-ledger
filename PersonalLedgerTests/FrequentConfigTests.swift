import XCTest
import GRDB
@testable import PersonalLedger

final class FrequentConfigTests: XCTestCase {
    func testSmartWindowAndPins() async throws {
        let manager = try TestSupport.manager()
        let repo = CategoryRepository(manager: manager)
        let today = try XCTUnwrap(DateOnly(year: 2026, month: 12, day: 29))
        for (id, days) in [("metro", [-89, -2]), ("health", [-90, -91, -92]), ("fun", [-1]),
                           ("taxi", [-3]), ("daily", [1, 2, 3])] {
            for day in days {
                try TestSupport.addTransaction(manager: manager, date: today.adding(days: day).string, categoryId: "cat-expense-" + id)
            }
        }
        func ranked() async throws -> [String] {
            let snapshot = try await repo.fetchEntryReferencesAsync(asOf: today)
            return snapshot.favorites.filter { $0.type == .expense }.map(\.id)
        }
        let automatic = try await ranked()
        XCTAssertEqual(automatic, ["metro", "fun", "taxi", "health", "lunch"].map { "cat-expense-" + $0 })
        try repo.updatePins(type: .expense, ids: ["cat-expense-taxi"])
        let pinned = try await ranked()
        XCTAssertEqual(pinned, ["taxi", "metro", "fun", "health", "lunch"].map { "cat-expense-" + $0 })
        try repo.saveSelections([.expense: FavoriteSelection()])
        let reset = try await ranked()
        XCTAssertEqual(reset, automatic)
    }

    func testCalculatorEngineSupportsPrecedenceDecimalsAndInvalidExpressions() {
        XCTAssertEqual(CalculatorEngine.evaluate("12+5×2"), Decimal(22))
        XCTAssertEqual(CalculatorEngine.evaluate("10÷4"), Decimal(2.5))
        XCTAssertEqual(CalculatorEngine.evaluate("1+2×3−4÷2"), Decimal(5))
        XCTAssertEqual(CalculatorEngine.evaluate("35.50"), Decimal(string: "35.50")!)
        XCTAssertNil(CalculatorEngine.evaluate("10/0"))
        XCTAssertNil(CalculatorEngine.evaluate("5+"))
        XCTAssertNil(CalculatorEngine.evaluate("abc"))
        XCTAssertNil(CalculatorEngine.evaluate(""))
        XCTAssertEqual(CalculatorEngine.minorUnits(from: "0.1+0.2"), 30)
        XCTAssertEqual(CalculatorEngine.minorUnits(from: "35.5"), 3550)
        XCTAssertNil(CalculatorEngine.minorUnits(from: "0×5"))
        XCTAssertNil(CalculatorEngine.minorUnits(from: "10000000000+1"))
        XCTAssertEqual(CalculatorEngine.minorUnits(from: "10÷3"), 333)
    }

    func testFavoriteCategoriesAreIndependentPerTypeAndAllowExplicitEmpty() throws {
        let manager = try TestSupport.manager()
        let repository = CategoryRepository(manager: manager)

        let expense = try repository.fetchFavoriteCategories(type: .expense)
        let income = try repository.fetchFavoriteCategories(type: .income)
        XCTAssertEqual(expense.count, 5)
        XCTAssertEqual(income.count, 5)
        XCTAssertTrue(expense.allSatisfy { $0.type == .expense && !$0.isSystem })
        XCTAssertTrue(income.allSatisfy { $0.type == .income && !$0.isSystem })
        XCTAssertEqual(expense.first?.id, "cat-expense-lunch")
        XCTAssertEqual(income.first?.id, "cat-income-salary")
        XCTAssertEqual(try repository.fetchFavoriteCategories().count, 10)

        // Without customization, real usage determines each type's list.
        _ = try TestSupport.addTransaction(manager: manager, date: "2026-03-01", categoryId: "cat-expense-health")
        _ = try TestSupport.addTransaction(manager: manager, date: "2026-03-02", categoryId: "cat-expense-health")
        _ = try TestSupport.addTransaction(manager: manager, date: "2026-03-03", categoryId: "cat-expense-fun")
        let usageBased = try repository.fetchFavoriteCategories(type: .expense)
        XCTAssertEqual(usageBased.prefix(2).map(\.id), ["cat-expense-health", "cat-expense-fun"])
        XCTAssertEqual(usageBased.count, 5)

        try repository.replaceFavoriteCategories(type: .expense,
                                                  orderedIds: ["cat-expense-fun", "cat-expense-health"])
        XCTAssertEqual(try repository.fetchFavoriteCategories(type: .expense).map(\.id),
                       ["cat-expense-fun", "cat-expense-health"])
        XCTAssertEqual(try repository.fetchFavoriteCategories(type: .income).count, 5,
                       "Saving 支出 favorites must not change 收入")
        _ = try TestSupport.addTransaction(manager: manager, date: "2026-03-04", categoryId: "cat-expense-breakfast")
        XCTAssertEqual(try repository.fetchFavoriteCategories(type: .expense).map(\.id),
                       ["cat-expense-fun", "cat-expense-health"],
                       "Custom order must not be rewritten by later usage")

        // An explicit empty list is persisted and does not fall back to usage.
        try repository.replaceFavoriteCategories(type: .expense, orderedIds: [])
        XCTAssertEqual(try repository.fetchFavoriteCategories(type: .expense), [])
        XCTAssertEqual(try repository.fetchFavoriteCategories(type: .income).count, 5)
        try repository.replaceFavoriteCategories(type: .income,
                                                  orderedIds: ["cat-income-salary", "cat-income-bonus"])
        XCTAssertEqual(try repository.fetchFavoriteCategories(type: .income).map(\.id),
                       ["cat-income-salary", "cat-income-bonus"])

        XCTAssertThrowsError(try repository.replaceFavoriteCategories(type: .expense, orderedIds: [
            "cat-expense-fun", "cat-expense-health", "cat-expense-breakfast",
            "cat-expense-lunch", "cat-expense-dinner", "cat-expense-snack"
        ]))
        XCTAssertThrowsError(try repository.replaceFavoriteCategories(type: .expense, orderedIds: ["cat-expense-dining"]))
        XCTAssertThrowsError(try repository.replaceFavoriteCategories(type: .expense,
                                                                      orderedIds: [SeedData.systemExpenseCategoryId]))
        XCTAssertThrowsError(try repository.replaceFavoriteCategories(type: .expense,
                                                                      orderedIds: ["cat-expense-fun", "cat-expense-fun"]))
        XCTAssertThrowsError(try repository.replaceFavoriteCategories(type: .expense,
                                                                      orderedIds: ["cat-income-salary"]),
                             "A favorite must belong to the chosen type")
    }

    func testMerchantPresetsCRUDDuplicatesOrderingAndHistoryIndependence() throws {
        let manager = try TestSupport.manager()
        let repository = MerchantPresetRepository(manager: manager)
        let initial = try repository.fetchAll()
        XCTAssertEqual(initial.map(\.name), SeedData.defaultMerchants)

        let added = try repository.save(name: "咖啡店")
        XCTAssertEqual(try repository.fetchAll().last?.name, "咖啡店")
        XCTAssertThrowsError(try repository.save(name: "咖啡店"))
        XCTAssertThrowsError(try repository.save(name: "  咖啡店  "))
        XCTAssertThrowsError(try repository.save(name: "   "))

        let renamed = try repository.save(name: "咖啡", editing: added.id)
        XCTAssertEqual(renamed.name, "咖啡")
        let transaction = try TestSupport.addTransaction(
            manager: manager, date: "2026-03-01", categoryId: "cat-expense-snack", merchant: "咖啡店"
        )
        try repository.delete(id: added.id)
        XCTAssertEqual(try TransactionRepository(manager: manager).fetch(id: transaction.id)?.transaction.merchant, "咖啡店")
        XCTAssertFalse(try repository.fetchAll().contains { $0.id == added.id })

        let remaining = try repository.fetchAll()
        let reversed = Array(remaining.reversed()).map(\.id)
        try repository.reorder(orderedIds: reversed)
        XCTAssertEqual(try repository.fetchAll().map(\.id), reversed)
    }

    func testV1DatabaseUpgradeRestoresEmptyTemplatesAndAddsFrequentConfiguration() throws {
        let directory = try TestSupport.makeTemporaryDirectory(prefix: "PLUpgradeTests")
        let url = directory.appendingPathComponent("ledger.sqlite")
        let queue = try DatabaseQueue(path: url.path)
        try Migrations.migrator.migrate(queue, upTo: "v1_initial")
        try queue.write { db in
            try db.execute(sql: """
                INSERT INTO templates
                    (id, name, type, amount_minor, category_id, default_note, sort_order, is_active, created_at, updated_at)
                VALUES ('old-template', '旧模板', 'expense', 1000, NULL, NULL, 0, 1, '2026-01-01T00:00:00Z', '2026-01-01T00:00:00Z')
                """)
        }
        try queue.close()

        let manager = try DatabaseManager(url: url)
        let tables = try manager.read { db in
            try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type='table'")
        }
        XCTAssertTrue(tables.contains("templates"))
        XCTAssertTrue(tables.contains("template_tags"))
        XCTAssertEqual(try manager.read { db in try TemplateRecord.fetchCount(db) }, 0)
        XCTAssertTrue(tables.contains("favorite_categories"))
        XCTAssertTrue(tables.contains("merchant_presets"))
        XCTAssertEqual(try MerchantPresetRepository(manager: manager).fetchAll().map(\.name), SeedData.defaultMerchants)
        XCTAssertEqual(try CategoryRepository(manager: manager).fetchFavoriteCategories(type: .expense).count, 5)
        XCTAssertEqual(try CategoryRepository(manager: manager).fetchFavoriteCategories(type: .income).count, 5)
        let count = try manager.read { db in try LedgerTransaction.fetchCount(db) }
        XCTAssertEqual(count, 0)
    }

    func testV1BackupStillDecodesAndRestoresLegacyTemplate() throws {
        let directory = try TestSupport.makeTemporaryDirectory(prefix: "PLOldBackup")
        let manager = try DatabaseManager(url: directory.appendingPathComponent("ledger.sqlite"))
        _ = try TestSupport.addTransaction(manager: manager, amount: 1800, date: "2026-03-01",
                                           categoryId: "cat-expense-snack", note: "旧备份账单")
        _ = try manager.write { db in
            try db.execute(sql: """
                INSERT INTO favorite_categories (category_id, sort_order, created_at)
                VALUES ('cat-expense-snack', 0, '2026-01-01T00:00:00Z')
                """)
        }
        let data = try BackupService.encode(BackupService.makeBackup(manager: manager))
        guard var dictionary = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              var counts = dictionary["counts"] as? [String: Any] else {
            return XCTFail("Invalid backup JSON")
        }
        dictionary["schema_version"] = 1
        dictionary.removeValue(forKey: "favorite_categories")
        dictionary.removeValue(forKey: "merchant_presets")
        counts.removeValue(forKey: "favoriteCategories")
        counts.removeValue(forKey: "merchantPresets")
        counts["templates"] = 1
        dictionary["counts"] = counts
        dictionary["templates"] = [[
            "id": "legacy-template", "name": "旧模板", "type": "expense",
            "amount_minor": 1000, "category_id": NSNull(), "default_note": NSNull(),
            "sort_order": 0, "is_active": true,
            "created_at": "2026-01-01T00:00:00Z", "updated_at": "2026-01-01T00:00:00Z"
        ]]
        dictionary["template_tags"] = []
        let legacyData = try JSONSerialization.data(withJSONObject: dictionary)

        let decoded = try BackupService.validate(data: legacyData)
        XCTAssertEqual(decoded.schemaVersion, 1)
        XCTAssertNil(decoded.favoriteCategories)
        let result = try BackupService.restore(data: legacyData, manager: manager)
        XCTAssertTrue(result.summary.contains("1 笔账单"))
        XCTAssertEqual(try TransactionRepository(manager: manager).totalCount(), 1)
        XCTAssertEqual(try MerchantPresetRepository(manager: manager).fetchAll().count, 5)
        XCTAssertEqual(try TemplateRepository(manager: manager).fetchAll().map(\.template.name), ["旧模板"])
    }
}
