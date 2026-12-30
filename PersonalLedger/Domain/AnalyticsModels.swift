import Foundation

enum StatisticsPeriodKind: String, CaseIterable, Identifiable, Codable {
    case all
    case year
    case quarter
    case month
    case week
    case day
    case custom

    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: L10n.localized("全部")
        case .year: L10n.localized("年")
        case .quarter: L10n.localized("季度")
        case .month: L10n.localized("月")
        case .week: L10n.localized("周")
        case .day: L10n.localized("日")
        case .custom: L10n.localized("自定义")
        }
    }
}

/// V1.2 trend granularity: day-by-day bars are intentionally gone. The user
/// explicitly chooses week / month / year; the default is week.
enum TrendBucketGranularity: String, CaseIterable, Identifiable, Hashable {
    case week
    case month
    case year

    var id: String { rawValue }
    var title: String {
        switch self {
        case .week: L10n.localized("按周")
        case .month: L10n.localized("按月")
        case .year: L10n.localized("按年")
        }
    }
}

enum TrendGranularity: Equatable {
    case none
    case day
    case month
    case year
}

/// A lightweight aggregate for screens that only need headline totals.
struct AnalyticsTotals: Equatable, Sendable {
    var incomeMinor: Int64
    var expenseMinor: Int64
    var netMinor: Int64 { incomeMinor - expenseMinor }
}

/// Resolved inclusive date range for analytics. `anchor` is the date under the
/// current period (always a real day; custom mode uses its start date).
struct AnalyticsPeriod: Equatable, Sendable {
    var kind: StatisticsPeriodKind
    var anchor: DateOnly
    var start: DateOnly
    var end: DateOnly

    static func make(kind: StatisticsPeriodKind,
                     anchor: DateOnly,
                     customStart: DateOnly? = nil,
                     customEnd: DateOnly? = nil) -> AnalyticsPeriod {
        switch kind {
        case .day:
            return AnalyticsPeriod(kind: .day, anchor: anchor, start: anchor, end: anchor)
        case .week:
            let offset = anchor.weekdayIndexMondayFirst
            let start = anchor.adding(days: -offset)
            return AnalyticsPeriod(kind: .week, anchor: anchor, start: start, end: start.adding(days: 6))
        case .month:
            return AnalyticsPeriod(kind: .month, anchor: anchor, start: anchor.firstDayOfMonth, end: anchor.lastDayOfMonth)
        case .quarter:
            let quarterStartMonth = ((anchor.month - 1) / 3) * 3 + 1
            let start = DateOnly(year: anchor.year, month: quarterStartMonth, day: 1) ?? anchor.firstDayOfMonth
            let end = start.adding(months: 3).adding(days: -1)
            return AnalyticsPeriod(kind: .quarter, anchor: anchor, start: start, end: end)
        case .year:
            let start = DateOnly(year: anchor.year, month: 1, day: 1) ?? anchor
            let end = DateOnly(year: anchor.year, month: 12, day: 31) ?? anchor
            return AnalyticsPeriod(kind: .year, anchor: anchor, start: start, end: end)
        case .custom:
            let fallback = anchor
            var start = customStart ?? fallback
            var end = customEnd ?? fallback
            if start > end { swap(&start, &end) }
            return AnalyticsPeriod(kind: .custom, anchor: start, start: start, end: end)
        case .all:
            // Callers that know the ledger's actual data range pass it through
            // customStart/customEnd. Without bounds a one-day placeholder is
            // safer than inventing data.
            var start = customStart ?? anchor
            var end = customEnd ?? anchor
            if start > end { swap(&start, &end) }
            return AnalyticsPeriod(kind: .all, anchor: anchor, start: start, end: end)
        }
    }

    var inclusiveDayCount: Int { start.days(to: end) + 1 }

    var granularity: TrendGranularity {
        switch kind {
        case .day: .none
        case .week, .month: .day
        case .quarter: .month
        case .year: .month
        case .all:
            if inclusiveDayCount <= 31 { .day }
            else if inclusiveDayCount <= 366 { .month }
            else { .year }
        case .custom:
            if inclusiveDayCount <= 31 { .day }
            else if inclusiveDayCount <= 365 { .month }
            else { .year }
        }
    }

    var title: String {
        switch kind {
        case .day: return DateDisplay.fullDayTitle(start)
        case .week:
            return DateDisplay.weekRangeTitle(start: start, end: end)
        case .month: return DateDisplay.monthTitle(start)
        case .quarter: return DateDisplay.quarterTitle(start)
        case .year: return DateDisplay.yearTitle(start.year)
        case .all: return L10n.localized("全部时间")
        case .custom:
            return DateDisplay.dateRangeTitle(start: start, end: end)
        }
    }

    var trendCaption: String {
        switch granularity {
        case .none: L10n.localized("日统计不展示趋势")
        case .day: L10n.localized("按日")
        case .month: L10n.localized("按月")
        case .year: L10n.localized("按年")
        }
    }

    func shifted(by step: Int) -> AnalyticsPeriod {
        let nextAnchor: DateOnly
        switch kind {
        case .day: nextAnchor = anchor.adding(days: step)
        case .week: nextAnchor = anchor.adding(days: 7 * step)
        case .month:
            let first = anchor.firstDayOfMonth
            nextAnchor = first.adding(months: step)
        case .quarter:
            let quarterStartMonth = ((anchor.month - 1) / 3) * 3 + 1
            let first = DateOnly(year: anchor.year, month: quarterStartMonth, day: 1) ?? anchor
            nextAnchor = first.adding(months: 3 * step)
        case .year:
            nextAnchor = DateOnly(year: anchor.year + step, month: 1, day: 1) ?? anchor
        case .all:
            return self
        case .custom:
            let days = inclusiveDayCount * step
            return AnalyticsPeriod(kind: .custom, anchor: start.adding(days: days),
                                   start: start.adding(days: days), end: end.adding(days: days))
        }
        return AnalyticsPeriod.make(kind: kind, anchor: nextAnchor)
    }

    var searchFilterAll: SearchFilter {
        SearchFilter(startDate: start, endDate: end)
    }

    func searchFilter(type: TransactionType?) -> SearchFilter {
        SearchFilter(type: type, startDate: start, endDate: end)
    }
}


enum CategoryDisplayLevel: String, CaseIterable, Identifiable {
    case primary
    case secondary

    var id: String { rawValue }
    var title: String { self == .primary ? L10n.localized("一级分类") : L10n.localized("二级分类") }
}

enum CategoryChartStyle: String, CaseIterable, Identifiable {
    case bar
    case pie

    var id: String { rawValue }
    var title: String { self == .bar ? L10n.localized("条形图") : L10n.localized("饼图") }
}

extension AnalyticsSnapshot {
    /// Returns a coherent view of the same category query at the chosen
    /// hierarchy level. Primary rows aggregate every child; secondary rows are
    /// the leaf rows (a root with no children is itself a leaf). Shares already
    /// use the whole type total as denominator in both modes.
    func categories(type: TransactionType, level: CategoryDisplayLevel) -> [CategoryBreakdown] {
        let roots = type == .expense ? expenseCategories : incomeCategories
        switch level {
        case .primary:
            return roots
        case .secondary:
            return roots.flatMap { root -> [CategoryBreakdown] in
                if root.children.isEmpty {
                    var leaf = root
                    leaf.children = []
                    return [leaf]
                }
                return root.children.map { child in
                    var leaf = child
                    leaf.children = []
                    return leaf
                }
            }.sorted { lhs, rhs in
                if lhs.amountMinor != rhs.amountMinor { return lhs.amountMinor > rhs.amountMinor }
                return lhs.name.localizedCompare(rhs.name) == .orderedAscending
            }
        }
    }
}


/// One row in the category statistics, independent of SwiftUI. In "全部" mode
/// the type stays attached even when two categories share a name, and the
/// denominator is total occurrence (income + expense) — income and expense are
/// never netted against each other.
struct AnalyticsCategoryStat: Identifiable, Hashable {
    let type: TransactionType
    let breakdown: CategoryBreakdown
    let share: Double
    let includeTypeInName: Bool

    var id: String { "\(type.rawValue)-\(breakdown.id)" }
    var displayName: String {
        includeTypeInName ? "\(type.title) · \(breakdown.displayName)" : breakdown.displayName
    }
}

extension AnalyticsSnapshot {
    func categoryStats(scope: TransactionType?, level: CategoryDisplayLevel) -> [AnalyticsCategoryStat] {
        let types: [TransactionType] = scope.map { [$0] } ?? TransactionType.allCases
        let denominator: Int64
        switch scope {
        case .none: denominator = incomeMinor + expenseMinor
        case .expense?: denominator = expenseMinor
        case .income?: denominator = incomeMinor
        }
        var result: [AnalyticsCategoryStat] = []
        for type in types {
            for breakdown in categories(type: type, level: level) {
                let share = denominator > 0 ? Double(breakdown.amountMinor) / Double(denominator) : 0
                result.append(AnalyticsCategoryStat(type: type, breakdown: breakdown, share: share,
                                                    includeTypeInName: scope == nil))
            }
        }
        return result.sorted { lhs, rhs in
            if lhs.breakdown.amountMinor != rhs.breakdown.amountMinor {
                return lhs.breakdown.amountMinor > rhs.breakdown.amountMinor
            }
            if lhs.type != rhs.type { return lhs.type.rawValue < rhs.type.rawValue }
            return lhs.breakdown.displayName.localizedCompare(rhs.breakdown.displayName) == .orderedAscending
        }
    }
}

enum TrendScale {
    /// A tied maximum is not a single outlier. Keep zeros in the chart but
    /// don't offer zoom if there is no smaller non-zero value to inspect.
    static func lowLimit(_ values: [Int64]) -> Int64? {
        var peak: Int64 = 0
        var runnerUp: Int64 = 0
        for value in values {
            if value >= peak { runnerUp = peak; peak = value }
            else if value > runnerUp { runnerUp = value }
        }
        guard runnerUp > 0, peak / runnerUp >= 5 else { return nil }
        return runnerUp + max(1, runnerUp / 4)
    }
}
