import Foundation

enum CSVExportService {
    static let headers = ["日期", "类型", "金额", "一级分类", "二级分类", "标签", "商户", "备注"]

    static func makeCSV(details: [TransactionDetails]) -> Data {
        var lines = [headers.map(CSVCodec.escape).joined(separator: ",")]
        for detail in details {
            let transaction = detail.transaction
            let isChild = detail.category.parentId != nil
            let firstCategory = isChild ? (detail.parentCategoryName ?? "") : detail.category.name
            let secondCategory = isChild ? detail.category.name : ""
            let fields = [
                transaction.transactionDate,
                transaction.type.title,
                Money.decimalString(transaction.amountMinor),
                firstCategory,
                secondCategory,
                detail.tags.map(\.name).joined(separator: "、"),
                transaction.merchant ?? "",
                transaction.note ?? ""
            ]
            lines.append(fields.map(CSVCodec.escape).joined(separator: ","))
        }
        var data = Data([0xEF, 0xBB, 0xBF])
        data.append(lines.joined(separator: "\r\n").data(using: .utf8) ?? Data())
        data.append("\r\n".data(using: .utf8) ?? Data())
        return data
    }

    static func fileName(prefix: String = "PersonalLedger", date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return "\(prefix)_\(formatter.string(from: date)).csv"
    }

    static func backupFileName(date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd"
        return "PersonalLedger_Backup_\(formatter.string(from: date)).json"
    }

    static func customBackupFileName(date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return "PersonalLedger_Custom_\(formatter.string(from: date)).json"
    }
}
