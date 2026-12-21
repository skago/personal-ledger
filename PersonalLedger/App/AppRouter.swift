import Foundation
import Observation

enum AppTab: Hashable {
    case bills
    case stats
    case entry
    case manage
}

enum BillsRoute: Hashable {
    case search(SearchFilter)
    case detail(String)
    case edit(String)
    /// P4.1.2 monthly review. Both entry points push the same view; the value
    /// only records which tab opened it.
    case financialReview(FinancialReviewEntry)
    case reviewBills(FinancialReviewBillsContext)
}

@MainActor
@Observable
final class AppRouter {
    var selectedTab: AppTab = .bills
    var billsPath: [BillsRoute] = []
    /// 图表 has its own stack so category / trend drilldowns can return to the
    /// exact chart context instead of jumping to the 明细 tab.
    var analyticsPath: [BillsRoute] = []
    /// The 我的 tab has its own stack so a review opened there returns to 我的
    /// and never pollutes the 明细 / 图表 stacks. It starts empty and is only
    /// appended to by 我的 navigation and the review's own drilldowns.
    var managePath: [ManageRoute] = []
    var entrySessionId = UUID()
    /// Tab to return to after finishing or cancelling the entry flow.
    var returnTab: AppTab = .bills
    /// P4.1.2 report-level amount hiding. Session-only (never persisted): it is
    /// shared by the review, related bills and detail/edit confirmation flow.
    var reviewAmountsHidden = false
    /// Accessibility focus to restore when a review sub-page pops back.
    var reviewReturnFocus: String?

    /// TabView selection binding entry point. The middle "记一笔" flow always
    /// restarts when entered from another tab, while a tap on a regular tab
    /// keeps that tab's navigation state.
    func selectTab(_ tab: AppTab) {
        if tab == .entry && selectedTab != .entry {
            returnTab = selectedTab
            entrySessionId = UUID()
        }
        selectedTab = tab
    }

    func openSearch(_ filter: SearchFilter) {
        selectedTab = .bills
        billsPath = [.search(filter)]
    }

    /// The "账单" metric on 我的 is a shortcut to the 明细 root, not a push.
    func openBillsRoot() {
        selectedTab = .bills
        billsPath.removeAll()
    }

    /// Pushes onto the visible tab's own NavigationStack. Used by detail/search
    /// subpages so a 图表 drilldown returns to 图表 and a 明细 drilldown returns
    /// to the search context it came from.
    func pushInCurrentTab(_ route: BillsRoute) {
        switch selectedTab {
        case .stats:
            analyticsPath.append(route)
        case .manage:
            managePath.append(.bills(route))
        default:
            billsPath.append(route)
        }
    }

    /// Push the monthly review from the currently visible tab. Only 统计 (main)
    /// and 我的 (secondary) have an entry; anything else falls back to 统计.
    func openFinancialReview() {
        let entry: FinancialReviewEntry = selectedTab == .manage ? .manage : .analytics
        if selectedTab == .manage {
            managePath.append(.financialReview(entry))
        } else {
            selectedTab = .stats
            analyticsPath.append(.financialReview(entry))
        }
    }

    /// Push the related-bills screen into the stack that actually contains the
    /// review. A value pushed into a different tab's path would be invisible,
    /// so this decision must follow `selectedTab`.
    func pushReviewBills(_ context: FinancialReviewBillsContext) {
        switch selectedTab {
        case .stats:
            analyticsPath.append(.reviewBills(context))
        case .manage:
            managePath.append(.reviewBills(context))
        default:
            billsPath.append(.reviewBills(context))
        }
    }

    func openNewEntry() {
        if selectedTab != .entry { returnTab = selectedTab }
        entrySessionId = UUID()
        selectedTab = .entry
    }

    /// Return to the tab from which the entry flow was started, preserving that
    /// tab's navigation stack (e.g. returning to an active search).
    func completeNewEntry() {
        entrySessionId = UUID()
        selectedTab = returnTab == .entry ? .bills : returnTab
    }

    func cancelNewEntry() {
        entrySessionId = UUID()
        selectedTab = returnTab == .entry ? .bills : returnTab
    }
}
