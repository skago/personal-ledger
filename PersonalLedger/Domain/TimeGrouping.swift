import Foundation

/// How the 明细 stream is organised. This is deliberately independent from
/// TimeRangeSelection: a custom range can still be grouped by year, quarter,
/// month, week or day.
enum LedgerTimeGrouping: String, CaseIterable, Identifiable, Codable {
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

struct TimeGroupNode: Identifiable, Equatable {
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
    static func build(details: [TransactionDetails], grouping: LedgerTimeGrouping) -> [TimeGroupNode] {
        let sorted = details.sorted { lhs, rhs in
            let left = lhs.transaction
            let right = rhs.transaction
            if left.transactionDate != right.transactionDate { return left.transactionDate > right.transactionDate }
            if left.createdAt != right.createdAt { return left.createdAt > right.createdAt }
            return left.id > right.id
        }
        return build(items: sorted, levels: grouping.levels, parentID: "flow")
    }

    private struct BucketKey: Hashable {
        var start: DateOnly
    }

    private static func build(items: [TransactionDetails], levels: [LedgerTimeGrouping],
                              parentID: String) -> [TimeGroupNode] {
        guard let level = levels.first else { return [] }
        var buckets: [BucketKey: [TransactionDetails]] = [:]
        for item in items {
            guard let date = DateOnly(string: item.transaction.transactionDate) else { continue }
            let start = bucket(for: date, level: level).start
            buckets[BucketKey(start: start), default: []].append(item)
        }

        let remainingLevels = Array(levels.dropFirst())
        return buckets.keys.sorted { $0.start > $1.start }.map { key in
            let transactions = buckets[key] ?? []
            let interval = bucket(for: key.start, level: level)
            let id = "\(parentID)/\(level.rawValue)-\(interval.start.string)"
            let income = transactions.filter { $0.transaction.type == .income }
                .compactMap { $0.transaction.statisticalBaseMinor }
                .reduce(Int64(0), +)
            let expense = transactions.filter { $0.transaction.type == .expense }
                .compactMap { $0.transaction.statisticalBaseMinor }
                .reduce(Int64(0), +)

            let children: [TimeGroupNode]
            let leaves: [TransactionDetails]
            if remainingLevels.isEmpty {
                children = []
                leaves = transactions
            } else {
                children = build(items: transactions, levels: remainingLevels, parentID: id)
                leaves = []
            }
            return TimeGroupNode(
                id: id, level: level, title: interval.title,
                start: interval.start, end: interval.end,
                incomeMinor: income, expenseMinor: expense, count: transactions.count,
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
