import Foundation
import GRDB

/// Monthly, read-only data engine for the P4.1 financial review. All queries
/// for one report run inside one `DatabaseManager.read`, so every reported
/// fact, comparison and bill query derives from the same SQLite snapshot.
///
/// There is intentionally no cache in this type: one report is cheap enough for
/// the observed 50k fixture and a stateless repository cannot retain stale
/// rows across dataVersion, asOf, base currency or database replacement.
struct FinancialReviewRepository {
    let manager: DatabaseManager

    private static let eligibleSQL = "COALESCE(t.conversion_status, 'converted') <> 'unconverted'"

    func report(anchor: DateOnly, asOf: DateOnly = .today()) throws -> FinancialReviewReport {
        try manager.read { db in
            try Self.loadReport(db, anchor: anchor, asOf: asOf)
        }
    }

    func reportAsync(anchor: DateOnly, asOf: DateOnly = .today()) async throws -> FinancialReviewReport {
#if DEBUG
        try await FinancialReviewFaultInjection.delayReportIfNeeded()
        if FinancialReviewFaultInjection.consumeReportFailure() {
            throw NSError(domain: "P413ReviewFaultInjection", code: 1)
        }
        let traceStart = CFAbsoluteTimeGetCurrent()
#endif
        let result = try await manager.read { db in
            try Self.loadReport(db, anchor: anchor, asOf: asOf)
        }
#if DEBUG
        FinancialReviewTimingRecorder.record(
            "report-async-total",
            milliseconds: (CFAbsoluteTimeGetCurrent() - traceStart) * 1000
        )
#endif
        return result
    }

    /// Lightweight standalone streak read for a refresh action. It uses the
    /// same ledger / cutoff rules as `report` and only loads the four-month
    /// lookback and categories instead of the complete monthly report.
    func streakInsight(anchor: DateOnly, asOf: DateOnly = .today()) throws -> FinancialReviewStreakOutcome {
        try manager.read { db in
            try Self.loadStreakOutcome(db, anchor: anchor, asOf: asOf)
        }
    }

    func streakInsightAsync(anchor: DateOnly, asOf: DateOnly = .today()) async throws -> FinancialReviewStreakOutcome {
        try await manager.read { db in
            try Self.loadStreakOutcome(db, anchor: anchor, asOf: asOf)
        }
    }

    /// The caller-facing bill page for a review category / month. The query's
    /// filter is expressed with the existing `SearchFilter` vocabulary, but the
    /// data path is eligible-expense only and never uses the legacy search
    /// page's `totalCount` (which includes unconverted rows).
    func relatedBills(_ query: FinancialReviewBillsQuery,
                      limit: Int = 50, offset: Int = 0) throws -> FinancialReviewBillPage {
        let page = try TransactionRepository(manager: manager)
            .searchEligible(filter: query.searchFilter, limit: limit, offset: offset)
        return FinancialReviewBillPage(
            query: query,
            items: page.items,
            totalCount: page.totalCount,
            totalExpenseMinor: page.expenseMinor,
            hasMore: page.hasMore,
            offset: max(0, offset)
        )
    }

    func relatedBillsAsync(_ query: FinancialReviewBillsQuery,
                           limit: Int = 50, offset: Int = 0) async throws -> FinancialReviewBillPage {
#if DEBUG
        try await FinancialReviewFaultInjection.delayRelatedBillsIfNeeded()
        if FinancialReviewFaultInjection.consumeRelatedBillsFailure(offset: offset) {
            throw NSError(domain: "P413ReviewFaultInjection", code: 2)
        }
        let traceStart = CFAbsoluteTimeGetCurrent()
#endif
        let page = try await TransactionRepository(manager: manager)
            .searchEligibleAsync(filter: query.searchFilter, limit: limit, offset: offset)
#if DEBUG
        FinancialReviewTimingRecorder.record(
            "related-bills-query",
            milliseconds: (CFAbsoluteTimeGetCurrent() - traceStart) * 1000
        )
#endif
        return FinancialReviewBillPage(
            query: query,
            items: page.items,
            totalCount: page.totalCount,
            totalExpenseMinor: page.expenseMinor,
            hasMore: page.hasMore,
            offset: max(0, offset)
        )
    }

    // MARK: - Read transaction

    /// Testable single-read entry point. It is internal so database integration
    /// tests (and query-count instrumentation) can wrap it in their own read.
    static func loadReport(_ db: Database, anchor: DateOnly, asOf: DateOnly) throws -> FinancialReviewReport {
#if DEBUG
        let queryTraceStart = CFAbsoluteTimeGetCurrent()
#endif
        let settings = try AppSettingsRecord.fetchOne(db, key: 1)
        let baseCurrency = CurrencyCatalog.normalizedCode(settings?.currency)
        let ledger = try loadLedgerSummary(db: db, baseCurrency: baseCurrency)
        if ledger.currencyMismatchCount > 0 {
            throw FinancialReviewDataError.currencySnapshotMismatch(
                affectedTransactionCount: ledger.currencyMismatchCount
            )
        }

        let period = FinancialReviewPeriod.month(anchor: anchor, asOf: asOf)
        let categories = try CategoryRecord.fetchAll(db)
        let currentTotals = try loadPeriodTotals(db: db, range: period.currentRange)

        // Do not query a previous period until every gate that could make the
        // comparison invalid is known. This avoids reading irrelevant data for
        // an incomplete current month and keeps the 4-month lookback out of
        // reduced current-state reports.
        var previousTotals: FinancialReviewTotals?
        var previousUnconverted: [UnconvertedCurrencyBucket] = []
        if period.isComplete,
           currentTotals.includedRecordCount > 0,
           let ledgerRange = ledger.range,
           ledgerRange.earliest <= period.previousStart {
            previousTotals = try loadPeriodTotals(db: db, range: period.previousRange)
            // Load the previous unconverted groups even when there are no
            // eligible previous rows. Otherwise an all-unconverted previous
            // month would be indistinguishable from "no previous bills".
            previousUnconverted = try loadUnconverted(db: db, range: period.previousRange)
        }

        let categoryLookbackStart = period.isComplete ? period.lookbackStart : period.start
        let monthlyCategories = try loadMonthlyCategories(
            db: db,
            start: categoryLookbackStart,
            end: period.effectiveEnd
        )
        let currentUnconverted = try loadUnconverted(db: db, range: period.currentRange)
        let largestExpense = try loadLargestExpense(db: db, range: period.currentRange)

        let source = FinancialReviewSourceData(
            period: period,
            baseCurrency: baseCurrency,
            ledgerRange: ledger.range,
            currentTotals: currentTotals,
            previousTotals: previousTotals,
            currentUnconverted: currentUnconverted,
            previousUnconverted: previousUnconverted,
            monthlyCategories: monthlyCategories,
            categories: categories,
            largestExpense: largestExpense
        )
#if DEBUG
        FinancialReviewTimingRecorder.record(
            "report-db-query",
            milliseconds: (CFAbsoluteTimeGetCurrent() - queryTraceStart) * 1000
        )
#endif
        return try FinancialReviewCalculator.report(from: source)
    }

    static func loadStreakOutcome(_ db: Database, anchor: DateOnly, asOf: DateOnly) throws -> FinancialReviewStreakOutcome {
        let settings = try AppSettingsRecord.fetchOne(db, key: 1)
        let baseCurrency = CurrencyCatalog.normalizedCode(settings?.currency)
        let ledger = try loadLedgerSummary(db: db, baseCurrency: baseCurrency)
        if ledger.currencyMismatchCount > 0 {
            throw FinancialReviewDataError.currencySnapshotMismatch(
                affectedTransactionCount: ledger.currencyMismatchCount
            )
        }
        let period = FinancialReviewPeriod.month(anchor: anchor, asOf: asOf)
        if !period.isComplete { return .unavailable(.currentPeriodIncomplete) }
        guard let ledgerRange = ledger.range, ledgerRange.earliest <= period.lookbackStart else {
            return .unavailable(.insufficientLedgerHistory)
        }
        let categories = try CategoryRecord.fetchAll(db)
        let monthlyCategories = try loadMonthlyCategories(
            db: db, start: period.lookbackStart, end: period.effectiveEnd
        )
        return try FinancialReviewCalculator.streakOutcome(
            period: period, ledgerRange: ledgerRange,
            monthlyCategories: monthlyCategories, categories: categories
        )
    }

    // MARK: - SQL

    private struct LedgerSummary {
        let range: FinancialReviewLedgerRange?
        let currencyMismatchCount: Int
    }

    private static func loadLedgerSummary(db: Database, baseCurrency: String) throws -> LedgerSummary {
        let row = try Row.fetchOne(
            db,
            sql: """
                SELECT MIN(t.transaction_date) AS earliest,
                       MAX(t.transaction_date) AS latest,
                       COALESCE(SUM(CASE WHEN \(eligibleSQL) AND (
                           UPPER(COALESCE(t.base_currency, '')) <> ?
                           OR (t.base_amount_minor IS NULL AND UPPER(COALESCE(t.original_currency, ?)) <> ?)
                       ) THEN 1 ELSE 0 END), 0) AS mismatch_count
                FROM transactions t
                """,
            arguments: [baseCurrency, baseCurrency, baseCurrency]
        )
        let mismatch = row?["mismatch_count"] as Int? ?? 0
        guard let first = row?["earliest"] as String?,
              let last = row?["latest"] as String?,
              let earliest = DateOnly(string: first),
              let latest = DateOnly(string: last) else {
            return LedgerSummary(range: nil, currencyMismatchCount: mismatch)
        }
        return LedgerSummary(
            range: FinancialReviewLedgerRange(earliest: earliest, latest: latest),
            currencyMismatchCount: mismatch
        )
    }

    private static func loadPeriodTotals(db: Database,
                                         range: FinancialReviewDateRange) throws -> FinancialReviewTotals {
        guard range.isValid else { return .zero }
        let converted = TransactionRepository.convertedBaseSQL
        let row = try Row.fetchOne(
            db,
            sql: """
                SELECT COUNT(*) AS all_record_count,
                       COALESCE(SUM(CASE WHEN t.type = 'income' AND \(eligibleSQL) THEN 1 ELSE 0 END), 0) AS income_count,
                       COALESCE(SUM(CASE WHEN t.type = 'expense' AND \(eligibleSQL) THEN 1 ELSE 0 END), 0) AS expense_count,
                       COALESCE(SUM(CASE WHEN \(eligibleSQL) THEN 1 ELSE 0 END), 0) AS included_record_count,
                       COALESCE(SUM(CASE WHEN NOT (\(eligibleSQL)) THEN 1 ELSE 0 END), 0) AS unconverted_count,
                       COALESCE(SUM(CASE WHEN t.type = 'income' THEN \(converted) ELSE 0 END), 0) AS income_minor,
                       COALESCE(SUM(CASE WHEN t.type = 'expense' THEN \(converted) ELSE 0 END), 0) AS expense_minor,
                       COUNT(DISTINCT t.transaction_date) AS all_record_day_count,
                       COUNT(DISTINCT CASE WHEN \(eligibleSQL) THEN t.transaction_date END) AS included_record_day_count
                FROM transactions t
                WHERE t.transaction_date >= ? AND t.transaction_date <= ?
                """,
            arguments: [range.start.string, range.end.string]
        )
        let income = row?["income_minor"] as Int64? ?? 0
        let expense = row?["expense_minor"] as Int64? ?? 0
        let net = try FinancialReviewArithmetic.subtract(income, expense)
        return FinancialReviewTotals(
            incomeMinor: income,
            expenseMinor: expense,
            netMinor: net,
            allRecordCount: row?["all_record_count"] as Int? ?? 0,
            includedRecordCount: row?["included_record_count"] as Int? ?? 0,
            incomeCount: row?["income_count"] as Int? ?? 0,
            expenseCount: row?["expense_count"] as Int? ?? 0,
            unconvertedCount: row?["unconverted_count"] as Int? ?? 0,
            allRecordDayCount: row?["all_record_day_count"] as Int? ?? 0,
            includedRecordDayCount: row?["included_record_day_count"] as Int? ?? 0
        )
    }

    private static func loadMonthlyCategories(db: Database,
                                              start: DateOnly,
                                              end: DateOnly) throws -> [FinancialReviewMonthlyCategoryAggregate] {
        guard start <= end else { return [] }
        let rows = try Row.fetchAll(
            db,
            sql: """
                SELECT substr(t.transaction_date, 1, 7) AS month_key,
                       t.category_id AS category_id,
                       COUNT(*) AS count,
                       COALESCE(SUM(COALESCE(t.base_amount_minor, t.amount_minor)), 0) AS amount_minor
                FROM transactions t
                WHERE t.transaction_date >= ? AND t.transaction_date <= ?
                  AND t.type = 'expense'
                  AND \(eligibleSQL)
                GROUP BY month_key, t.category_id
                ORDER BY month_key, t.category_id
                """,
            arguments: [start.string, end.string]
        )
        var result: [FinancialReviewMonthlyCategoryAggregate] = []
        for row in rows {
            let monthKey = row["month_key"] as String? ?? ""
            guard let monthStart = DateOnly(string: monthKey + "-01") else {
                throw FinancialReviewDataError.invalidMonthBucket(monthKey: monthKey)
            }
            result.append(FinancialReviewMonthlyCategoryAggregate(
                monthStart: monthStart,
                categoryId: row["category_id"] as String? ?? "",
                amountMinor: row["amount_minor"] as Int64? ?? 0,
                count: row["count"] as Int? ?? 0
            ))
        }
        return result
    }

    private static func loadUnconverted(db: Database,
                                        range: FinancialReviewDateRange) throws -> [UnconvertedCurrencyBucket] {
        guard range.isValid else { return [] }
        return try TransactionRepository.unconvertedBuckets(
            db: db,
            whereSQL: "t.transaction_date >= ? AND t.transaction_date <= ?",
            arguments: [range.start.string, range.end.string]
        )
    }

    private static func loadLargestExpense(db: Database, range: FinancialReviewDateRange) throws -> LedgerTransaction? {
        guard range.isValid else { return nil }
        return try LedgerTransaction.fetchOne(
            db,
            sql: """
                SELECT t.* FROM transactions t
                WHERE t.transaction_date >= ? AND t.transaction_date <= ?
                  AND t.type = 'expense'
                  AND \(eligibleSQL)
                ORDER BY COALESCE(t.base_amount_minor, t.amount_minor) DESC,
                         t.transaction_date ASC, t.id ASC
                LIMIT 1
                """,
            arguments: [range.start.string, range.end.string]
        )
    }
}
