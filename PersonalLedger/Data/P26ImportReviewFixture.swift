#if DEBUG
import Foundation

/// Deterministic only-in-DEBUG fixture for the duplicate per-row XCUITest.
/// It is installed only with the `-seedImportReview YES` launch argument and
/// never runs in production. The ledger is isolated under the UI-test sandbox.
enum P26ImportReviewFixture {
    static let conflictID = "fixture-conflict"
    static let certainID = "fixture-certain"
    static let sourceID = "fixture-shared"
    static let originalConflictNote = "原冲突保留"

    static func install(manager: DatabaseManager) throws -> TabularFile {
        let repository = TransactionRepository(manager: manager)
        guard try repository.totalCount() == 0 else {
            throw LedgerError.validation("P26 UI fixture requires an empty ledger.")
        }
        let category = SeedData.systemExpenseCategoryId
        func save(amount: Int64, date: String, note: String) throws -> LedgerTransaction {
            try repository.save(draft: TransactionDraft(
                type: .expense, amountMinor: amount, transactionDate: date,
                categoryId: category, tagIds: [], merchant: "", note: note,
                originalCurrency: "CNY", exchangeRate: nil
            ))
        }
        let conflict = try save(amount: 3_000, date: DateOnly.today().string, note: originalConflictNote)
        let certain = try save(amount: 1_000, date: "2026-01-05", note: "")
        let sourceAnchor = try save(amount: 2_500, date: "2025-12-01", note: "来源锚点")

        try manager.write { db in
            try db.execute(sql: "UPDATE transactions SET id = ? WHERE id = ?",
                           arguments: [conflictID, conflict.id])
            try db.execute(sql: "UPDATE transactions SET id = ? WHERE id = ?",
                           arguments: [certainID, certain.id])
            try db.execute(sql: "UPDATE transactions SET source_record_id = ? WHERE id = ?",
                           arguments: [sourceID, sourceAnchor.id])
        }

        let headers = ["日期", "类型", "原始金额", "原始币种", "记录ID", "来源ID", "备注"]
        let rows: [[String]] = [
            ["2026-03-15", "支出", "77.77", "CNY", "", "", "普通新增"],
            ["2026-02-01", "支出", "8.88", "CNY", "", sourceID, "疑似默认保留"],
            ["2025-03-01", "支出", "500.00", "CNY", conflictID, "", "冲突新增记录"],
            ["2026-01-05", "支出", "10.00", "CNY", certainID, "", ""],
            ["2026-02-02", "支出", "9.00", "CNY", "", sourceID, "疑似2"],
            ["2026-02-03", "支出", "9.10", "CNY", "", sourceID, "疑似3"],
            ["2026-02-04", "支出", "9.20", "CNY", "", sourceID, "疑似4"],
            ["2026-02-05", "支出", "9.30", "CNY", "", sourceID, "疑似5"],
            ["2026-02-06", "支出", "9.40", "CNY", "", sourceID, "疑似6"],
            ["2026-02-07", "支出", "9.50", "CNY", "", sourceID, "疑似7"],
            ["2026-03-20", "支出", "66.66", "CNY", "", "", "第二条普通新增"]
        ]
        return try TabularFile.make(fileName: "p26-duplicate-review.csv",
                                    format: .csv, rawRows: [headers] + rows)
    }
}
#endif
