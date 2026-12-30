import Foundation

/// How the 明细 stream is organised. This is deliberately independent from
/// TimeRangeSelection: a custom range can still be grouped by year, quarter,
/// month, week or day.
enum LedgerTimeGrouping: String, CaseIterable, Identifiable, Codable, Sendable {
    case day
    case week
    case month
    case quarter
    case year

    var id: String { rawValue }
    var title: String {
        switch self {
        case .day: L10n.localized("按日")
        case .week: L10n.localized("按周")
        case .month: L10n.localized("按月")
        case .quarter: L10n.localized("按季度")
        case .year: L10n.localized("按年")
        }
    }

    /// Top-level grouping followed by natural sub-levels. The last level is
    /// always a day so every transaction can be revealed without ambiguity.
    var levels: [LedgerTimeGrouping] {
        switch self {
        case .day: [.day]
        case .week: [.week, .day]
        case .month: [.month, .day]
        case .quarter: [.quarter, .month, .day]
        case .year: [.year, .quarter, .month, .day]
        }
    }
}

struct TimeGroupNode: Identifiable, Equatable, Sendable {
    var id: String
    var level: LedgerTimeGrouping
    var title: String
    var start: DateOnly
    var end: DateOnly
    var incomeMinor: Int64
    var expenseMinor: Int64
    var count: Int
    var children: [TimeGroupNode]
    var transactions: [TransactionDetails]

    var netMinor: Int64 { incomeMinor - expenseMinor }

    var allGroupIDs: [String] {
        [id] + children.flatMap(\.allGroupIDs)
    }
}

/// Pure in-memory grouping over real repository results. It never invents
/// buckets: only levels that contain transactions are returned.
enum TimeGroupingBuilder {
    /// Pass `presorted: true` only when `details` is already ordered by date
    /// descending, createdAt descending, id descending (the order returned by
    /// the ledger repository). The ledger list uses this to avoid a second sort.
    static func build(details: [TransactionDetails], grouping: LedgerTimeGrouping,
                      presorted: Bool = false) -> [TimeGroupNode] {
        let sorted: [TransactionDetails]
        if presorted {
            sorted = details
        } else {
            sorted = details.sorted { lhs, rhs in
                let left = lhs.transaction
                let right = rhs.transaction
                if left.transactionDate != right.transactionDate { return left.transactionDate > right.transactionDate }
                if left.createdAt != right.createdAt { return left.createdAt > right.createdAt }
                return left.id > right.id
            }
        }
        let dated = sorted.compactMap { detail -> DatedDetail? in
            guard let date = DateOnly(string: detail.transaction.transactionDate) else { return nil }
            return DatedDetail(detail: detail, date: date)
        }
        return build(items: dated, levels: grouping.levels, parentID: "flow")
    }

    private struct DatedDetail {
        let detail: TransactionDetails
        let date: DateOnly
    }

    private static func build(items: [DatedDetail], levels: [LedgerTimeGrouping],
                              parentID: String) -> [TimeGroupNode] {
        guard let level = levels.first else { return [] }
        // Bucket once per distinct group instead of allocating a Calendar date
        // and formatting a title for every transaction. A day view over 10,000
        // rows now formats the at-most-1,096 unique day titles.
        var buckets: [DateOnly: [DatedDetail]] = [:]
        for item in items {
            let start = bucket(for: item.date, level: level).start
            buckets[start, default: []].append(item)
        }

        let remainingLevels = Array(levels.dropFirst())
        return buckets.keys.sorted { $0 > $1 }.map { key in
            let items = buckets[key] ?? []
            let interval = bucket(for: key, level: level)
            let id = "\(parentID)/\(level.rawValue)-\(interval.start.string)"
            var income: Int64 = 0
            var expense: Int64 = 0
            for item in items {
                guard let amount = item.detail.transaction.statisticalBaseMinor else { continue }
                if item.detail.transaction.type == .income {
                    income += amount
                } else {
                    expense += amount
                }
            }

            let children: [TimeGroupNode]
            let leaves: [TransactionDetails]
            if remainingLevels.isEmpty {
                children = []
                leaves = items.map(\.detail)
            } else {
                children = build(items: items, levels: remainingLevels, parentID: id)
                leaves = []
            }
            return TimeGroupNode(
                id: id, level: level, title: interval.title,
                start: interval.start, end: interval.end,
                incomeMinor: income, expenseMinor: expense, count: items.count,
                children: children, transactions: leaves
            )
        }
    }

    private struct Bucket {
        var start: DateOnly
        var end: DateOnly
        var title: String
    }

    private static func bucket(for date: DateOnly, level: LedgerTimeGrouping) -> Bucket {
        switch level {
        case .day:
            return Bucket(start: date, end: date, title: DateDisplay.fullDayTitle(date))
        case .week:
            let start = date.adding(days: -date.weekdayIndexMondayFirst)
            let end = start.adding(days: 6)
            return Bucket(start: start, end: end,
                          title: DateDisplay.weekRangeTitle(start: start, end: end))
        case .month:
            let start = date.firstDayOfMonth
            return Bucket(start: start, end: start.lastDayOfMonth, title: DateDisplay.monthTitle(start))
        case .quarter:
            let period = AnalyticsPeriod.make(kind: .quarter, anchor: date)
            return Bucket(start: period.start, end: period.end, title: period.title)
        case .year:
            let start = DateOnly(year: date.year, month: 1, day: 1) ?? date
            let end = DateOnly(year: date.year, month: 12, day: 31) ?? date
            return Bucket(start: start, end: end, title: DateDisplay.yearTitle(date.year))
        }
    }
}
