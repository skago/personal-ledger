import Foundation
@testable import PersonalLedger

enum FinancialReviewTestSupport {
    static let asOf = DateOnly(string: "2026-12-21")!
    static let defaultLedgerEarliest = DateOnly(string: "2024-01-01")!
    static let defaultLedgerLatest = DateOnly(string: "2026-12-21")!

    static func date(_ value: String) -> DateOnly {
        guard let date = DateOnly(string: value) else { fatalError("invalid test date \(value)") }
        return date
    }

    static func category(_ id: String,
                         parentId: String? = nil,
                         type: TransactionType = .expense,
                         name: String? = nil,
                         sortOrder: Int = 0,
                         isActive: Bool = true) -> CategoryRecord {
        CategoryRecord(
            id: id,
            name: name ?? "p411-\(id)",
            type: type,
            parentId: parentId,
            icon: "tag.fill",
            color: "#5D8AA8",
            sortOrder: sortOrder,
            isActive: isActive,
            isSystem: false,
            createdAt: "2026-01-01T00:00:00.000Z",
            updatedAt: "2026-01-01T00:00:00.000Z",
            customIcon: nil
        )
    }

    static func totals(incomeMinor: Int64 = 0,
                       expenseMinor: Int64,
                       incomeCount: Int = 0,
                       expenseCount: Int,
                       unconvertedCount: Int = 0,
                       dayCount: Int? = nil) -> FinancialReviewTotals {
        let included = incomeCount + expenseCount
        let all = included + unconvertedCount
        let days = dayCount ?? (all > 0 ? 1 : 0)
        return FinancialReviewTotals(
            incomeMinor: incomeMinor,
            expenseMinor: expenseMinor,
            netMinor: incomeMinor - expenseMinor,
            allRecordCount: all,
            includedRecordCount: included,
            incomeCount: incomeCount,
            expenseCount: expenseCount,
            unconvertedCount: unconvertedCount,
            allRecordDayCount: days,
            includedRecordDayCount: included > 0 ? days : 0
        )
    }

    /// Builds a complete in-memory source for pure calculator tests. Values use
    /// root category IDs unless the caller supplies a custom category map.
    static func source(anchor: String = "2026-11-15",
                       asOf: String? = nil,
                       currentExpense: [String: Int64],
                       previousExpense: [String: Int64]? = [:],
                       currentIncome: Int64 = 0,
                       previousIncome: Int64 = 0,
                       currentUnconvertedCount: Int = 0,
                       previousUnconvertedCount: Int = 0,
                       ledgerEarliest: String? = "2024-01-01",
                       ledgerLatest: String? = "2026-12-21",
                       categories: [CategoryRecord]? = nil,
                       monthlyCategoryAggregates: [FinancialReviewMonthlyCategoryAggregate]? = nil,
                       largestExpense: LedgerTransaction? = nil,
                       currentCounts: [String: Int]? = nil,
                       previousCounts: [String: Int]? = nil,
                       currentUnconverted: [UnconvertedCurrencyBucket] = [],
                       previousUnconverted: [UnconvertedCurrencyBucket] = []) -> FinancialReviewSourceData {
        let period = FinancialReviewPeriod.month(anchor: date(anchor),
                                                 asOf: asOf.map(date) ?? Self.asOf)
        let currentExpenseCount = currentCounts?.values.reduce(0, +)
            ?? currentExpense.values.filter { $0 > 0 }.count
        let previousExpenseCount = previousCounts?.values.reduce(0, +)
            ?? (previousExpense ?? [:]).values.filter { $0 > 0 }.count
        let currentTotals = totals(
            incomeMinor: currentIncome,
            expenseMinor: currentExpense.values.reduce(0, +),
            incomeCount: currentIncome > 0 ? 1 : 0,
            expenseCount: currentExpenseCount,
            unconvertedCount: currentUnconvertedCount
        )
        let previousTotals: FinancialReviewTotals?
        if let previousExpense {
            previousTotals = totals(
                incomeMinor: previousIncome,
                expenseMinor: previousExpense.values.reduce(0, +),
                incomeCount: previousIncome > 0 ? 1 : 0,
                expenseCount: previousExpenseCount,
                unconvertedCount: previousUnconvertedCount
            )
        } else {
            previousTotals = nil
        }

        var ids = Set(currentExpense.keys)
        if let previousExpense { ids.formUnion(previousExpense.keys) }
        if let categories { ids.subtract(categories.map(\.id)) }
        var allCategories = categories ?? []
        for id in ids.sorted() {
            allCategories.append(category(id))
        }

        let monthly: [FinancialReviewMonthlyCategoryAggregate]
        if let monthlyCategoryAggregates {
            monthly = monthlyCategoryAggregates
        } else {
            var values: [FinancialReviewMonthlyCategoryAggregate] = []
            func appendMonth(_ monthStart: DateOnly, _ amounts: [String: Int64], _ counts: [String: Int]?) {
                for id in amounts.keys.sorted() {
                    let amount = amounts[id] ?? 0
                    guard amount > 0 || (counts?[id] ?? 0) > 0 else { continue }
                    let count = counts?[id] ?? (amount > 0 ? 1 : 0)
                    values.append(FinancialReviewMonthlyCategoryAggregate(
                        monthStart: monthStart, categoryId: id,
                        amountMinor: amount, count: count
                    ))
                }
            }
            appendMonth(period.start, currentExpense, currentCounts)
            if let previousExpense {
                appendMonth(period.previousStart, previousExpense, previousCounts)
            }
            monthly = values
        }

        let ledger: FinancialReviewLedgerRange?
        if let ledgerEarliest {
            ledger = FinancialReviewLedgerRange(
                earliest: date(ledgerEarliest),
                latest: ledgerLatest.map(date) ?? Self.defaultLedgerLatest
            )
        } else {
            ledger = nil
        }
        return FinancialReviewSourceData(
            period: period,
            baseCurrency: "CNY",
            ledgerRange: ledger,
            currentTotals: currentTotals,
            previousTotals: previousTotals,
            currentUnconverted: currentUnconverted,
            previousUnconverted: previousUnconverted,
            monthlyCategories: monthly,
            categories: allCategories,
            largestExpense: largestExpense
        )
    }

    static func report(anchor: String = "2026-11-15",
                       asOf: String? = nil,
                       currentExpense: [String: Int64],
                       previousExpense: [String: Int64]? = [:],
                       currentIncome: Int64 = 0,
                       previousIncome: Int64 = 0,
                       currentUnconvertedCount: Int = 0,
                       previousUnconvertedCount: Int = 0,
                       ledgerEarliest: String? = "2024-01-01",
                       ledgerLatest: String? = "2026-12-21",
                       categories: [CategoryRecord]? = nil,
                       monthlyCategoryAggregates: [FinancialReviewMonthlyCategoryAggregate]? = nil,
                       largestExpense: LedgerTransaction? = nil,
                       currentCounts: [String: Int]? = nil,
                       previousCounts: [String: Int]? = nil,
                       currentUnconverted: [UnconvertedCurrencyBucket] = [],
                       previousUnconverted: [UnconvertedCurrencyBucket] = []) throws -> FinancialReviewReport {
        try FinancialReviewCalculator.report(from: source(
            anchor: anchor, asOf: asOf,
            currentExpense: currentExpense, previousExpense: previousExpense,
            currentIncome: currentIncome, previousIncome: previousIncome,
            currentUnconvertedCount: currentUnconvertedCount,
            previousUnconvertedCount: previousUnconvertedCount,
            ledgerEarliest: ledgerEarliest, ledgerLatest: ledgerLatest,
            categories: categories,
            monthlyCategoryAggregates: monthlyCategoryAggregates,
            largestExpense: largestExpense,
            currentCounts: currentCounts, previousCounts: previousCounts,
            currentUnconverted: currentUnconverted,
            previousUnconverted: previousUnconverted
        ))
    }
}
