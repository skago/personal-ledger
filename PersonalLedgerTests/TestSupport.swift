import XCTest
@testable import PersonalLedger

enum TestSupport {
    static func manager() throws -> DatabaseManager {
        try DatabaseManager(inMemory: true)
    }

    static func draft(
        type: TransactionType = .expense,
        amount: Int64 = 1000,
        date: String = "2026-03-01",
        categoryId: String = "cat-expense-breakfast",
        tags: Set<String> = [],
        merchant: String = "",
        note: String = ""
    ) -> TransactionDraft {
        TransactionDraft(
            type: type, amountMinor: amount, transactionDate: date,
            categoryId: categoryId, tagIds: tags, merchant: merchant, note: note
        )
    }

    @discardableResult
    static func addTransaction(
        manager: DatabaseManager,
        type: TransactionType = .expense,
        amount: Int64 = 1000,
        date: String = "2026-03-01",
        categoryId: String = "cat-expense-breakfast",
        tags: Set<String> = [],
        merchant: String = "",
        note: String = ""
    ) throws -> LedgerTransaction {
        let repository = TransactionRepository(manager: manager)
        return try repository.save(draft: draft(
            type: type, amount: amount, date: date, categoryId: categoryId,
            tags: tags, merchant: merchant, note: note
        ))
    }

    static func makeTemporaryDirectory(prefix: String = "PLTests") throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
