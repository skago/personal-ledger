import SwiftUI

/// P4.1.2-C related bills. A thin container around review-specific period tabs
/// (current / previous, or the four streak months). It reuses the existing
/// `FinancialReviewRepository.relatedBillsAsync` query and `TransactionRowView`,
/// and pushes the existing detail / edit pages so editing and deletion refresh
/// the same data the review report was built from.
struct FinancialReviewBillsView: View {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router

    let context: FinancialReviewBillsContext

    @State private var selectedTabID: String
    @State private var items: [TransactionDetails] = []
    @State private var totalCount = 0
    @State private var totalExpenseMinor: Int64 = 0
    @State private var hasMore = false
    @State private var isLoading = true
    @State private var isLoadingMore = false
    @State private var loadFailure: FinancialReviewLoadFailure?
    @State private var reloadToken = 0
    @State private var liveCategory: CategoryRecord?
    @State private var childNames: [String] = []
    @State private var pendingRevealDetailId: String?

    private let pageSize = 50

    init(context: FinancialReviewBillsContext) {
        self.context = context
        _selectedTabID = State(initialValue: context.initialTabID ?? context.tabs.first?.id ?? "")
    }

    private struct BillsLoadKey: Hashable {
        let tabID: String
        let query: FinancialReviewBillsQuery
        let dataVersion: Int
        let reloadToken: Int
    }

    private var loadKey: BillsLoadKey {
        BillsLoadKey(tabID: selectedTabID,
                     query: selectedTab?.query ?? FinancialReviewBillsQuery(
                        startDate: .today(), endDate: .today(), rootCategoryId: nil
                     ),
                     dataVersion: app.dataVersion, reloadToken: reloadToken)
    }

    private var selectedTab: FinancialReviewBillsTab? {
        context.tabs.first { $0.id == selectedTabID } ?? context.tabs.first
    }

    private var displayCategory: CategoryRecord {
        liveCategory ?? context.category
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                periodTabs
                if isLoading && items.isEmpty {
                    LoadingStateView(label: "正在读取相关账单…")
                } else if let loadFailure, items.isEmpty {
                    ErrorStateView(message: failureMessage(loadFailure)) {
                        self.loadFailure = nil
                        reloadToken &+= 1
                    }
                    .accessibilityIdentifier("review.bills.error")
                } else if items.isEmpty {
                    emptyState
                } else {
                    summary
                    billList
                }
                if isLoadingMore {
                    HStack {
                        Spacer()
                        ProgressView()
                        Spacer()
                    }
                    .padding(.vertical, 8)
                    .accessibilityIdentifier("review.bills.loadingMore")
                }
                footer
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Color(uiColor: .systemBackground))
        .navigationTitle("相关账单")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .task(id: loadKey) { await loadFirstPage() }
        .task(id: app.dataVersion) { await loadCategoryMetadata() }
        .onChange(of: selectedTabID) { _, _ in
            items = []
            totalCount = 0
            totalExpenseMinor = 0
            hasMore = false
            loadFailure = nil
            isLoading = true
        }
        .alert("显示账单金额？", isPresented: revealAlertBinding,
               presenting: pendingRevealDetailId) { id in
            Button("取消", role: .cancel) { pendingRevealDetailId = nil }
            Button("继续查看") {
                pendingRevealDetailId = nil
                // Explicit, user-confirmed reveal. Returning to the review then
                // uses the same visible state, so nothing is silently revealed.
                router.reviewAmountsHidden = false
                router.pushInCurrentTab(.detail(id))
            }
        } message: { _ in
            Text("当前已隐藏金额。继续查看这笔账单将显示金额，并切换为显示状态。")
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                router.reviewAmountsHidden.toggle()
            } label: {
                Image(systemName: router.reviewAmountsHidden ? "eye.slash" : "eye")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(router.reviewAmountsHidden ? "显示金额" : "隐藏金额")
            .accessibilityIdentifier("review.bills.privacy.toggle")
        }
    }

    private var revealAlertBinding: Binding<Bool> {
        Binding(get: { pendingRevealDetailId != nil },
                set: { if !$0 { pendingRevealDetailId = nil } })
    }

    // MARK: - Header / tabs

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                CategoryIcon(category: displayCategory, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text("相关账单 · 支出")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(displayCategory.displayName)
                        .font(.title2.weight(.bold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                        .accessibilityIdentifier("review.bills.categoryName")
                }
            }
            if !childNames.isEmpty {
                Text(L10n.localized("一级分类「\(displayCategory.displayName)」包含：\(childNames.joined(separator: L10n.localized("、")) )"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var periodTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(context.tabs.enumerated()), id: \.element.id) { index, tab in
                    let selected = tab.id == selectedTabID
                    Button {
                        selectedTabID = tab.id
                    } label: {
                        Text(tabTitle(tab))
                            .font(.subheadline.weight(selected ? .semibold : .regular))
                            .foregroundStyle(selected ? Color.accentColor : Color.primary)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(selected ? Color.accentColor.opacity(0.12)
                                                 : Color(uiColor: .secondarySystemBackground),
                                        in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("review.bills.tab.\(index)")
                }
            }
        }
    }

    private func tabTitle(_ tab: FinancialReviewBillsTab) -> String {
        let month = DateDisplay.monthTitle(tab.monthStart)
        switch tab.role {
        case .current:
            return L10n.localized("本期 · \(month)")
        case .previous:
            return L10n.localized("上期 · \(month)")
        case .streak:
            return month
        }
    }

    // MARK: - Summary / list

    private var summary: some View {
        let hidden = router.reviewAmountsHidden
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(AmountPrivacy.currency(totalExpenseMinor, hidden: hidden))
                    .font(.largeTitle.weight(.bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .accessibilityIdentifier("review.bills.totalAmount")
                Text(L10n.localized("\(totalCount) 笔"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("review.bills.totalCount")
                Spacer(minLength: 4)
            }
            Text("只显示与回顾一致的已换算支出；未换算账单不进入合计，也不在这个列表里。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(L10n.localized("已加载 \(items.count) / \(totalCount) 笔"))
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .accessibilityIdentifier("review.bills.loadedCount")
        }
        .accessibilityElement(children: .contain)
    }

    private var billList: some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, detail in
                Button {
                    open(detail)
                } label: {
                    TransactionRowView(detail: detail,
                                       amountHidden: router.reviewAmountsHidden)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("review.bills.row.\(detail.transaction.id)")
                if index < items.count - 1 {
                    Divider()
                }
            }
            if hasMore {
                paginationSentinel
            }
        }
    }

    private var paginationSentinel: some View {
        HStack {
            Spacer()
            if isLoadingMore {
                ProgressView()
            } else {
                ProgressView()
                    .onAppear {
                        Task { await loadMore() }
                    }
            }
            Spacer()
        }
        .padding(.vertical, 14)
        .accessibilityIdentifier("review.bills.pagination")
    }

    private var emptyState: some View {
        EmptyStateView(
            icon: "doc.text.magnifyingglass",
            title: "这个期间没有符合条件的账单",
            message: "可以切换其他月份，或返回月度回顾。"
        )
        .accessibilityIdentifier("review.bills.empty")
    }

    private var footer: some View {
        Text("仅统计已换算的支出；分类与金额来自本次相关账单查询，与月度回顾使用相同口径。")
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 6)
    }

    // MARK: - Loading

    @MainActor
    private func loadFirstPage() async {
        guard let tab = selectedTab else {
            isLoading = false
            loadFailure = .generic
            return
        }
        let key = loadKey
        let query = tab.query
        isLoading = true
        do {
            let page = try await FinancialReviewRepository(manager: app.manager)
                .relatedBillsAsync(query, limit: pageSize, offset: 0)
            guard !Task.isCancelled, loadKey == key else { return }
            items = page.items
            totalCount = page.totalCount
            totalExpenseMinor = page.totalExpenseMinor
            hasMore = page.hasMore
            loadFailure = nil
            isLoading = false
        } catch {
            guard !Task.isCancelled, loadKey == key else { return }
            items = []
            totalCount = 0
            totalExpenseMinor = 0
            hasMore = false
            loadFailure = FinancialReviewLoadFailure(error: error)
            isLoading = false
        }
    }

    @MainActor
    private func loadMore() async {
        guard hasMore, !isLoadingMore, !isLoading, let tab = selectedTab else { return }
        let query = tab.query
        let expectedTotalCount = totalCount
        let expectedExpenseMinor = totalExpenseMinor
        let requestedVersion = app.dataVersion
        let offset = items.count
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let page = try await FinancialReviewRepository(manager: app.manager)
                .relatedBillsAsync(query, limit: pageSize, offset: offset)
            guard !Task.isCancelled,
                  selectedTab?.query == query,
                  app.dataVersion == requestedVersion else { return }
            if page.totalCount == expectedTotalCount,
               page.totalExpenseMinor == expectedExpenseMinor {
                let existing = Set(items.map(\.id))
                items.append(contentsOf: page.items.filter { !existing.contains($0.id) })
                hasMore = page.hasMore
            } else {
                // Data changed between pages: never mix two snapshots. Start
                // over from the first page using the same query.
                items = []
                hasMore = false
                await loadFirstPage()
            }
        } catch {
            guard !Task.isCancelled, selectedTab?.query == query else { return }
            app.showToast("加载更多失败，请稍后重试。")
        }
    }

    @MainActor
    private func loadCategoryMetadata() async {
        guard let categories = try? await app.categories.fetchAllAsync(),
              !Task.isCancelled else { return }
        if let match = categories.first(where: { $0.id == context.category.id }) {
            liveCategory = match
        }
        childNames = categories
            .filter { $0.parentId == context.category.id }
            .map(\.displayName)
            .sorted()
    }

    private func open(_ detail: TransactionDetails) {
        let id = detail.transaction.id
        if router.reviewAmountsHidden {
            pendingRevealDetailId = id
        } else {
            router.pushInCurrentTab(.detail(id))
        }
    }

    private func failureMessage(_ failure: FinancialReviewLoadFailure) -> String {
        switch failure {
        case .currencySnapshotMismatch:
            return L10n.localized("基准币种数据不一致，暂时无法列出相关账单。")
        case .generic:
            return L10n.localized("暂时无法读取相关账单，请稍后重试。")
        }
    }
}
