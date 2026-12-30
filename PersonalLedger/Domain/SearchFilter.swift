import Foundation

enum SearchSort: String, CaseIterable, Identifiable, Codable, Sendable {
    case dateDesc
    case dateAsc
    case amountDesc
    case amountAsc

    var id: String { rawValue }
    var title: String {
        switch self {
        case .dateDesc: L10n.localized("日期从新到旧")
        case .dateAsc: L10n.localized("日期从旧到新")
        case .amountDesc: L10n.localized("金额从高到低")
        case .amountAsc: L10n.localized("金额从低到高")
        }
    }
}

/// The single filter model shared by home, analytics and search. A nil/empty
/// dimension does not restrict the result. Distinct dimensions are ANDed.
struct SearchFilter: Equatable, Hashable, Codable, Sendable {
    var type: TransactionType?
    var startDate: DateOnly?
    var endDate: DateOnly?
    var minAmountMinor: Int64?
    var maxAmountMinor: Int64?
    var categoryIds: Set<String> = []
    var tagIds: Set<String> = []
    var keyword: String = ""
    var sort: SearchSort = .dateDesc

    init(type: TransactionType? = nil,
         startDate: DateOnly? = nil,
         endDate: DateOnly? = nil,
         minAmountMinor: Int64? = nil,
         maxAmountMinor: Int64? = nil,
         categoryIds: Set<String> = [],
         tagIds: Set<String> = [],
         keyword: String = "",
         sort: SearchSort = .dateDesc) {
        self.type = type
        self.startDate = startDate
        self.endDate = endDate
        self.minAmountMinor = minAmountMinor
        self.maxAmountMinor = maxAmountMinor
        self.categoryIds = categoryIds
        self.tagIds = tagIds
        self.keyword = keyword
        self.sort = sort
    }

    var trimmedKeyword: String {
        keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var hasAnyCondition: Bool {
        type != nil || startDate != nil || endDate != nil ||
        minAmountMinor != nil || maxAmountMinor != nil ||
        !categoryIds.isEmpty || !tagIds.isEmpty || !trimmedKeyword.isEmpty
    }

    var activeConditionCount: Int {
        var count = 0
        if type != nil { count += 1 }
        if startDate != nil || endDate != nil { count += 1 }
        if minAmountMinor != nil || maxAmountMinor != nil { count += 1 }
        if !categoryIds.isEmpty { count += 1 }
        if !tagIds.isEmpty { count += 1 }
        if !trimmedKeyword.isEmpty { count += 1 }
        return count
    }

    /// Drops the dimensions used by the compact "全部/收入/支出" chips.
    mutating func clearQuickFilters() {
        type = nil
        startDate = nil
        endDate = nil
    }

    mutating func clearAll() {
        type = nil
        startDate = nil
        endDate = nil
        minAmountMinor = nil
        maxAmountMinor = nil
        categoryIds = []
        tagIds = []
        keyword = ""
        sort = .dateDesc
    }

    static func month(_ anchor: DateOnly, type: TransactionType? = nil) -> SearchFilter {
        SearchFilter(
            type: type,
            startDate: anchor.firstDayOfMonth,
            endDate: anchor.lastDayOfMonth
        )
    }

    static func range(_ start: DateOnly, _ end: DateOnly, type: TransactionType? = nil) -> SearchFilter {
        SearchFilter(type: type, startDate: min(start, end), endDate: max(start, end))
    }
}

struct SearchResultPage: Equatable, Sendable {
    var items: [TransactionDetails]
    var totalCount: Int
    var incomeMinor: Int64
    var expenseMinor: Int64
    var hasMore: Bool
    /// Original-currency amounts excluded from the base totals because no
    /// valid snapshot exists; shown separately by the search UI.
    var unconverted: [UnconvertedCurrencyBucket] = []

    var netMinor: Int64 { incomeMinor - expenseMinor }
}
