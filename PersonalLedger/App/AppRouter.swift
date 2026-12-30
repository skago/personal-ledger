import Foundation
import Observation

enum AppTab: Hashable {
    case bills
    case stats
    case manage
}

enum BillsRoute: Hashable {
    case search(SearchFilter)
    case detail(String)
    case edit(String)

}

/// Optional prefilled values passed when duplicating an existing bill via
/// "再记一笔" so Quick Entry opens ready to save today with one tap.
struct EntryPrefill: Equatable {
    let type: TransactionType
    let amountMinor: Int64
    let categoryId: String?
    let tagIds: Set<String>
    let merchant: String
    let note: String
    let originalCurrency: String
    let exchangeRate: String?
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
    /// Full-screen presentation state for the immersive Quick Entry flow.
    var isPresentingEntry = false
    var entrySessionId = UUID()
    var entryPrefill: EntryPrefill?
    /// Tab to return to after finishing or cancelling the entry flow.
    var returnTab: AppTab = .bills

    /// True when the Quick Entry action should stay available:
    /// on every tab root and inside Search (so users can record while browsing),
    /// hidden inside detail, editor, review, and settings subpages.
    var showsQuickEntry: Bool {
        switch selectedTab {
        case .bills:
            if billsPath.isEmpty { return true }
            if case .search = billsPath.last { return true }
            return false
        case .stats:
            return analyticsPath.isEmpty
        case .manage:
            return managePath.isEmpty
        }
    }

    func selectTab(_ tab: AppTab) {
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

    func openNewEntry() {
        returnTab = selectedTab
        entryPrefill = nil
        entrySessionId = UUID()
        isPresentingEntry = true
    }

    func openRepeatEntry(from detail: TransactionDetails) {
        returnTab = selectedTab
        entryPrefill = EntryPrefill(
            type: detail.transaction.type,
            amountMinor: detail.transaction.amountMinor,
            categoryId: detail.category.isSystem ? nil : detail.category.id,
            tagIds: Set(detail.tags.map(\.id)),
            merchant: detail.transaction.merchant ?? "",
            note: detail.transaction.note ?? "",
            originalCurrency: detail.transaction.effectiveOriginalCurrency,
            exchangeRate: detail.transaction.exchangeRate
        )
        entrySessionId = UUID()
        isPresentingEntry = true
    }

    /// Return to the tab from which the entry flow was started, preserving that
    /// tab's navigation stack (e.g. returning to an active search).
    func completeNewEntry() {
        isPresentingEntry = false
        entryPrefill = nil
        entrySessionId = UUID()
        selectedTab = returnTab
    }

    func cancelNewEntry() {
        isPresentingEntry = false
        entryPrefill = nil
        entrySessionId = UUID()
        selectedTab = returnTab
    }
}
