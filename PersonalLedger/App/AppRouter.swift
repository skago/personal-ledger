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
}

@MainActor
@Observable
final class AppRouter {
    var selectedTab: AppTab = .bills
    var billsPath: [BillsRoute] = []
    /// 图表 has its own stack so category / trend drilldowns can return to the
    /// exact chart context instead of jumping to the 明细 tab.
    var analyticsPath: [BillsRoute] = []
    var entrySessionId = UUID()
    /// Tab to return to after finishing or cancelling the entry flow.
    var returnTab: AppTab = .bills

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
        if selectedTab == .stats {
            analyticsPath.append(route)
        } else {
            billsPath.append(route)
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
