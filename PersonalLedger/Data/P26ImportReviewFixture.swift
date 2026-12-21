#if DEBUG
import Foundation

/// Deterministic only-in-DEBUG fixture for the duplicate per-row XCUITest.
/// It is installed only with the `-seedImportReview YES` launch argument and
/// never runs in production. The ledger is isolated under the UI-test sandbox.
enum P26ImportReviewFixture {
    static let conflictID = "fixture-conflict"
    static let certainID = "fixture-certain"
    static let sourceID = "fixture-shared"
    static var originalConflictNote: String { DemoDataLocale.current.note("原冲突保留") }

    static func install(manager: DatabaseManager) throws -> TabularFile {
        let language = DemoDataLocale.current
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
        let conflict = try save(amount: 3_000, date: DateOnly.today().string,
                                note: language.note("原冲突保留"))
        let certain = try save(amount: 1_000, date: "2026-01-05", note: "")
        let sourceAnchor = try save(amount: 2_500, date: "2025-12-01",
                                    note: language.note("来源锚点"))

        try manager.write { db in
            try db.execute(sql: "UPDATE transactions SET id = ? WHERE id = ?",
                           arguments: [conflictID, conflict.id])
            try db.execute(sql: "UPDATE transactions SET id = ? WHERE id = ?",
                           arguments: [certainID, certain.id])
            try db.execute(sql: "UPDATE transactions SET source_record_id = ? WHERE id = ?",
                           arguments: [sourceID, sourceAnchor.id])
        }

        let headers: [String]
        let typeLabel: String
        switch language {
        case .simplifiedChinese:
            headers = ["日期", "类型", "原始金额", "原始币种", "记录ID", "来源ID", "备注"]
            typeLabel = "支出"
        case .traditionalChinese:
            headers = ["日期", "類型", "原始金額", "原始幣種", "記錄ID", "來源ID", "備註"]
            typeLabel = "支出"
        case .english:
            headers = ["Date", "Type", "Amount", "Currency", "Record ID", "Source ID", "Note"]
            typeLabel = "Expense"
        }
        let rows: [[String]] = [
            ["2026-03-15", typeLabel, "77.77", "CNY", "", "", language.note("普通新增")],
            ["2026-02-01", typeLabel, "8.88", "CNY", "", sourceID, language.note("疑似默认保留")],
            ["2025-03-01", typeLabel, "500.00", "CNY", conflictID, "", language.note("冲突新增记录")],
            ["2026-01-05", typeLabel, "10.00", "CNY", certainID, "", ""],
            ["2026-02-02", typeLabel, "9.00", "CNY", "", sourceID, language.note("疑似2")],
            ["2026-02-03", typeLabel, "9.10", "CNY", "", sourceID, language.note("疑似3")],
            ["2026-02-04", typeLabel, "9.20", "CNY", "", sourceID, language.note("疑似4")],
            ["2026-02-05", typeLabel, "9.30", "CNY", "", sourceID, language.note("疑似5")],
            ["2026-02-06", typeLabel, "9.40", "CNY", "", sourceID, language.note("疑似6")],
            ["2026-02-07", typeLabel, "9.50", "CNY", "", sourceID, language.note("疑似7")],
            ["2026-03-20", typeLabel, "66.66", "CNY", "", "", language.note("第二条普通新增")]
        ]
        return try TabularFile.make(fileName: "p26-duplicate-review.csv",
                                    format: .csv, rawRows: [headers] + rows)
    }
}
#endif
