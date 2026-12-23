import SwiftUI

/// P4.1.2-C related bills. A thin container around review-specific period tabs
/// (current / previous, or the four streak months). It reuses the existing
/// `FinancialReviewRepository.relatedBillsAsync` query and `TransactionRowView`,
/// and pushes the existing detail / edit pages so editing and deletion refresh
/// the same data the review report was built from.
struct FinancialReviewBillsView: View {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let context: FinancialReviewBillsContext

    @State private var selectedTabID: String
    @State private var items: [TransactionDetails] = []
    @State private var totalCount = 0
    @State private var totalExpenseMinor: Int64 = 0
    @State private var hasMore = false
    @State private var isLoading = true
    @State private var paginationPhase: PaginationPhase = .idle
    @State private var paginationFailure: FinancialReviewLoadFailure?
    @State private var loadFailure: FinancialReviewLoadFailure?
    @State private var reloadToken = 0
    @State private var liveCategory: CategoryRecord?
    @State private var childNames: [String] = []
    @State private var pendingRevealDetailId: String?
    @State private var traceRequestStart: CFAbsoluteTime = 0
    @State private var traceWaitingForContent = false
    /// Bumped for every first-page load and period switch. An in-flight
    /// `loadMore()` captures this value and is discarded even when a quick
    /// tab-away / tab-back returns the same `loadKey` (same tab, same query).
    @State private var loadGeneration = 0

    private let pageSize = 50

    /// The next-page footer is explicit state. On failure it stops the
    /// automatic onAppear trigger and waits for a user retry; only a period /
    /// data-version change may clear the failure and restart from page one.
    private enum PaginationPhase: Equatable {
        case idle
        case loading
        case failed
    }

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
                        .onAppear { recordContentReadyIfNeeded() }
                    billList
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
            loadGeneration &+= 1
            items = []
            totalCount = 0
            totalExpenseMinor = 0
            hasMore = false
            paginationPhase = .idle
            paginationFailure = nil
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

    @ViewBuilder
    private var periodTabs: some View {
        if dynamicTypeSize.isAccessibilitySize {
            // A horizontal scroller clips the first enormous pill at its right
            // viewport edge. At accessibility sizes put the period pills in a
            // vertical stack so the selected period is fully readable.
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(context.tabs.enumerated()), id: \.element.id) { index, tab in
                    periodTabButton(tab, index: index)
                }
            }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(context.tabs.enumerated()), id: \.element.id) { index, tab in
                        periodTabButton(tab, index: index)
                    }
                }
            }
        }
    }

    private func periodTabButton(_ tab: FinancialReviewBillsTab, index: Int) -> some View {
        let selected = tab.id == selectedTabID
        return Button {
            selectedTabID = tab.id
        } label: {
            Text(tabTitle(tab))
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.accentColor : Color.primary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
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
        let amountText = AmountPrivacy.currency(totalExpenseMinor, hidden: hidden)
        let countText = Text(L10n.localized("\(totalCount) 笔"))
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("review.bills.totalCount")
        return VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(amountText)
                        .font(.largeTitle.weight(.bold))
                        .monospacedDigit()
                        .fixedSize(horizontal: true, vertical: false)
                        .accessibilityIdentifier("review.bills.totalAmount")
                    countText
                }
                VStack(alignment: .leading, spacing: 2) {
                    ReviewAmountText(amountText, font: .largeTitle, weight: .bold)
                        .accessibilityIdentifier("review.bills.totalAmount")
                    countText
                }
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
                                       amountHidden: router.reviewAmountsHidden,
                                       prefersStackedAccessibilityLayout: true)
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

    @ViewBuilder
    private var paginationSentinel: some View {
        switch paginationPhase {
        case .loading:
            HStack {
                Spacer()
                ProgressView()
                Spacer()
            }
            .padding(.vertical, 14)
            .accessibilityIdentifier("review.bills.loadingMore")
        case .failed:
            VStack(alignment: .leading, spacing: 8) {
                Text("加载更多失败")
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("review.bills.paginationFailed")
                Text("已加载的账单已保留。请重试加载下一页。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("重试加载") {
                    Task { await loadMore() }
                }
                .buttonStyle(.bordered)
                .frame(minHeight: 44)
                .accessibilityIdentifier("review.bills.paginationRetry")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 10)
        case .idle:
            HStack {
                Spacer()
                ProgressView()
                    .onAppear {
                        Task { await loadMore() }
                    }
                Spacer()
            }
            .padding(.vertical, 14)
            .accessibilityIdentifier("review.bills.pagination")
        }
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
        loadGeneration &+= 1
        let generation = loadGeneration
        guard let tab = selectedTab else {
            isLoading = false
            loadFailure = .generic
            return
        }
        let key = loadKey
        let query = tab.query
        traceRequestStart = CFAbsoluteTimeGetCurrent()
        traceWaitingForContent = true
        isLoading = true
        paginationPhase = .idle
        paginationFailure = nil
        do {
            let page = try await FinancialReviewRepository(manager: app.manager)
                .relatedBillsAsync(query, limit: pageSize, offset: 0)
            guard !Task.isCancelled, loadKey == key, loadGeneration == generation else { return }
            items = page.items
            totalCount = page.totalCount
            totalExpenseMinor = page.totalExpenseMinor
            hasMore = page.hasMore
            loadFailure = nil
            isLoading = false
            paginationPhase = .idle
        } catch {
            guard !Task.isCancelled, loadKey == key, loadGeneration == generation else { return }
            items = []
            totalCount = 0
            totalExpenseMinor = 0
            hasMore = false
            loadFailure = FinancialReviewLoadFailure(error: error)
            isLoading = false
            paginationPhase = .idle
        }
    }

    @MainActor
    private func loadMore() async {
        guard hasMore, !isLoading, let tab = selectedTab else { return }
        guard paginationPhase != .loading else { return }
        let key = loadKey
        let generation = loadGeneration
        let query = tab.query
        let expectedTotalCount = totalCount
        let expectedExpenseMinor = totalExpenseMinor
        let offset = items.count
        paginationPhase = .loading
        paginationFailure = nil
#if DEBUG
        let paginationTraceStart = CFAbsoluteTimeGetCurrent()
#endif
        do {
            let page = try await FinancialReviewRepository(manager: app.manager)
                .relatedBillsAsync(query, limit: pageSize, offset: offset)
            guard !Task.isCancelled, loadKey == key,
                  loadGeneration == generation else { return }
            if page.totalCount == expectedTotalCount,
               page.totalExpenseMinor == expectedExpenseMinor {
                let existing = Set(items.map(\.id))
                items.append(contentsOf: page.items.filter { !existing.contains($0.id) })
                hasMore = page.hasMore
                paginationPhase = .idle
#if DEBUG
                FinancialReviewTimingRecorder.record(
                    "pagination-request-to-append",
                    milliseconds: (CFAbsoluteTimeGetCurrent() - paginationTraceStart) * 1000
                )
#endif
            } else {
                // Data changed between pages: never mix two snapshots. Start
                // over from the first page using the same query.
                items = []
                hasMore = false
                paginationPhase = .idle
                await loadFirstPage()
            }
        } catch {
            guard !Task.isCancelled, loadKey == key,
                  loadGeneration == generation else { return }
            paginationFailure = FinancialReviewLoadFailure(error: error)
            paginationPhase = .failed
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

    private func recordContentReadyIfNeeded() {
#if DEBUG
        guard traceWaitingForContent else { return }
        traceWaitingForContent = false
        FinancialReviewTimingRecorder.record(
            "bills-content-ready",
            milliseconds: (CFAbsoluteTimeGetCurrent() - traceRequestStart) * 1000
        )
#endif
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
