import Foundation

/// User-selected time scope shared by 明细 / 搜索 / 图表. It keeps the chosen
/// preset and anchor separately from the resolved inclusive date interval.
struct TimeRangeSelection: Equatable, Hashable {
    var kind: StatisticsPeriodKind
    var anchor: DateOnly
    var customStart: DateOnly
    var customEnd: DateOnly

    init(kind: StatisticsPeriodKind = .month,
         anchor: DateOnly = .today(),
         customStart: DateOnly? = nil,
         customEnd: DateOnly? = nil) {
        self.kind = kind
        self.anchor = anchor
        self.customStart = customStart ?? anchor
        self.customEnd = customEnd ?? anchor
    }

    var isAll: Bool { kind == .all }

    /// Resolves a concrete inclusive interval. For `.all`, pass the ledger's
    /// actual first/last transaction dates so aggregation never invents data.
    func period(allStart: DateOnly? = nil, allEnd: DateOnly? = nil) -> AnalyticsPeriod {
        if kind == .all {
            let start = allStart ?? customStart
            let end = allEnd ?? customEnd
            return AnalyticsPeriod.make(kind: .all, anchor: anchor,
                                        customStart: start, customEnd: end)
        }
        if kind == .custom {
            return AnalyticsPeriod.make(kind: .custom, anchor: anchor,
                                        customStart: customStart, customEnd: customEnd)
        }
        return AnalyticsPeriod.make(kind: kind, anchor: anchor)
    }

    func title(allStart: DateOnly? = nil, allEnd: DateOnly? = nil) -> String {
        period(allStart: allStart, allEnd: allEnd).title
    }

    func shifted(by step: Int, allStart: DateOnly? = nil, allEnd: DateOnly? = nil) -> TimeRangeSelection {
        guard kind != .all, kind != .custom else { return self }
        let shifted = period().shifted(by: step)
        return TimeRangeSelection(kind: kind, anchor: shifted.anchor)
    }

    /// Switch the span without changing the currently displayed interval's
    /// anchor. Selecting custom pre-fills the current actual start/end date at
    /// day precision so the wheels immediately show the current range.
    func changingKind(to newKind: StatisticsPeriodKind,
                      allStart: DateOnly? = nil, allEnd: DateOnly? = nil) -> TimeRangeSelection {
        if newKind == kind { return self }
        var next = self
        if newKind == .custom {
            let current = period(allStart: allStart, allEnd: allEnd)
            next.customStart = current.start
            next.customEnd = current.end
        }
        next.kind = newKind
        return next
    }

    func searchFilter(type: TransactionType? = nil) -> SearchFilter {
        guard kind != .all else {
            return SearchFilter(type: type)
        }
        let p = period()
        return SearchFilter(type: type, startDate: p.start, endDate: p.end)
    }

    /// Best-effort reconstruction from a SearchFilter's dates. A nil/nil range
    /// means 全部时间. Anything that exactly matches a preset is restored to that
    /// preset so the shared range control shows the meaningful name.
    static func infer(start: DateOnly?, end: DateOnly?) -> TimeRangeSelection {
        guard let start, let end else {
            if start == nil && end == nil {
                return TimeRangeSelection(kind: .all)
            }
            let anchor = start ?? end!
            return TimeRangeSelection(kind: .custom, anchor: anchor,
                                      customStart: start ?? anchor, customEnd: end ?? anchor)
        }
        if start == end { return TimeRangeSelection(kind: .day, anchor: start) }
        let week = AnalyticsPeriod.make(kind: .week, anchor: start)
        if week.start == start && week.end == end { return TimeRangeSelection(kind: .week, anchor: start) }
        let month = AnalyticsPeriod.make(kind: .month, anchor: start)
        if month.start == start && month.end == end { return TimeRangeSelection(kind: .month, anchor: start) }
        let quarter = AnalyticsPeriod.make(kind: .quarter, anchor: start)
        if quarter.start == start && quarter.end == end { return TimeRangeSelection(kind: .quarter, anchor: start) }
        let year = AnalyticsPeriod.make(kind: .year, anchor: start)
        if year.start == start && year.end == end { return TimeRangeSelection(kind: .year, anchor: start) }
        return TimeRangeSelection(kind: .custom, anchor: start, customStart: start, customEnd: end)
    }
}


/// 明细 remembers its last selected span in UserDefaults. The period itself is
/// re-anchored to today on the next launch (so "按月" means the current natural
/// month); an explicit custom interval keeps its chosen start/end.
enum HomeTimeRangePreference {
    static let kindKey = "ledger.home.timeRange.kind"
    static let customStartKey = "ledger.home.timeRange.customStart"
    static let customEndKey = "ledger.home.timeRange.customEnd"
    static let allowedKinds: [StatisticsPeriodKind] = [.year, .quarter, .month, .week, .custom]

    static func load(defaults: UserDefaults = .standard) -> TimeRangeSelection {
        let raw = defaults.string(forKey: kindKey) ?? ""
        guard let kind = StatisticsPeriodKind(rawValue: raw), allowedKinds.contains(kind) else {
            return TimeRangeSelection(kind: .month, anchor: .today())
        }
        if kind == .custom {
            if let startString = defaults.string(forKey: customStartKey),
               let endString = defaults.string(forKey: customEndKey),
               let start = DateOnly(string: startString),
               let end = DateOnly(string: endString), start <= end {
                return TimeRangeSelection(kind: .custom, anchor: start, customStart: start, customEnd: end)
            }
            return TimeRangeSelection(kind: .month, anchor: .today())
        }
        return TimeRangeSelection(kind: kind, anchor: .today())
    }

    static func save(_ selection: TimeRangeSelection, defaults: UserDefaults = .standard) {
        guard allowedKinds.contains(selection.kind) else { return }
        defaults.set(selection.kind.rawValue, forKey: kindKey)
        switch selection.kind {
        case .custom:
            defaults.set(selection.customStart.string, forKey: customStartKey)
            defaults.set(selection.customEnd.string, forKey: customEndKey)
        default:
            defaults.removeObject(forKey: customStartKey)
            defaults.removeObject(forKey: customEndKey)
        }
    }

    static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: kindKey)
        defaults.removeObject(forKey: customStartKey)
        defaults.removeObject(forKey: customEndKey)
    }
}
