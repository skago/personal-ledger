import Foundation
import GRDB

struct AnalyticsBootstrapResult: Sendable {
    let allDataStart: DateOnly?
    let allDataEnd: DateOnly?
    let categories: [CategoryRecord]
    let baseSnapshot: AnalyticsSnapshot
    let initialDetails: [TransactionDetails]?
}

struct ManageCounts: Sendable {
    let categoryCount: Int
    let tagCount: Int
    let merchantCount: Int
    let transactionCount: Int
}

struct ManageOverviewSnapshot: Sendable {
    let categoryCount: Int
    let tagCount: Int
    let merchantCount: Int
    let transactionCount: Int
    let incomeMinor: Int64
    let expenseMinor: Int64
}

struct AnalyticsRepository {
    let manager: DatabaseManager

    /// Fetches date bounds, categories, base analytics snapshot and (when
    /// viewing the overview without a bucket filter) initial details in one
    /// background GRDB read instead of four serial actor hops.
    func bootstrapAsync(
        range: TimeRangeSelection,
        granularity: TrendBucketGranularity,
        detailSort: SearchSort,
        includeOverviewDetails: Bool
    ) async throws -> AnalyticsBootstrapResult {
        try await manager.read { db in
            let bounds = try TransactionRepository.dateRange(db)
            let categories = try CategoryRecord.fetchAll(db, sql: """
                SELECT * FROM categories
                ORDER BY type ASC, parent_id IS NOT NULL ASC, sort_order ASC, name ASC
                """)
            if range.kind == .all && bounds == nil {
                return AnalyticsBootstrapResult(
                    allDataStart: nil,
                    allDataEnd: nil,
                    categories: categories,
                    baseSnapshot: .empty,
                    initialDetails: []
                )
            }
            let resolvedBase = range.period(allStart: bounds?.first, allEnd: bounds?.last)
            let transactions = try LedgerTransaction.fetchAll(
                db,
                sql: """
                    SELECT * FROM transactions
                    WHERE transaction_date >= ? AND transaction_date <= ?
                    ORDER BY transaction_date ASC, created_at ASC
                    """,
                arguments: [resolvedBase.start.string, resolvedBase.end.string]
            )
            let baseSnapshot = Self.makeSnapshot(
                period: resolvedBase,
                transactions: transactions,
                categories: categories,
                trendGranularity: granularity
            )
            let initialDetails: [TransactionDetails]?
            if includeOverviewDetails {
                let filter = SearchFilter(type: nil, startDate: resolvedBase.start,
                                          endDate: resolvedBase.end, sort: detailSort)
                initialDetails = try TransactionRepository.allDetails(db, matching: filter)
            } else {
                initialDetails = nil
            }
            return AnalyticsBootstrapResult(
                allDataStart: bounds?.first,
                allDataEnd: bounds?.last,
                categories: categories,
                baseSnapshot: baseSnapshot,
                initialDetails: initialDetails
            )
        }
    }

    /// Loads every headline count and all-time totals for the 我的 tab in one
    /// background SQLite read instead of six sequential hops.
    func fetchManageCountsAsync() async throws -> ManageCounts {
        try await manager.read { db in
            try ManageCounts(categoryCount: CategoryRecord.fetchCount(db),
                             tagCount: TagRecord.fetchCount(db),
                             merchantCount: MerchantPresetRecord.fetchCount(db),
                             transactionCount: LedgerTransaction.fetchCount(db))
        }
    }

    func fetchManageOverviewAsync() async throws -> ManageOverviewSnapshot {
        try await manager.read { db in
            let categories = try CategoryRecord.fetchCount(db)
            let tags = try TagRecord.fetchCount(db)
            let merchants = try MerchantPresetRecord.fetchCount(db)
            let transactions = try LedgerTransaction.fetchCount(db)
            let totals: AnalyticsTotals
            if let bounds = try TransactionRepository.dateRange(db) {
                let period = AnalyticsPeriod.make(kind: .all, anchor: .today(),
                                                  customStart: bounds.first, customEnd: bounds.last)
                totals = try Self.loadTotals(db, period: period)
            } else {
                totals = AnalyticsTotals(incomeMinor: 0, expenseMinor: 0)
            }
            return ManageOverviewSnapshot(
                categoryCount: categories,
                tagCount: tags,
                merchantCount: merchants,
                transactionCount: transactions,
                incomeMinor: totals.incomeMinor,
                expenseMinor: totals.expenseMinor
            )
        }
    }

    func snapshot(for period: AnalyticsPeriod,
                  trendGranularity: TrendBucketGranularity = .week) throws -> AnalyticsSnapshot {
        try manager.read { db in
            try Self.loadSnapshot(db, period: period, trendGranularity: trendGranularity)
        }
    }

    /// Monday first. Include direct root entries and children, using the same
    /// base-currency eligibility as the category breakdown.
    func weekdayAmounts(period: AnalyticsPeriod, root: String, type: TransactionType) async throws -> [Int64] {
        try await manager.read { db in
            let rows = try Row.fetchAll(db, sql: """
                SELECT (CAST(strftime('%w', t.transaction_date) AS INTEGER) + 6) % 7 AS weekday,
                       COALESCE(SUM(\(TransactionRepository.convertedBaseSQL)), 0) AS total
                FROM transactions t JOIN categories c ON c.id = t.category_id
                WHERE t.transaction_date BETWEEN ? AND ? AND t.type = ?
                      AND (c.id = ? OR c.parent_id = ?)
                GROUP BY weekday
                """, arguments: [period.start.string, period.end.string, type.rawValue, root, root])
            var totals = Array(repeating: Int64.zero, count: 7)
            for row in rows {
                if let day: Int = row["weekday"], totals.indices.contains(day) {
                    totals[day] = row["total"]
                }
            }
            return totals
        }
    }

    func snapshotAsync(for period: AnalyticsPeriod,
                       trendGranularity: TrendBucketGranularity = .week) async throws -> AnalyticsSnapshot {
        try await manager.read { db in
            try Self.loadSnapshot(db, period: period, trendGranularity: trendGranularity)
        }
    }

    private static func loadSnapshot(_ db: Database, period: AnalyticsPeriod,
                                     trendGranularity: TrendBucketGranularity) throws -> AnalyticsSnapshot {
        let transactions = try LedgerTransaction.fetchAll(
            db,
            sql: """
                SELECT * FROM transactions
                WHERE transaction_date >= ? AND transaction_date <= ?
                ORDER BY transaction_date ASC, created_at ASC
                """,
            arguments: [period.start.string, period.end.string]
        )
        let categories = try CategoryRecord.fetchAll(db)
        return makeSnapshot(period: period, transactions: transactions,
                            categories: categories, trendGranularity: trendGranularity)
    }

    /// Headline totals without loading all transactions, trend buckets or
    /// category breakdowns into Swift. Used by the Me overview, which only
    /// needs two sums. The SQL uses the same converted/unconverted rule as
    /// `statisticalBaseMinor`.
    func totals(for period: AnalyticsPeriod) throws -> AnalyticsTotals {
        try manager.read { db in try Self.loadTotals(db, period: period) }
    }

    func totalsAsync(for period: AnalyticsPeriod) async throws -> AnalyticsTotals {
        try await manager.read { db in try Self.loadTotals(db, period: period) }
    }

    private static func loadTotals(_ db: Database, period: AnalyticsPeriod) throws -> AnalyticsTotals {
        let converted = TransactionRepository.convertedBaseSQL
        let row = try Row.fetchOne(
            db,
            sql: """
                SELECT COALESCE(SUM(CASE WHEN t.type = 'income' THEN \(converted) ELSE 0 END), 0) AS income,
                       COALESCE(SUM(CASE WHEN t.type = 'expense' THEN \(converted) ELSE 0 END), 0) AS expense
                FROM transactions t
                WHERE t.transaction_date >= ? AND t.transaction_date <= ?
                """,
            arguments: [period.start.string, period.end.string]
        )
        return AnalyticsTotals(
            incomeMinor: row?["income"] as Int64? ?? 0,
            expenseMinor: row?["expense"] as Int64? ?? 0
        )
    }

    static func makeSnapshot(period: AnalyticsPeriod,
                             transactions: [LedgerTransaction],
                             categories: [CategoryRecord],
                             trendGranularity: TrendBucketGranularity = .week) -> AnalyticsSnapshot {
        let income = transactions.filter { $0.type == .income }
            .compactMap(\.statisticalBaseMinor).reduce(Int64(0), +)
        let expense = transactions.filter { $0.type == .expense }
            .compactMap(\.statisticalBaseMinor).reduce(Int64(0), +)
        let categoryById = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
        let trend = makeTrend(period: period, transactions: transactions, granularity: trendGranularity)
        return AnalyticsSnapshot(
            incomeMinor: income,
            expenseMinor: expense,
            transactionCount: transactions.count,
            trend: trend,
            expenseCategories: makeCategoryBreakdown(type: .expense, transactions: transactions,
                                                     categoryById: categoryById),
            incomeCategories: makeCategoryBreakdown(type: .income, transactions: transactions,
                                                    categoryById: categoryById),
            unconverted: UnconvertedCurrencyAggregation.buckets(from: transactions)
        )
    }

    private struct BucketSpec {
        var key: String
        var label: String
        var start: DateOnly
        var end: DateOnly
    }

    private static func makeTrend(period: AnalyticsPeriod,
                                  transactions: [LedgerTransaction],
                                  granularity: TrendBucketGranularity) -> [TrendBucket] {
        let specs: [BucketSpec]
        switch granularity {
        case .week:
            specs = weekBuckets(period: period)
        case .month:
            specs = monthBuckets(period: period)
        case .year:
            specs = yearBuckets(period: period)
        }

        var indexByKey: [String: Int] = [:]
        for (index, spec) in specs.enumerated() { indexByKey[spec.key] = index }
        var income = Array(repeating: Int64(0), count: specs.count)
        var expense = Array(repeating: Int64(0), count: specs.count)
        for transaction in transactions {
            guard let date = DateOnly(string: transaction.transactionDate),
                  let baseAmount = transaction.statisticalBaseMinor else { continue }
            let key: String
            switch granularity {
            case .week:
                key = date.adding(days: -date.weekdayIndexMondayFirst).string
            case .month:
                key = String(transaction.transactionDate.prefix(7))
            case .year:
                key = String(transaction.transactionDate.prefix(4))
            }
            guard let index = indexByKey[key] else { continue }
            if transaction.type == .income {
                income[index] += baseAmount
            } else {
                expense[index] += baseAmount
            }
        }
        return specs.enumerated().map { index, spec in
            TrendBucket(id: spec.key, label: spec.label, startDate: spec.start.string,
                        endDate: spec.end.string, incomeMinor: income[index], expenseMinor: expense[index])
        }
    }

    private static func bucketSpecs(period: AnalyticsPeriod,
                                    granularity: TrendBucketGranularity) -> [BucketSpec] {
        switch granularity {
        case .week: weekBuckets(period: period)
        case .month: monthBuckets(period: period)
        case .year: yearBuckets(period: period)
        }
    }

    private static func bucketKey(for date: DateOnly, transactionDate: String,
                                  granularity: TrendBucketGranularity) -> String {
        switch granularity {
        case .week:
            return date.adding(days: -date.weekdayIndexMondayFirst).string
        case .month:
            return String(transactionDate.prefix(7))
        case .year:
            return String(transactionDate.prefix(4))
        }
    }

    private static func weekBuckets(period: AnalyticsPeriod) -> [BucketSpec] {
        var result: [BucketSpec] = []
        var monday = period.start.adding(days: -period.start.weekdayIndexMondayFirst)
        while monday <= period.end {
            let weekEnd = monday.adding(days: 6)
            let start = max(monday, period.start)
            let end = min(weekEnd, period.end)
            result.append(BucketSpec(key: monday.string, label: "",
                                     start: start, end: end))
            monday = monday.adding(days: 7)
        }
        // A week that crosses a year boundary gets an unambiguous label. When
        // the whole query is inside one year, M/d is enough.
        let spansYears = period.start.year != period.end.year
        let labels = result.map { spec in
            if L10n.locale.identifier.lowercased().hasPrefix("zh") {
                return spansYears ? "\(spec.start.year)/\(spec.start.month)/\(spec.start.day)"
                                  : "\(spec.start.month)/\(spec.start.day)"
            }
            return spansYears ? DateDisplay.dateRangeTitle(start: spec.start, end: spec.end)
                              : DateDisplay.shortDay(spec.start)
        }
        return zip(result, labels).map { spec, label in
            var copy = spec
            copy.label = label
            return copy
        }
    }

    private static func monthBuckets(period: AnalyticsPeriod) -> [BucketSpec] {
        var result: [BucketSpec] = []
        var cursor = period.start.firstDayOfMonth
        while cursor <= period.end {
            let start = max(cursor, period.start)
            let end = min(cursor.lastDayOfMonth, period.end)
            result.append(BucketSpec(
                key: String(format: "%04d-%02d", cursor.year, cursor.month),
                label: DateDisplay.monthLabel(cursor.month), start: start, end: end
            ))
            cursor = cursor.adding(months: 1)
        }
        let spansYears = period.start.year != period.end.year
        if spansYears {
            for index in result.indices {
                let date = DateOnly(string: result[index].start.string)!
                result[index].label = DateDisplay.yearMonthTitle(date)
            }
        }
        return result
    }

    private static func yearBuckets(period: AnalyticsPeriod) -> [BucketSpec] {
        var result: [BucketSpec] = []
        var year = period.start.year
        while year <= period.end.year {
            let first = DateOnly(year: year, month: 1, day: 1) ?? period.start
            let last = DateOnly(year: year, month: 12, day: 31) ?? period.end
            result.append(BucketSpec(key: String(year), label: DateDisplay.yearTitle(year),
                                     start: max(first, period.start), end: min(last, period.end)))
            year += 1
        }
        return result
    }

    private static func makeCategoryBreakdown(type: TransactionType,
                                              transactions: [LedgerTransaction],
                                              categoryById: [String: CategoryRecord]) -> [CategoryBreakdown] {
        let typed = transactions.filter { $0.type == type && $0.statisticalBaseMinor != nil }
        let total = typed.reduce(Int64(0)) { $0 + ($1.statisticalBaseMinor ?? 0) }
        guard total > 0 else { return [] }

        var rootAmounts: [String: Int64] = [:]
        var rootCounts: [String: Int] = [:]
        var childAmounts: [String: [String: Int64]] = [:]
        var childCounts: [String: [String: Int]] = [:]
        for transaction in typed {
            guard let category = categoryById[transaction.categoryId],
                  let amount = transaction.statisticalBaseMinor else { continue }
            let rootId = category.parentId ?? category.id
            rootAmounts[rootId, default: 0] += amount
            rootCounts[rootId, default: 0] += 1
            if rootId != category.id {
                childAmounts[rootId, default: [:]][category.id, default: 0] += amount
                childCounts[rootId, default: [:]][category.id, default: 0] += 1
            }
        }

        let roots = rootAmounts.keys.compactMap { rootId -> CategoryBreakdown? in
            guard let root = categoryById[rootId] else { return nil }
            let amount = rootAmounts[rootId] ?? 0
            let children = (childAmounts[rootId] ?? [:]).keys.compactMap { childId -> CategoryBreakdown? in
                guard let child = categoryById[childId] else { return nil }
                let childAmount = childAmounts[rootId]?[childId] ?? 0
                return CategoryBreakdown(
                    id: child.id, name: child.name, icon: child.icon, color: child.color,
                    customIcon: child.customIcon,
                    amountMinor: childAmount, count: childCounts[rootId]?[childId] ?? 0,
                    share: Double(childAmount) / Double(total), children: []
                )
            }.sorted {
                if $0.amountMinor != $1.amountMinor { return $0.amountMinor > $1.amountMinor }
                return $0.name.localizedCompare($1.name) == .orderedAscending
            }
            return CategoryBreakdown(
                id: root.id, name: root.name, icon: root.icon, color: root.color,
                customIcon: root.customIcon,
                amountMinor: amount, count: rootCounts[rootId] ?? 0,
                share: Double(amount) / Double(total), children: children
            )
        }.sorted {
            if $0.amountMinor != $1.amountMinor { return $0.amountMinor > $1.amountMinor }
            let leftOrder = categoryById[$0.id]?.sortOrder ?? 0
            let rightOrder = categoryById[$1.id]?.sortOrder ?? 0
            if leftOrder != rightOrder { return leftOrder < rightOrder }
            return $0.name.localizedCompare($1.name) == .orderedAscending
        }
        return roots
    }
}
