import Foundation

/// A closed calendar range. P4.1.1 reports are monthly, but the range type is
/// shared by current / previous periods and streak-month bill queries.
struct FinancialReviewDateRange: Equatable, Hashable, Sendable {
    let start: DateOnly
    let end: DateOnly

    var isValid: Bool { start <= end }
}

extension FinancialReviewPeriod {
    /// First day of the natural month containing `date`.
    static func monthStart(containing date: DateOnly) -> DateOnly {
        date.firstDayOfMonth
    }

    /// The most recent natural month that has fully ended. Because the current
    /// month is always open until the next month starts, this is simply the
    /// month before the one containing `asOf`.
    static func latestCompleteMonth(asOf date: DateOnly) -> DateOnly {
        date.firstDayOfMonth.adding(months: -1)
    }
}

/// The calendar context of one monthly review. `asOf` is the data cutoff; an
/// incomplete month reports only `start ... effectiveEnd` and never compares.
struct FinancialReviewPeriod: Equatable, Sendable {
    let anchor: DateOnly
    let start: DateOnly
    let end: DateOnly
    let effectiveEnd: DateOnly
    let asOf: DateOnly
    let isComplete: Bool
    let previousStart: DateOnly
    let previousEnd: DateOnly

    static func month(anchor: DateOnly, asOf: DateOnly) -> FinancialReviewPeriod {
        let start = anchor.firstDayOfMonth
        let end = start.lastDayOfMonth
        let previousStart = start.adding(months: -1).firstDayOfMonth
        let previousEnd = start.adding(days: -1)
        return FinancialReviewPeriod(
            anchor: start,
            start: start,
            end: end,
            effectiveEnd: min(end, asOf),
            asOf: asOf,
            isComplete: asOf > end,
            previousStart: previousStart,
            previousEnd: previousEnd
        )
    }

    var currentRange: FinancialReviewDateRange {
        FinancialReviewDateRange(start: start, end: effectiveEnd)
    }

    var previousRange: FinancialReviewDateRange {
        FinancialReviewDateRange(start: previousStart, end: previousEnd)
    }

    /// First month of the fixed four-month lookback used by a streak insight.
    var lookbackStart: DateOnly {
        start.adding(months: -3).firstDayOfMonth
    }
}

struct FinancialReviewLedgerRange: Equatable, Sendable {
    let earliest: DateOnly
    let latest: DateOnly
}

/// Fact totals for one closed review window. Counts deliberately use distinct
/// names so the query layer cannot confuse "all", "included" and "expense".
struct FinancialReviewTotals: Equatable, Sendable {
    let incomeMinor: Int64
    let expenseMinor: Int64
    let netMinor: Int64
    let allRecordCount: Int
    let includedRecordCount: Int
    let incomeCount: Int
    let expenseCount: Int
    let unconvertedCount: Int
    let allRecordDayCount: Int
    let includedRecordDayCount: Int

    static let zero = FinancialReviewTotals(
        incomeMinor: 0, expenseMinor: 0, netMinor: 0,
        allRecordCount: 0, includedRecordCount: 0,
        incomeCount: 0, expenseCount: 0, unconvertedCount: 0,
        allRecordDayCount: 0, includedRecordDayCount: 0
    )
}

enum FinancialReviewComparisonUnavailableReason: String, Equatable, Sendable {
    case currentPeriodIncomplete
    case noCurrentEligibleRecords
    case noPreviousEligibleRecords
    /// The previous period contains bills, but every one of them is missing a
    /// conversion snapshot. This is deliberately distinct from "no previous
    /// bills": the ledger has history, just no eligible base-currency figure.
    case previousPeriodUnconvertedOnly
    case insufficientLedgerHistory
}

/// Previous-period facts are present only when the comparison gate is open.
/// Rates are percentages (2.8 means 2.8%), rounded once to one decimal place by
/// the pure calculator; raw integer deltas remain the primary facts.
struct FinancialReviewComparison: Equatable, Sendable {
    let previousTotals: FinancialReviewTotals
    let previousUnconverted: [UnconvertedCurrencyBucket]
    let incomeDeltaMinor: Int64
    let expenseDeltaMinor: Int64
    let netDeltaMinor: Int64
    let incomeCountDelta: Int
    let expenseCountDelta: Int
    let incomeChangeRate: Decimal?
    let expenseChangeRate: Decimal?
}

enum FinancialReviewReportState: String, Equatable, Sendable {
    case emptyLedger
    case noRecordsInPeriod
    case unconvertedOnly
    case singleRecord
    case ready
}

enum FinancialReviewMetricKind: String, Equatable, Sendable {
    case expenseChange = "expense_change"
    case expenseStreak = "expense_streak"
}

enum FinancialReviewChangeKind: String, Equatable, Sendable {
    case increase
    case decrease
    case structureChange
    case noChange
}

enum FinancialReviewStreakDirection: String, Equatable, Sendable {
    case increase
    case decrease
}

struct FinancialReviewLargestExpense: Equatable, Sendable {
    let transactionId: String
    let transactionDate: DateOnly
    let rootCategoryId: String
    let categoryId: String
    let baseAmountMinor: Int64
    let originalAmountMinor: Int64
    let originalCurrency: String
}

/// A declarative, reusable condition for P4.1.2's related-bills screen. The
/// repository treats it as eligible expenses only; it never calls the legacy
/// `SearchFilter` totalCount as the report count.
struct FinancialReviewBillsQuery: Equatable, Hashable, Sendable {
    let startDate: DateOnly
    let endDate: DateOnly
    let rootCategoryId: String?
    let sort: SearchSort

    init(startDate: DateOnly, endDate: DateOnly, rootCategoryId: String?,
         sort: SearchSort = .dateDesc) {
        self.startDate = startDate
        self.endDate = endDate
        self.rootCategoryId = rootCategoryId
        self.sort = sort
    }

    /// Adapter for the existing search/filter stack. The review repository
    /// separately restricts the query to eligible rows.
    var searchFilter: SearchFilter {
        var filter = SearchFilter(type: .expense, startDate: startDate,
                                  endDate: endDate, sort: sort)
        if let rootCategoryId {
            filter.categoryIds = [rootCategoryId]
        }
        return filter
    }
}

struct FinancialReviewBillPage: Equatable, Sendable {
    let query: FinancialReviewBillsQuery
    let items: [TransactionDetails]
    let totalCount: Int
    let totalExpenseMinor: Int64
    let hasMore: Bool
    let offset: Int
}

/// A root-category (or child) aggregation. `previous*` and `delta*` are nil
/// when the comparison gate is closed. The root includes direct transactions
/// assigned to the root as well as all descendants; no transaction is counted
/// twice in that root total.
struct FinancialReviewCategorySummary: Identifiable, Equatable, Sendable {
    let category: CategoryRecord
    let currentAmountMinor: Int64
    let currentCount: Int
    let currentShare: Decimal?
    let previousAmountMinor: Int64?
    let previousCount: Int?
    let previousShare: Decimal?
    let deltaMinor: Int64?
    let changeRate: Decimal?
    let children: [FinancialReviewCategorySummary]
    let currentBillsQuery: FinancialReviewBillsQuery
    let previousBillsQuery: FinancialReviewBillsQuery?

    var id: String { category.id }
}

/// Compact category view used inside change insights. It intentionally carries
/// raw amounts, counts, percentages and the query conditions needed to reopen
/// the exact current / previous bills for that category.
struct FinancialReviewCategoryChange: Identifiable, Equatable, Sendable {
    let category: CategoryRecord
    let currentAmountMinor: Int64
    let previousAmountMinor: Int64
    let deltaMinor: Int64
    let changeRate: Decimal?
    let currentCount: Int
    let previousCount: Int
    let currentBillsQuery: FinancialReviewBillsQuery
    let previousBillsQuery: FinancialReviewBillsQuery

    var id: String { category.id }
}

struct FinancialReviewChangeAnalysis: Equatable, Sendable {
    let metric: FinancialReviewMetricKind
    let kind: FinancialReviewChangeKind
    let currentExpenseMinor: Int64
    let previousExpenseMinor: Int64
    let deltaMinor: Int64
    let changeRate: Decimal?
    /// The denominator is present only when `changeRate` was allowed.
    let changeRateDenominatorMinor: Int64?
    let leadingChanges: [FinancialReviewCategoryChange]
    let offsettingChanges: [FinancialReviewCategoryChange]
    let otherNetDeltaMinor: Int64
    let changedCategories: [FinancialReviewCategoryChange]
    let currentRange: FinancialReviewDateRange
    let previousRange: FinancialReviewDateRange
}

enum FinancialReviewChangeUnavailableReason: Equatable, Sendable {
    case comparisonUnavailable(FinancialReviewComparisonUnavailableReason)
    case noCurrentEligibleExpenseRecords
}

enum FinancialReviewChangeInsight: Equatable, Sendable {
    case analysis(FinancialReviewChangeAnalysis)
    case unavailable(FinancialReviewChangeUnavailableReason)
}

struct FinancialReviewStreakMonth: Equatable, Sendable {
    let month: DateOnly
    let amountMinor: Int64
    let count: Int
    let billsQuery: FinancialReviewBillsQuery
}

struct FinancialReviewStreakAnalysis: Equatable, Sendable {
    let metric: FinancialReviewMetricKind
    let category: CategoryRecord
    let direction: FinancialReviewStreakDirection
    /// Four consecutive complete natural months (the first version requires
    /// exactly four: m−3 … m). This is not the same as `changeCount`.
    let consecutiveMonthCount: Int
    /// Three strict month-over-month changes for four months.
    let changeCount: Int
    let months: [FinancialReviewStreakMonth]
    let totalDeltaMinor: Int64
}

enum FinancialReviewStreakUnavailableReason: String, Equatable, Sendable {
    case currentPeriodIncomplete
    case insufficientLedgerHistory
    case noQualifyingCategory
}

enum FinancialReviewStreakOutcome: Equatable, Sendable {
    case analysis(FinancialReviewStreakAnalysis)
    case unavailable(FinancialReviewStreakUnavailableReason)
}

/// A view refresh identity for P4.1.2. It is deliberately not a cache key for a
/// persistent store: the repository is stateless and re-reads SQLite. Using
/// this value as `.task(id:)` discards stale asynchronous results when the
/// ledger, month, day or base currency changes.
struct FinancialReviewRefreshKey: Hashable, Sendable {
    let anchor: DateOnly
    let asOf: DateOnly
    let baseCurrency: String
    let dataVersion: Int
}

/// Complete monthly, read-only result. Monetary facts stay integer-minor
/// values; percentages are optional Decimals. No user-facing sentence is
/// assembled here so later SwiftUI / localization layers own all copy.
struct FinancialReviewReport: Equatable, Sendable {
    let period: FinancialReviewPeriod
    let baseCurrency: String
    let state: FinancialReviewReportState
    let totals: FinancialReviewTotals
    let comparison: FinancialReviewComparison?
    let comparisonUnavailableReason: FinancialReviewComparisonUnavailableReason?
    let categories: [FinancialReviewCategorySummary]
    let changeInsight: FinancialReviewChangeInsight
    let streakInsight: FinancialReviewStreakOutcome
    let unconverted: [UnconvertedCurrencyBucket]
    /// Previous-period unconverted buckets survive even when the comparison
    /// gate is closed, so the UI can explain "all previous bills are
    /// unconverted" instead of claiming there were no bills.
    let previousUnconverted: [UnconvertedCurrencyBucket]
    let largestExpense: FinancialReviewLargestExpense?
    let ledgerRange: FinancialReviewLedgerRange?

    var isPeriodComplete: Bool { period.isComplete }

    var hasOnlyIncome: Bool {
        totals.includedRecordCount > 0 && totals.expenseCount == 0
    }

    var hasOnlyExpense: Bool {
        totals.includedRecordCount > 0 && totals.incomeCount == 0
    }

    var hasPartialUnconverted: Bool {
        totals.includedRecordCount > 0 && totals.unconvertedCount > 0
    }

    var hasComparison: Bool { comparison != nil }
}

/// Typed failures for the read-only review engine. The repository deliberately
/// does not compose user-facing copy; SwiftUI/localization maps these cases.
enum FinancialReviewDataError: Error, Equatable, Sendable {
    case amountOverflow
    case currencySnapshotMismatch(affectedTransactionCount: Int)
    case missingCategory(categoryId: String)
    case categoryTotalMismatch(currentExpenseMinor: Int64, categoryExpenseMinor: Int64)
    case categoryCountMismatch(currentExpenseCount: Int, categoryExpenseCount: Int)
    case previousCategoryTotalMismatch(previousExpenseMinor: Int64, categoryExpenseMinor: Int64)
    case previousCategoryCountMismatch(previousExpenseCount: Int, categoryExpenseCount: Int)
    case invalidTransactionDate(transactionId: String)
    case invalidMonthBucket(monthKey: String)
}
