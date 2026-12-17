import Foundation
import GRDB

struct AnalyticsRepository {
    let manager: DatabaseManager

    func snapshot(for period: AnalyticsPeriod,
                  trendGranularity: TrendBucketGranularity = .week) throws -> AnalyticsSnapshot {
        try manager.read { db in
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
            return Self.makeSnapshot(period: period, transactions: transactions,
                                     categories: categories, trendGranularity: trendGranularity)
        }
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
