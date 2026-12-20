import Foundation

/// Human-readable CSV for reading, editing and migrating transactions.
/// This is deliberately NOT a complete application backup: it does not carry
/// settings, favourites, custom icons or every internal metadata field.
enum CSVExportService {
    /// Stable Chinese headers. ImportColumnMapping accepts these names plus
    /// common Chinese / English equivalents. Dates are YYYY-MM-DD; decimals use
    /// a dot and the currency's actual minor-unit precision (never a locale
    /// decimal comma). Currency codes are ISO 4217 uppercase.
    static let headers = [
        "记录ID", "日期", "收支类型", "原始金额", "原始币种", "基准币种",
        "基准金额", "汇率", "换算状态", "一级分类", "二级分类", "标签",
        "商户", "备注", "来源记录ID"
    ]

    static func makeCSV(details: [TransactionDetails]) -> Data {
        var lines = [headers.map(CSVCodec.escape).joined(separator: ",")]
        for detail in details {
            lines.append(row(for: detail).map { CSVCodec.escape(CSVCodec.escapeSpreadsheetText($0)) }
                .joined(separator: ","))
        }
        var data = Data([0xEF, 0xBB, 0xBF])
        data.append(lines.joined(separator: "\r\n").data(using: .utf8) ?? Data())
        data.append("\r\n".data(using: .utf8) ?? Data())
        return data
    }

    /// Logical cell values in the exact order of `headers` (without CSV quoting
    /// or spreadsheet-protection prefixes). Tests use this to assert precision.
    static func row(for detail: TransactionDetails) -> [String] {
        let transaction = detail.transaction
        let originalCurrency = transaction.effectiveOriginalCurrency
        let baseCurrency = transaction.effectiveBaseCurrency
        let isChild = detail.category.parentId != nil
        let firstCategory = isChild ? (detail.parentCategoryName ?? "") : detail.category.name
        let secondCategory = isChild ? detail.category.name : ""
        let converted = transaction.statisticalBaseMinor
        return [
            transaction.id,
            transaction.transactionDate,
            transaction.type.title,
            Money.decimalString(transaction.amountMinor,
                                fractionDigits: CurrencyCatalog.fractionDigits(for: originalCurrency)),
            originalCurrency,
            baseCurrency,
            converted.map {
                Money.decimalString($0, fractionDigits: CurrencyCatalog.fractionDigits(for: baseCurrency))
            } ?? "",
            transaction.exchangeRate ?? "",
            transaction.isConvertedToBase ? "converted" : "unconverted",
            firstCategory,
            secondCategory,
            encodeTags(detail.tags.map(\.name)),
            transaction.merchant ?? "",
            transaction.note ?? "",
            transaction.sourceRecordId ?? ""
        ]
    }

    /// Human-friendly tag list when unambiguous; a JSON string array when a
    /// tag contains separators or starts with "[". ImportService.parseTags
    /// understands both forms.
    static func encodeTags(_ names: [String]) -> String {
        guard !names.isEmpty else { return "" }
        let separators: Set<Character> = [",", "，", "、", ";", "；", "|"]
        let needsJSON = names.contains { name in
            name.contains(where: { separators.contains($0) || $0 == "\n" || $0 == "\r" })
                || name.hasPrefix("[")
        }
        if needsJSON,
           let data = try? JSONEncoder().encode(names),
           let text = String(data: data, encoding: .utf8) {
            return text
        }
        return names.joined(separator: "、")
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
