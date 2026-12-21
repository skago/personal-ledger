import Foundation

/// Which tab opened the monthly review. The entry value documents intent but
/// the visible NavigationStack (not this value) decides where Back returns.
enum FinancialReviewEntry: String, Hashable, Sendable {
    case analytics
    case manage
}

/// One selectable period inside the related-bills screen. The query object is
/// passed through unchanged from the report so the list, totals and counts use
/// exactly the same eligible-expense conditions as the review.
struct FinancialReviewBillsTab: Hashable, Sendable, Identifiable {
    enum Role: String, Hashable, Sendable {
        case current
        case previous
        case streak
    }

    let role: Role
    let query: FinancialReviewBillsQuery

    var monthStart: DateOnly { query.startDate.firstDayOfMonth }

    var id: String {
        role.rawValue + "|" + monthStart.string + "|" + (query.rootCategoryId ?? "all")
    }
}

/// The complete state for a related-bills screen. It is a Hashable route value
/// so a NavigationStack can preserve the period context across tab switches,
/// app backgrounding and the detail/edit pages that are pushed on top.
struct FinancialReviewBillsContext: Hashable, Sendable {
    let category: CategoryRecord
    let tabs: [FinancialReviewBillsTab]
    let initialTabID: String?
    let isStreak: Bool

    static func comparison(category: CategoryRecord,
                           current: FinancialReviewBillsQuery,
                           previous: FinancialReviewBillsQuery?,
                           initialRole: FinancialReviewBillsTab.Role = .current) -> Self {
        var tabs: [FinancialReviewBillsTab] = [
            FinancialReviewBillsTab(role: .current, query: current)
        ]
        if let previous {
            tabs.append(FinancialReviewBillsTab(role: .previous, query: previous))
        }
        let initial = tabs.first(where: { $0.role == initialRole })?.id ?? tabs.first?.id
        return Self(category: category, tabs: tabs, initialTabID: initial, isStreak: false)
    }

    static func streak(category: CategoryRecord,
                       months: [FinancialReviewStreakMonth],
                       initialMonth: DateOnly? = nil) -> Self {
        let tabs = months.map {
            FinancialReviewBillsTab(role: .streak, query: $0.billsQuery)
        }
        let initial = initialMonth.flatMap { month in
            tabs.first(where: { $0.monthStart == month.firstDayOfMonth })?.id
        } ?? tabs.last?.id ?? tabs.first?.id
        return Self(category: category, tabs: tabs, initialTabID: initial, isStreak: true)
    }
}
