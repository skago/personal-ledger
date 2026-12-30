import Foundation

/// A transaction subset description. It is embedded in scoped backups
/// (format_version 2) and also used for the optional filter of selective
/// merges. Nil means "unrestricted"; an explicitly empty category list means
/// "no category" (the UI prevents exporting that state).
struct BackupExportScope: Codable, Equatable, Hashable {
    var dateFrom: String?
    var dateTo: String?
    var type: TransactionType?
    var categoryIds: [String]?
    var includeSettings: Bool

    init(dateFrom: String? = nil, dateTo: String? = nil,
         type: TransactionType? = nil, categoryIds: [String]? = nil,
         includeSettings: Bool = false) {
        self.dateFrom = dateFrom
        self.dateTo = dateTo
        self.type = type
        self.categoryIds = categoryIds
        self.includeSettings = includeSettings
    }

    enum CodingKeys: String, CodingKey {
        case dateFrom = "date_from"
        case dateTo = "date_to"
        case type
        case categoryIds = "category_ids"
        case includeSettings = "include_settings"
    }

    static let all = BackupExportScope()

    var hasTransactionFilter: Bool {
        dateFrom != nil || dateTo != nil || type != nil || categoryIds != nil
    }

    var normalized: BackupExportScope {
        var copy = self
        copy.categoryIds = categoryIds.map { Array(Set($0)).sorted() }
        return copy
    }

    /// Returns a localized problem for an invalid/contradictory selection.
    func validationProblem() -> String? {
        if let dateFrom, DateOnly(string: dateFrom) == nil {
            return "开始日期无效。"
        }
        if let dateTo, DateOnly(string: dateTo) == nil {
            return "结束日期无效。"
        }
        if let dateFrom, let dateTo, dateFrom > dateTo {
            return "开始日期不能晚于结束日期。"
        }
        if categoryIds?.isEmpty == true {
            return "没有选择任何分类。"
        }
        return nil
    }
}

/// Short human-readable summary used in restore confirmation and exported-file
/// metadata. It is intentionally derived from the persisted scope, never from
/// the number of transactions that happened to match at export time.
enum BackupScopeDescription {
    static func text(for scope: BackupExportScope, categories: [CategoryRecord]) -> String {
        var pieces: [String] = []
        if let from = scope.dateFrom, let to = scope.dateTo {
            pieces.append("\(from) ～ \(to)")
        } else if let from = scope.dateFrom {
            pieces.append(L10n.localized("从 \(from) 起"))
        } else if let to = scope.dateTo {
            pieces.append(L10n.localized("截至 \(to)"))
        }
        if let type = scope.type {
            pieces.append(type == .expense ? L10n.localized("仅支出") : L10n.localized("仅收入"))
        }
        if let ids = scope.categoryIds {
            let names = categories.filter { ids.contains($0.id) }.map(\.displayName)
            if names.isEmpty {
                pieces.append(L10n.localized("指定的分类"))
            } else if names.count <= 3 {
                pieces.append(names.joined(separator: " / "))
            } else {
                pieces.append(L10n.localized("已选 \(names.count) 个分类"))
            }
        }
        return pieces.isEmpty ? L10n.localized("全部交易") : pieces.joined(separator: " · ")
    }
}

/// Shared matching logic for scoped export and selective restore preview.
enum BackupScopeFilter {
    /// Expands selected category IDs to include their direct children, matching
    /// the category semantics used by the ledger's search filter. `nil` stays
    /// nil (= no category restriction).
    static func effectiveCategoryIds(for scope: BackupExportScope,
                                     categories: [CategoryRecord]) -> Set<String>? {
        guard let ids = scope.categoryIds else { return nil }
        let selected = Set(ids)
        let childIds = categories.filter { parent in
            guard let parentId = parent.parentId else { return false }
            return selected.contains(parentId)
        }.map(\.id)
        return selected.union(childIds)
    }

    static func transactions(in backup: LedgerBackup,
                             matching scope: BackupExportScope) -> [LedgerTransaction] {
        let normalized = scope.normalized
        let categoryIds = effectiveCategoryIds(for: normalized, categories: backup.categories)
        let from = normalized.dateFrom
        let to = normalized.dateTo
        let type = normalized.type
        return backup.transactions.filter { tx in
            if let from, tx.transactionDate < from { return false }
            if let to, tx.transactionDate > to { return false }
            if let type, tx.type != type { return false }
            if let categoryIds, !categoryIds.contains(tx.categoryId) { return false }
            return true
        }
    }
}
