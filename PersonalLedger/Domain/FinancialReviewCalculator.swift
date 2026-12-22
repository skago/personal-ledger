import Foundation

/// One GROUP BY month × category row. It is deliberately a raw fact, not a
/// localized row, and only includes eligible expense transactions.
struct FinancialReviewMonthlyCategoryAggregate: Equatable, Sendable {
    let monthStart: DateOnly
    let categoryId: String
    let amountMinor: Int64
    let count: Int
}

/// Input assembled by `FinancialReviewRepository` in one consistent read.
/// `FinancialReviewCalculator` never touches SQLite, locale or display copy.
struct FinancialReviewSourceData: Sendable {
    let period: FinancialReviewPeriod
    let baseCurrency: String
    let ledgerRange: FinancialReviewLedgerRange?
    let currentTotals: FinancialReviewTotals
    let previousTotals: FinancialReviewTotals?
    let currentUnconverted: [UnconvertedCurrencyBucket]
    let previousUnconverted: [UnconvertedCurrencyBucket]
    let monthlyCategories: [FinancialReviewMonthlyCategoryAggregate]
    let categories: [CategoryRecord]
    let largestExpense: LedgerTransaction?
}

/// Checked integer arithmetic for monetary facts. SQLite SUM still runs in
/// Int64; row amounts are bounded by Money.maxMinor and 50k performance data is
/// far inside the range. Every Swift-side delta / net / aggregate goes through
/// these helpers so an input outside that range fails closed rather than
/// wrapping or silently clamping.
enum FinancialReviewArithmetic {
    static func add(_ lhs: Int64, _ rhs: Int64) throws -> Int64 {
        let (value, overflow) = lhs.addingReportingOverflow(rhs)
        if overflow { throw FinancialReviewDataError.amountOverflow }
        return value
    }

    static func subtract(_ lhs: Int64, _ rhs: Int64) throws -> Int64 {
        let (value, overflow) = lhs.subtractingReportingOverflow(rhs)
        if overflow { throw FinancialReviewDataError.amountOverflow }
        return value
    }

    static func sum(_ values: [Int64]) throws -> Int64 {
        var total: Int64 = 0
        for value in values { total = try add(total, value) }
        return total
    }

    /// Returns a percentage in percent units (2.8 means 2.8%), rounded once
    /// with Foundation's decimal rounded arithmetic (`.plain`, 1 decimal
    /// place). A zero or negative denominator never produces a percentage.
    static func roundedPercent(numerator: Int64, denominator: Int64) -> Decimal? {
        guard denominator > 0 else { return nil }
        var raw = Decimal(numerator) * Decimal(100) / Decimal(denominator)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &raw, 1, .plain)
        return rounded
    }
}

enum FinancialReviewCalculator {
    private struct AmountCount: Equatable {
        var amountMinor: Int64
        var count: Int

        static let zero = AmountCount(amountMinor: 0, count: 0)
    }

    private struct CategoryBuildOutput {
        let summaries: [FinancialReviewCategorySummary]
        let rootMonthly: [DateOnly: [String: AmountCount]]
    }

    // MARK: - Report

    static func report(from source: FinancialReviewSourceData) throws -> FinancialReviewReport {
        let period = source.period
        let reason = comparisonUnavailableReason(
            period: period,
            currentTotals: source.currentTotals,
            previousTotals: source.previousTotals,
            previousUnconverted: source.previousUnconverted,
            ledgerRange: source.ledgerRange
        )
        let comparison = reason == nil
            ? try makeComparison(current: source.currentTotals,
                                 previous: source.previousTotals!,
                                 previousUnconverted: source.previousUnconverted)
            : nil

#if DEBUG
        let aggregationStart = CFAbsoluteTimeGetCurrent()
#endif
        let categoryOutput = try buildCategories(
            source: source,
            comparisonAvailable: comparison != nil,
            previousTotals: source.previousTotals
        )
#if DEBUG
        FinancialReviewTimingRecorder.record(
            "report-aggregation",
            milliseconds: (CFAbsoluteTimeGetCurrent() - aggregationStart) * 1000
        )
        let changeInsightStart = CFAbsoluteTimeGetCurrent()
#endif
        let changeInsight = try buildChangeInsight(
            period: period,
            currentTotals: source.currentTotals,
            comparison: comparison,
            comparisonReason: reason,
            categories: categoryOutput.summaries
        )
#if DEBUG
        FinancialReviewTimingRecorder.record(
            "report-insight",
            milliseconds: (CFAbsoluteTimeGetCurrent() - changeInsightStart) * 1000
        )
        let streakStart = CFAbsoluteTimeGetCurrent()
#endif
        let streakInsight = try buildStreak(
            period: period,
            ledgerRange: source.ledgerRange,
            categoriesById: Dictionary(source.categories.map { ($0.id, $0) },
                                      uniquingKeysWith: { first, _ in first }),
            rootMonthly: categoryOutput.rootMonthly
        )
#if DEBUG
        FinancialReviewTimingRecorder.record(
            "report-streak",
            milliseconds: (CFAbsoluteTimeGetCurrent() - streakStart) * 1000
        )
#endif

        let state = reportState(
            ledgerRange: source.ledgerRange,
            totals: source.currentTotals
        )

        let largestExpense = try makeLargestExpense(source: source)

        let report = FinancialReviewReport(
            period: period,
            baseCurrency: source.baseCurrency,
            state: state,
            totals: source.currentTotals,
            comparison: comparison,
            comparisonUnavailableReason: reason,
            categories: categoryOutput.summaries,
            changeInsight: changeInsight,
            streakInsight: streakInsight,
            unconverted: source.currentUnconverted,
            previousUnconverted: source.previousUnconverted,
            largestExpense: largestExpense,
            ledgerRange: source.ledgerRange
        )
        return report
    }

    static func comparisonUnavailableReason(
        period: FinancialReviewPeriod,
        currentTotals: FinancialReviewTotals,
        previousTotals: FinancialReviewTotals?,
        previousUnconverted: [UnconvertedCurrencyBucket] = [],
        ledgerRange: FinancialReviewLedgerRange?
    ) -> FinancialReviewComparisonUnavailableReason? {
        if !period.isComplete { return .currentPeriodIncomplete }
        if currentTotals.includedRecordCount == 0 { return .noCurrentEligibleRecords }
        if ledgerRange == nil || ledgerRange!.earliest > period.previousStart {
            return .insufficientLedgerHistory
        }
        if let previousTotals, previousTotals.allRecordCount > 0,
           previousTotals.includedRecordCount == 0 {
            return previousUnconverted.isEmpty
                ? .noPreviousEligibleRecords
                : .previousPeriodUnconvertedOnly
        }
        if previousTotals == nil || previousTotals!.includedRecordCount == 0 {
            return .noPreviousEligibleRecords
        }
        return nil
    }

    private static func makeComparison(current: FinancialReviewTotals,
                                       previous: FinancialReviewTotals,
                                       previousUnconverted: [UnconvertedCurrencyBucket]) throws -> FinancialReviewComparison {
        let incomeDelta = try FinancialReviewArithmetic.subtract(current.incomeMinor, previous.incomeMinor)
        let expenseDelta = try FinancialReviewArithmetic.subtract(current.expenseMinor, previous.expenseMinor)
        let netDelta = try FinancialReviewArithmetic.subtract(current.netMinor, previous.netMinor)
        return FinancialReviewComparison(
            previousTotals: previous,
            previousUnconverted: previousUnconverted,
            incomeDeltaMinor: incomeDelta,
            expenseDeltaMinor: expenseDelta,
            netDeltaMinor: netDelta,
            incomeCountDelta: current.incomeCount - previous.incomeCount,
            expenseCountDelta: current.expenseCount - previous.expenseCount,
            incomeChangeRate: try changeRate(current: current.incomeMinor, previous: previous.incomeMinor,
                                             currentCount: current.incomeCount, previousCount: previous.incomeCount),
            expenseChangeRate: try changeRate(current: current.expenseMinor, previous: previous.expenseMinor,
                                              currentCount: current.expenseCount, previousCount: previous.expenseCount)
        )
    }

    private static func reportState(ledgerRange: FinancialReviewLedgerRange?,
                                    totals: FinancialReviewTotals) -> FinancialReviewReportState {
        if ledgerRange == nil { return .emptyLedger }
        if totals.allRecordCount == 0 { return .noRecordsInPeriod }
        if totals.includedRecordCount == 0 { return .unconvertedOnly }
        if totals.allRecordCount == 1 { return .singleRecord }
        return .ready
    }

    private static func makeLargestExpense(source: FinancialReviewSourceData) throws -> FinancialReviewLargestExpense? {
        guard let transaction = source.largestExpense else { return nil }
        guard let date = DateOnly(string: transaction.transactionDate) else {
            throw FinancialReviewDataError.invalidTransactionDate(transactionId: transaction.id)
        }
        let categoryById = Dictionary(source.categories.map { ($0.id, $0) },
                                      uniquingKeysWith: { first, _ in first })
        guard let category = categoryById[transaction.categoryId] else {
            throw FinancialReviewDataError.missingCategory(categoryId: transaction.categoryId)
        }
        let rootId = category.parentId ?? category.id
        guard let root = categoryById[rootId] else {
            throw FinancialReviewDataError.missingCategory(categoryId: rootId)
        }
        guard let baseAmount = transaction.statisticalBaseMinor else { return nil }
        return FinancialReviewLargestExpense(
            transactionId: transaction.id,
            transactionDate: date,
            rootCategoryId: root.id,
            categoryId: category.id,
            baseAmountMinor: baseAmount,
            originalAmountMinor: transaction.amountMinor,
            originalCurrency: transaction.effectiveOriginalCurrency
        )
    }

    // MARK: - Categories

    private static func buildCategories(source: FinancialReviewSourceData,
                                        comparisonAvailable: Bool,
                                        previousTotals: FinancialReviewTotals?) throws -> CategoryBuildOutput {
        let period = source.period
        let categoryById = Dictionary(source.categories.map { ($0.id, $0) },
                                      uniquingKeysWith: { first, _ in first })
        var leafMonthly: [DateOnly: [String: AmountCount]] = [:]
        var rootMonthly: [DateOnly: [String: AmountCount]] = [:]

        for row in source.monthlyCategories {
            guard let category = categoryById[row.categoryId] else {
                throw FinancialReviewDataError.missingCategory(categoryId: row.categoryId)
            }
            let rootId = category.parentId ?? category.id
            if let parentId = category.parentId, categoryById[parentId] == nil {
                throw FinancialReviewDataError.missingCategory(categoryId: parentId)
            }
            var leafForMonth = leafMonthly[row.monthStart] ?? [:]
            var leafValue = leafForMonth[category.id] ?? .zero
            leafValue.amountMinor = try FinancialReviewArithmetic.add(leafValue.amountMinor, row.amountMinor)
            leafValue.count += row.count
            leafForMonth[category.id] = leafValue
            leafMonthly[row.monthStart] = leafForMonth

            var rootForMonth = rootMonthly[row.monthStart] ?? [:]
            var rootValue = rootForMonth[rootId] ?? .zero
            rootValue.amountMinor = try FinancialReviewArithmetic.add(rootValue.amountMinor, row.amountMinor)
            rootValue.count += row.count
            rootForMonth[rootId] = rootValue
            rootMonthly[row.monthStart] = rootForMonth
        }

        let currentLeaves = leafMonthly[period.start] ?? [:]
        let previousLeaves = comparisonAvailable ? (leafMonthly[period.previousStart] ?? [:]) : [:]
        let currentRoots = rootMonthly[period.start] ?? [:]
        let previousRoots = comparisonAvailable ? (rootMonthly[period.previousStart] ?? [:]) : [:]
        let rootIds = Set(currentRoots.keys).union(previousRoots.keys)
        let childrenByParent = Dictionary(grouping: source.categories.filter { $0.parentId != nil }) { $0.parentId! }

        var summaries: [FinancialReviewCategorySummary] = []
        for rootId in rootIds {
            guard let root = categoryById[rootId] else {
                throw FinancialReviewDataError.missingCategory(categoryId: rootId)
            }
            let current = currentRoots[rootId] ?? .zero
            let previous = comparisonAvailable ? (previousRoots[rootId] ?? .zero) : nil

            let childRecords = (childrenByParent[rootId] ?? [])
                .filter { child in
                    currentLeaves[child.id] != nil || previousLeaves[child.id] != nil
                }
                .sorted { lhs, rhs in
                    let leftCurrent = currentLeaves[lhs.id]?.amountMinor ?? 0
                    let rightCurrent = currentLeaves[rhs.id]?.amountMinor ?? 0
                    if leftCurrent != rightCurrent { return leftCurrent > rightCurrent }
                    let leftPrevious = previousLeaves[lhs.id]?.amountMinor ?? 0
                    let rightPrevious = previousLeaves[rhs.id]?.amountMinor ?? 0
                    if leftPrevious != rightPrevious { return leftPrevious > rightPrevious }
                    return lhs.id < rhs.id
                }
            let children = try childRecords.map { child in
                try makeCategorySummary(
                    category: child,
                    current: currentLeaves[child.id] ?? .zero,
                    previous: comparisonAvailable ? (previousLeaves[child.id] ?? .zero) : nil,
                    currentTotal: source.currentTotals.expenseMinor,
                    previousTotal: previousTotals?.expenseMinor,
                    period: period,
                    children: [],
                    comparisonAvailable: comparisonAvailable
                )
            }

            summaries.append(try makeCategorySummary(
                category: root,
                current: current,
                previous: previous,
                currentTotal: source.currentTotals.expenseMinor,
                previousTotal: previousTotals?.expenseMinor,
                period: period,
                children: children,
                comparisonAvailable: comparisonAvailable
            ))
        }

        summaries.sort { lhs, rhs in
            if lhs.currentAmountMinor != rhs.currentAmountMinor {
                return lhs.currentAmountMinor > rhs.currentAmountMinor
            }
            let leftPrevious = lhs.previousAmountMinor ?? 0
            let rightPrevious = rhs.previousAmountMinor ?? 0
            if leftPrevious != rightPrevious { return leftPrevious > rightPrevious }
            return lhs.id < rhs.id
        }

        let currentCategorySum = try FinancialReviewArithmetic.sum(summaries.map(\.currentAmountMinor))
        if currentCategorySum != source.currentTotals.expenseMinor {
            throw FinancialReviewDataError.categoryTotalMismatch(
                currentExpenseMinor: source.currentTotals.expenseMinor,
                categoryExpenseMinor: currentCategorySum
            )
        }
        let currentCategoryCount = summaries.reduce(0) { $0 + $1.currentCount }
        if currentCategoryCount != source.currentTotals.expenseCount {
            throw FinancialReviewDataError.categoryCountMismatch(
                currentExpenseCount: source.currentTotals.expenseCount,
                categoryExpenseCount: currentCategoryCount
            )
        }
        if comparisonAvailable, let previousTotals {
            let previousSum = try FinancialReviewArithmetic.sum(summaries.map { $0.previousAmountMinor ?? 0 })
            if previousSum != previousTotals.expenseMinor {
                throw FinancialReviewDataError.previousCategoryTotalMismatch(
                    previousExpenseMinor: previousTotals.expenseMinor,
                    categoryExpenseMinor: previousSum
                )
            }
            let previousCategoryCount = summaries.reduce(0) { $0 + ($1.previousCount ?? 0) }
            if previousCategoryCount != previousTotals.expenseCount {
                throw FinancialReviewDataError.previousCategoryCountMismatch(
                    previousExpenseCount: previousTotals.expenseCount,
                    categoryExpenseCount: previousCategoryCount
                )
            }
        }
        return CategoryBuildOutput(summaries: summaries, rootMonthly: rootMonthly)
    }

    private static func makeCategorySummary(category: CategoryRecord,
                                            current: AmountCount,
                                            previous: AmountCount?,
                                            currentTotal: Int64,
                                            previousTotal: Int64?,
                                            period: FinancialReviewPeriod,
                                            children: [FinancialReviewCategorySummary],
                                            comparisonAvailable: Bool) throws -> FinancialReviewCategorySummary {
        let currentShare: Decimal? = current.count > 0 && currentTotal > 0
            ? FinancialReviewArithmetic.roundedPercent(numerator: current.amountMinor, denominator: currentTotal)
            : nil
        let previousShare: Decimal? = comparisonAvailable && previous != nil && previous!.count > 0
            && (previousTotal ?? 0) > 0
            ? FinancialReviewArithmetic.roundedPercent(numerator: previous!.amountMinor, denominator: previousTotal!)
            : nil
        let delta: Int64? = comparisonAvailable && previous != nil
            ? try FinancialReviewArithmetic.subtract(current.amountMinor, previous!.amountMinor)
            : nil
        let rate = comparisonAvailable && previous != nil
            ? try changeRate(current: current.amountMinor, previous: previous!.amountMinor,
                             currentCount: current.count, previousCount: previous!.count)
            : nil
        return FinancialReviewCategorySummary(
            category: category,
            currentAmountMinor: current.amountMinor,
            currentCount: current.count,
            currentShare: currentShare,
            previousAmountMinor: previous?.amountMinor,
            previousCount: previous?.count,
            previousShare: previousShare,
            deltaMinor: delta,
            changeRate: rate,
            children: children,
            currentBillsQuery: FinancialReviewBillsQuery(
                startDate: period.start,
                endDate: period.effectiveEnd,
                rootCategoryId: category.id
            ),
            previousBillsQuery: comparisonAvailable ? FinancialReviewBillsQuery(
                startDate: period.previousStart,
                endDate: period.previousEnd,
                rootCategoryId: category.id
            ) : nil
        )
    }

    // MARK: - Change insight

    private static func buildChangeInsight(period: FinancialReviewPeriod,
                                           currentTotals: FinancialReviewTotals,
                                           comparison: FinancialReviewComparison?,
                                           comparisonReason: FinancialReviewComparisonUnavailableReason?,
                                           categories: [FinancialReviewCategorySummary]) throws -> FinancialReviewChangeInsight {
        guard comparison != nil else {
            return .unavailable(.comparisonUnavailable(comparisonReason ?? .noPreviousEligibleRecords))
        }
        if currentTotals.expenseCount == 0 {
            return .unavailable(.noCurrentEligibleExpenseRecords)
        }
        let changes = categories.compactMap { summary -> FinancialReviewCategoryChange? in
            guard let previousAmount = summary.previousAmountMinor,
                  let previousCount = summary.previousCount,
                  let delta = summary.deltaMinor else { return nil }
            return FinancialReviewCategoryChange(
                category: summary.category,
                currentAmountMinor: summary.currentAmountMinor,
                previousAmountMinor: previousAmount,
                deltaMinor: delta,
                changeRate: summary.changeRate,
                currentCount: summary.currentCount,
                previousCount: previousCount,
                currentBillsQuery: summary.currentBillsQuery,
                previousBillsQuery: summary.previousBillsQuery ?? FinancialReviewBillsQuery(
                    startDate: period.previousStart,
                    endDate: period.previousEnd,
                    rootCategoryId: summary.category.id
                )
            )
        }

        let delta = comparison!.expenseDeltaMinor
        let changed = changes.filter { $0.deltaMinor != 0 }
            .sorted { lhs, rhs in
                let leftMagnitude = lhs.deltaMinor.magnitude
                let rightMagnitude = rhs.deltaMinor.magnitude
                if leftMagnitude != rightMagnitude { return leftMagnitude > rightMagnitude }
                return lhs.id < rhs.id
            }

        let kind: FinancialReviewChangeKind
        if delta > 0 { kind = .increase }
        else if delta < 0 { kind = .decrease }
        else if changed.isEmpty { kind = .noChange }
        else { kind = .structureChange }

        let leading: [FinancialReviewCategoryChange]
        let offsetting: [FinancialReviewCategoryChange]
        switch kind {
        case .increase:
            let maxPositive = changed.filter { $0.deltaMinor > 0 }.map(\.deltaMinor).max() ?? 0
            leading = changed.filter { $0.deltaMinor == maxPositive && maxPositive > 0 }
            let minNegative = changed.filter { $0.deltaMinor < 0 }.map(\.deltaMinor).min() ?? 0
            offsetting = changed.filter { $0.deltaMinor == minNegative && minNegative < 0 }
        case .decrease:
            let minNegative = changed.filter { $0.deltaMinor < 0 }.map(\.deltaMinor).min() ?? 0
            leading = changed.filter { $0.deltaMinor == minNegative && minNegative < 0 }
            let maxPositive = changed.filter { $0.deltaMinor > 0 }.map(\.deltaMinor).max() ?? 0
            offsetting = changed.filter { $0.deltaMinor == maxPositive && maxPositive > 0 }
        case .structureChange:
            let maxMagnitude = changed.map { $0.deltaMinor.magnitude }.max() ?? 0
            leading = changed.filter { $0.deltaMinor.magnitude == maxMagnitude }
            offsetting = []
        case .noChange:
            leading = []
            offsetting = []
        }

        let leadingDelta = try FinancialReviewArithmetic.sum(leading.map(\.deltaMinor))
        let offsettingDelta = try FinancialReviewArithmetic.sum(offsetting.map(\.deltaMinor))
        let otherNet = try FinancialReviewArithmetic.subtract(
            try FinancialReviewArithmetic.subtract(delta, leadingDelta),
            offsettingDelta
        )
        return .analysis(FinancialReviewChangeAnalysis(
            metric: .expenseChange,
            kind: kind,
            currentExpenseMinor: currentTotals.expenseMinor,
            previousExpenseMinor: comparison!.previousTotals.expenseMinor,
            deltaMinor: delta,
            changeRate: comparison!.expenseChangeRate,
            changeRateDenominatorMinor: comparison!.expenseChangeRate == nil ? nil : comparison!.previousTotals.expenseMinor,
            leadingChanges: leading,
            offsettingChanges: offsetting,
            otherNetDeltaMinor: otherNet,
            changedCategories: changed,
            currentRange: period.currentRange,
            previousRange: period.previousRange
        ))
    }

    // MARK: - Continuous change

    /// Standalone streak-only entry point for a future refresh action. It uses
    /// the same pure rule and the same four-month query window as `report`.
    static func streakOutcome(period: FinancialReviewPeriod,
                              ledgerRange: FinancialReviewLedgerRange?,
                              monthlyCategories: [FinancialReviewMonthlyCategoryAggregate],
                              categories: [CategoryRecord]) throws -> FinancialReviewStreakOutcome {
        if !period.isComplete { return .unavailable(.currentPeriodIncomplete) }
        guard let ledgerRange, ledgerRange.earliest <= period.lookbackStart else {
            return .unavailable(.insufficientLedgerHistory)
        }
        let categoriesById = Dictionary(categories.map { ($0.id, $0) },
                                        uniquingKeysWith: { first, _ in first })
        var rootMonthly: [DateOnly: [String: AmountCount]] = [:]
        for row in monthlyCategories {
            guard let category = categoriesById[row.categoryId] else {
                throw FinancialReviewDataError.missingCategory(categoryId: row.categoryId)
            }
            let rootId = category.parentId ?? category.id
            var forMonth = rootMonthly[row.monthStart] ?? [:]
            var value = forMonth[rootId] ?? .zero
            value.amountMinor = try FinancialReviewArithmetic.add(value.amountMinor, row.amountMinor)
            value.count += row.count
            forMonth[rootId] = value
            rootMonthly[row.monthStart] = forMonth
        }
        return try buildStreak(period: period, ledgerRange: ledgerRange,
                               categoriesById: categoriesById, rootMonthly: rootMonthly)
    }

    private static func buildStreak(period: FinancialReviewPeriod,
                                    ledgerRange: FinancialReviewLedgerRange?,
                                    categoriesById: [String: CategoryRecord],
                                    rootMonthly: [DateOnly: [String: AmountCount]]) throws -> FinancialReviewStreakOutcome {
        if !period.isComplete { return .unavailable(.currentPeriodIncomplete) }
        guard let ledger = ledgerRange, ledger.earliest <= period.lookbackStart else {
            return .unavailable(.insufficientLedgerHistory)
        }
        let monthStarts = (0..<4).map { period.start.adding(months: -3 + $0).firstDayOfMonth }
        var candidates: [(FinancialReviewStreakAnalysis, UInt64)] = []
        let rootIds = Set(rootMonthly.values.flatMap { $0.keys }).sorted()
        for rootId in rootIds {
            guard let category = categoriesById[rootId] else { continue }
            let monthlyValues = monthStarts.map { rootMonthly[$0]?[rootId] ?? .zero }
            guard monthlyValues.allSatisfy({ $0.amountMinor > 0 && $0.count > 0 }) else { continue }
            let amounts = monthlyValues.map(\.amountMinor)
            let falling = zip(amounts, amounts.dropFirst()).allSatisfy { $0 > $1 }
            let rising = zip(amounts, amounts.dropFirst()).allSatisfy { $0 < $1 }
            guard falling || rising else { continue }
            let totalDelta = try FinancialReviewArithmetic.subtract(amounts.last!, amounts.first!)
            let months = zip(monthStarts, monthlyValues).map { monthStart, value in
                FinancialReviewStreakMonth(
                    month: monthStart,
                    amountMinor: value.amountMinor,
                    count: value.count,
                    billsQuery: FinancialReviewBillsQuery(
                        startDate: monthStart.firstDayOfMonth,
                        endDate: monthStart.lastDayOfMonth,
                        rootCategoryId: rootId
                    )
                )
            }
            let analysis = FinancialReviewStreakAnalysis(
                metric: .expenseStreak,
                category: category,
                direction: falling ? .decrease : .increase,
                consecutiveMonthCount: 4,
                changeCount: 3,
                months: months,
                totalDeltaMinor: totalDelta
            )
            candidates.append((analysis, totalDelta.magnitude))
        }

        guard let best = candidates.sorted(by: { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
            return lhs.0.category.id < rhs.0.category.id
        }).first else {
            return .unavailable(.noQualifyingCategory)
        }
        return .analysis(best.0)
    }

    private static func changeRate(current: Int64, previous: Int64,
                                   currentCount: Int, previousCount: Int) throws -> Decimal? {
        guard previous > 0, current > 0, currentCount > 0, previousCount > 0 else { return nil }
        let delta = try FinancialReviewArithmetic.subtract(current, previous)
        return FinancialReviewArithmetic.roundedPercent(numerator: delta, denominator: previous)
    }
}
