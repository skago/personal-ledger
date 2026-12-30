import SwiftUI

struct LedgerHomeView: View {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var range = HomeTimeRangePreference.load()
    @State private var typeFilter: TransactionType?
    @State private var grouping: LedgerTimeGrouping = .day
    @State private var details: [TransactionDetails] = []
    @State private var visibleDetails: [TransactionDetails] = []
    @State private var groups: [TimeGroupNode] = []
    @State private var incomeMinor: Int64 = 0
    @State private var expenseMinor: Int64 = 0
    @State private var unconvertedBuckets: [UnconvertedCurrencyBucket] = []
    @State private var allDataStart: DateOnly?
    @State private var allDataEnd: DateOnly?
    @State private var loading = true
    @State private var hasLoadedOnce = false
    @State private var errorMessage: String?
    @State private var collapsedGroupIds: Set<String> = []
    @State private var pendingDelete: TransactionDetails?
    @State private var seenResetVersion = 0

    @State private var loadedKey: RefreshKey?
    @State private var displayedGrouping: LedgerTimeGrouping = .day
    @State private var displayedFilter: TransactionType?
    @State private var requestID = UUID()

    private struct DisplayKey: Hashable {
        let range: TimeRangeSelection
        let version: Int
        let grouping: LedgerTimeGrouping
        let type: TransactionType?
    }

    private struct RefreshKey: Hashable {
        let range: TimeRangeSelection
        let version: Int
    }

    private func applyDisplayPreferencesReset() {
        seenResetVersion = app.preferencesResetVersion
        range = HomeTimeRangePreference.load()
        grouping = .day
        typeFilter = nil
        collapsedGroupIds = []
    }

    private var emptyTitle: String {
        if range.kind == .month, range.anchor.year == DateOnly.today().year,
           range.anchor.month == DateOnly.today().month {
            return "这个月还没有记账记录。"
        }
        return "这个时间范围还没有记账记录。"
    }

    var body: some View {
        Group {
            if let errorMessage, details.isEmpty, !loading {
                ErrorStateView(message: errorMessage) { Task { await load() } }
            } else {
                billList
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .background(Color.ledgerCanvas.ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: 0) {
                dateControl(.title)
                Spacer(minLength: 4)
                Button { filtersOpen.toggle() } label: {
                    Image(systemName: "slider.horizontal.3")
                        .foregroundStyle(filtersOpen || typeFilter != nil || grouping != .day ? Color.accentColor : .primary)
                        .frame(width: 44, height: 44)
                }.accessibilityLabel("筛选").accessibilityIdentifier("home.filters")
                Button { router.openSearch(range.searchFilter()) } label: {
                    Image(systemName: "magnifyingglass").frame(width: 44, height: 44)
                }.accessibilityLabel("搜索账单").accessibilityIdentifier("home.search")
            }
            .font(.title3).buttonStyle(.plain)
            .padding(.leading, 16).padding(.trailing, 6)
            .background(Color.ledgerCanvas)
        }
        .task(id: DisplayKey(range: range, version: app.dataVersion, grouping: grouping, type: typeFilter)) {
            await load(force: false)
        }
        .onChange(of: range) { _, newRange in
            collapsedGroupIds = []
            HomeTimeRangePreference.save(newRange)
        }
        .onChange(of: grouping) { _, _ in
            collapsedGroupIds = []
        }
        .onChange(of: app.preferencesResetVersion) { _, _ in
            applyDisplayPreferencesReset()
        }
        .onAppear {
            if seenResetVersion != app.preferencesResetVersion { applyDisplayPreferencesReset() }
        }
        .alert("删除这笔账单？", isPresented: deleteAlertBinding, presenting: pendingDelete) { detail in
            Button("取消", role: .cancel) { pendingDelete = nil }
            Button("删除", role: .destructive) { delete(detail) }
        } message: { _ in
            Text("删除后将从收支记录及相关统计中移除。")
        }
    }

    // Long ranges and accessibility sizes need the full content width.
    @State private var filtersOpen = false

    private func dateControl(_ mode: TimeRangeBar.Presentation) -> some View {
        TimeRangeBar(
            selection: $range,
            allStart: allDataStart,
            allEnd: allDataEnd,
            allowedKinds: HomeTimeRangePreference.allowedKinds,
            titleIdentifier: "home.monthPicker",
            previousIdentifier: "home.previousMonth",
            nextIdentifier: "home.nextMonth",
            presentation: mode
        )
    }

    private func metric(_ title: LocalizedStringKey, _ minor: Int64, _ type: TransactionType?) -> some View {
        Button { router.openSearch(range.searchFilter(type: type)) } label: {
            HStack(spacing: 4) {
                Text(title)
                Text(Money.plain(minor)).monospacedDigit().fontWeight(.medium)
            }.font(.subheadline).fixedSize().frame(minHeight: 44)
        }.buttonStyle(.plain)
    }

    private var billList: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            metric("支出", expenseMinor, .expense)
                            Spacer(minLength: 0)
                            metric("收入", incomeMinor, .income)
                            Spacer(minLength: 0)
                            metric("净额", incomeMinor - expenseMinor, nil)
                        }
                        SummaryHeader(
                        incomeMinor: incomeMinor, expenseMinor: expenseMinor,
                        netMinor: incomeMinor - expenseMinor,
                        onIncome: { router.openSearch(range.searchFilter(type: .income)) },
                        onExpense: { router.openSearch(range.searchFilter(type: .expense)) },
                        onNet: { router.openSearch(range.searchFilter()) }
                    )
                    }
                    if !unconvertedBuckets.isEmpty {
                        UnconvertedCurrencySummary(buckets: unconvertedBuckets)
                    }
                    if filtersOpen || typeFilter != nil || grouping != .day {
                        ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) {
                            HStack(spacing: 4) { typeFilterButtons }
                            homeCountLabel.fixedSize()
                            groupingMenu.fixedSize()
                        }
                        VStack(spacing: 4) {
                            typeFilterBar
                            HStack { homeCountLabel; Spacer(); groupingMenu }
                        }
                    }
                }
                }
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 2, trailing: 16))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            if loading && !hasLoadedOnce {
                Section {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("正在读取账单…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 28)
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            } else if details.isEmpty {
                Section {
                    EmptyStateView(
                        icon: "tray",
                        title: emptyTitle,
                        message: "从一笔简单的收支开始，金额、分类、保存即可。",
                        actionTitle: "记一笔",
                        action: { router.openNewEntry() }
                    )
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            } else if visibleDetails.isEmpty {
                Section {
                    EmptyStateView(
                        icon: "line.3.horizontal.decrease.circle",
                        title: "当前时间范围没有\(typeFilter?.title ?? "")账单。",
                        message: "可以切回全部，或选择其他时间范围查看。",
                        actionTitle: "查看全部",
                        action: { typeFilter = nil }
                    )
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            } else {
                Section {
                    LedgerFlowRows(nodes: groups, depth: 0, period: range.period(),
                                   collapsedGroupIds: $collapsedGroupIds,
                                   onDelete: { pendingDelete = $0 })
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.ledgerCanvas)
        .listSectionSpacing(8)
        .refreshable { await load() }
    }

    private var homeCountLabel: some View {
        Text(L10n.localized("共 \(visibleDetails.count) 笔"))
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("home.count")
    }

    private var typeFilterBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { typeFilterButtons }
            VStack(spacing: 4) { typeFilterButtons }
        }
    }

    @ViewBuilder private var typeFilterButtons: some View {
        typeFilterChip("全部", type: nil, id: "home.type.all")
        typeFilterChip("支出", type: .expense, id: "home.type.expense")
        typeFilterChip("收入", type: .income, id: "home.type.income")
    }

    private func typeFilterChip(_ title: String, type: TransactionType?, id: String) -> some View {
        let selected = typeFilter == type
        return Button {
            typeFilter = type
        } label: {
            Text(L10n.localized(title))
                .font(.footnote.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.white : Color.primary)
                .fixedSize(horizontal: true, vertical: false)
                .frame(maxWidth: .infinity, minHeight: dynamicTypeSize.isAccessibilitySize ? 44 : 30)
                .background(selected ? Color.accentColor : Color.ledgerFill,
                            in: Capsule())
                .frame(minHeight: 38)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private var groupingMenu: some View {
        Menu {
            ForEach(LedgerTimeGrouping.allCases) { option in
                Button {
                    grouping = option
                } label: {
                    if grouping == option {
                        Label(option.title, systemImage: "checkmark")
                    } else {
                        Text(option.title)
                    }
                }
                .accessibilityIdentifier("home.grouping.\(option.rawValue)")
            }
            Divider()
            Button("全部展开") {
                collapsedGroupIds = []
            }
                .accessibilityIdentifier("home.grouping.expandAll")
            Button("全部收起") {
                collapsedGroupIds = Set(groups.flatMap(\.allGroupIDs))
            }
            .accessibilityIdentifier("home.grouping.collapseAll")
        } label: {
            HStack(spacing: 4) {
                Text(grouping.title)
                Image(systemName: "chevron.down")
                    .font(.caption2)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(Color.accentColor)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("时间分组，当前\(grouping.title)")
        .accessibilityIdentifier("home.groupingMenu")
    }

    private var deleteAlertBinding: Binding<Bool> {
        Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
    }

    @concurrent
    private static func regroup(_ rows: [TransactionDetails], type: TransactionType?,
                                grouping: LedgerTimeGrouping) async throws -> ([TransactionDetails], [TimeGroupNode]) {
        try Task.checkCancellation()
        let visible = type.map { kind in rows.filter { $0.transaction.type == kind } } ?? rows
        try Task.checkCancellation()
        return (visible, TimeGroupingBuilder.build(details: visible, grouping: grouping, presorted: true))
    }

    private func load(force: Bool = true) async {
        let key = RefreshKey(range: range, version: app.dataVersion)
        let id = UUID()
        requestID = id
        let requestedRange = range
        let requestedTypeFilter = typeFilter
        let requestedGrouping = grouping
        do {
            if !force, loadedKey == key {
                guard displayedFilter != typeFilter || displayedGrouping != grouping else { return }
                let result = try await Self.regroup(details, type: requestedTypeFilter, grouping: requestedGrouping)
                guard !Task.isCancelled, requestID == id, range == requestedRange,
                      key.version == app.dataVersion, typeFilter == requestedTypeFilter,
                      grouping == requestedGrouping else { return }
                (visibleDetails, groups) = result
                displayedGrouping = requestedGrouping
                displayedFilter = requestedTypeFilter
                return
            }
            let snapshot = try await app.transactions.fetchHomeSnapshotAsync(
                filter: requestedRange.searchFilter(),
                typeFilter: requestedTypeFilter,
                grouping: requestedGrouping
            )
            guard !Task.isCancelled, requestID == id, range == requestedRange,
                  key.version == app.dataVersion, typeFilter == requestedTypeFilter,
                  grouping == requestedGrouping else { return }
            loadedKey = key
            displayedFilter = requestedTypeFilter
            displayedGrouping = requestedGrouping
            allDataStart = snapshot.bounds?.first
            allDataEnd = snapshot.bounds?.last
            details = snapshot.details
            incomeMinor = snapshot.incomeMinor
            expenseMinor = snapshot.expenseMinor
            unconvertedBuckets = snapshot.unconvertedBuckets
            visibleDetails = snapshot.visibleDetails
            groups = snapshot.groups
            if let pendingId = app.pendingCreatedTransactionId {
                app.pendingCreatedTransactionId = nil
                if !visibleDetails.contains(where: { $0.id == pendingId }) {
                    app.showToast("已记录，但当前收支类型或时间范围不包含这笔账单；筛选条件未改变。",
                                  style: .warning)
                }
            }
            errorMessage = nil
            hasLoadedOnce = true
            loading = false
        } catch {
            guard !Task.isCancelled, requestID == id else { return }
            if details.isEmpty {
                errorMessage = error.localizedDescription
            } else {
                app.showToast("加载失败：\(error.localizedDescription)", style: .failure)
            }
            hasLoadedOnce = true
            loading = false
        }
    }

    private func delete(_ detail: TransactionDetails) {
        pendingDelete = nil
        do {
            try app.transactions.delete(id: detail.transaction.id)
            app.dataDidChange()
            app.showSuccessToast("已删除账单", once: .deletedTransaction)
        } catch {
            app.showToast("删除失败：\(error.localizedDescription)", style: .failure)
        }
    }
}

/// Renders the grouped ledger directly from the prepared tree. Keeping this
/// recursive avoids materialising a second flat row array (and a copy of every
/// visible transaction) for multi-year ledgers. Collapsing a group only hides
/// its subtree; no regrouping or flattening pass is needed.
private struct LedgerFlowRows: View {
    let nodes: [TimeGroupNode]
    let depth: Int
    let period: AnalyticsPeriod
    @Binding var collapsedGroupIds: Set<String>
    let onDelete: (TransactionDetails) -> Void

    var body: some View {
        ForEach(nodes) { node in
            TimeGroupHeaderRow(
                node: node, depth: depth, period: period,
                isCollapsed: collapsedGroupIds.contains(node.id)
            ) {
                withAnimation(.easeInOut(duration: 0.18)) {
                    toggle(node.id)
                }
            }
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 2, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)

            if !collapsedGroupIds.contains(node.id) {
                if node.children.isEmpty {
                    ForEach(node.transactions) { detail in
                        LedgerTransactionFlowRow(detail: detail, depth: depth + 1,
                                                 onDelete: onDelete)
                    }
                } else {
                    LedgerFlowRows(nodes: node.children, depth: depth + 1, period: period,
                                   collapsedGroupIds: $collapsedGroupIds,
                                   onDelete: onDelete)
                }
            }
        }
    }

    private func toggle(_ id: String) {
        if collapsedGroupIds.contains(id) {
            collapsedGroupIds.remove(id)
        } else {
            collapsedGroupIds.insert(id)
        }
    }
}

private struct LedgerTransactionFlowRow: View {
    @Environment(AppRouter.self) private var router
    let detail: TransactionDetails
    let depth: Int
    let onDelete: (TransactionDetails) -> Void

    var body: some View {
        NavigationLink(value: BillsRoute.edit(detail.transaction.id)) {
            TransactionRowView(detail: detail)
        }
        .buttonStyle(.plain)
        .navigationLinkIndicatorVisibility(.hidden)
        .listRowInsets(EdgeInsets(top: 5, leading: 16 + CGFloat(depth) * 12, bottom: 5, trailing: 16))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                onDelete(detail)
            } label: {
                Label("删除", systemImage: "trash")
            }
            .tint(.red)
            Button {
                router.pushInCurrentTab(.edit(detail.transaction.id))
            } label: {
                Label("编辑", systemImage: "pencil")
            }
            .tint(.accentColor)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                router.openRepeatEntry(from: detail)
            } label: {
                Label("再记一笔", systemImage: "doc.on.doc")
            }
            .tint(.accentColor)
        }
        .contextMenu {
            Button {
                router.pushInCurrentTab(.edit(detail.transaction.id))
            } label: {
                Label("编辑", systemImage: "pencil")
            }
            Button {
                router.openRepeatEntry(from: detail)
            } label: {
                Label("再记一笔", systemImage: "doc.on.doc")
            }
            Button(role: .destructive) {
                onDelete(detail)
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }
}

private struct TimeGroupHeaderRow: View {
    let node: TimeGroupNode
    let depth: Int
    let period: AnalyticsPeriod
    let isCollapsed: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 8) {
                if depth > 0 {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color.secondary.opacity(0.25))
                        .frame(width: 2, height: 14)
                        .accessibilityHidden(true)
                }
                Text(node.level == .day ? DateDisplay.ledgerDay(node.start, in: period) : node.title)
                    .font(depth == 0 ? .subheadline.weight(.semibold) : .caption.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Spacer(minLength: 6)
                if node.incomeMinor > 0 {
                    Text(Money.plain(node.incomeMinor, type: .income))
                        .font(.footnote.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                if node.expenseMinor > 0 {
                    Text(Money.plain(node.expenseMinor, type: .expense))
                        .font(.footnote.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.leading, CGFloat(depth) * 12)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(node.title)，\(node.count) 笔，收入 \(Money.plain(node.incomeMinor))，支出 \(Money.plain(node.expenseMinor, type: .expense))，净额 \(Money.plain(node.netMinor))，\(isCollapsed ? "已折叠" : "已展开")")
        .accessibilityHint("点按\(isCollapsed ? "展开" : "折叠")")
        .accessibilityIdentifier("home.group.\(node.id)")
    }
}

struct TransactionRowView: View {
    let detail: TransactionDetails

    /// replaced before formatting; opacity/blur is never used to mask data.
    var amountHidden: Bool = false

    /// share a line with the category column without truncating `-20,000,0…`.
    /// The review list opts into stacking the amount below the category.
    var prefersStackedAccessibilityLayout: Bool = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var subline: String? {
        let merchant = detail.transaction.merchant?.nilIfBlank
        let note = detail.transaction.note?.nilIfBlank
        if let merchant, let note { return "\(merchant) · \(note)" }
        if let note { return note }
        if let merchant { return merchant }
        if !detail.tags.isEmpty {
            return detail.tags.map { "#\($0.name)" }.joined(separator: " ")
        }
        return nil
    }

    /// The visible row is deliberately short, but VoiceOver still gets every
    /// field that used to be crammed into the visible caption.
    private var fullAccessibilityLabel: String {
        var parts = [detail.displayCategoryName]
        if let parent = detail.displayParentCategoryName { parts.append(parent) }
        if let merchant = detail.transaction.merchant?.nilIfBlank { parts.append(merchant) }
        if let note = detail.transaction.note?.nilIfBlank { parts.append(note) }
        if !detail.tags.isEmpty {
            parts.append(detail.tags.map { "#\($0.name)" }.joined(separator: " "))
        }
        if amountHidden {
            parts.append(L10n.localized(detail.transaction.type.title))
            parts.append(L10n.localized("金额已隐藏"))
            return parts.joined(separator: "，")
        }
        let amount = Money.plain(
            detail.transaction.amountMinor,
            type: detail.transaction.type,
            currencyCode: detail.transaction.effectiveOriginalCurrency
        )
        parts.append("\(L10n.localized(detail.transaction.type.title)) \(amount)")
        if detail.transaction.effectiveOriginalCurrency != detail.transaction.effectiveBaseCurrency {
            if let base = detail.transaction.statisticalBaseMinor {
                parts.append("≈ \(Money.plain(base, currencyCode: detail.transaction.effectiveBaseCurrency))")
            } else {
                parts.append(L10n.localized("未换算"))
            }
        }
        return parts.joined(separator: "，")
    }

    private var titleColumn: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(detail.displayCategoryName)
                .font(.body.weight(.medium))
                .foregroundStyle(.primary)
            if let subline {
                Text(subline)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    private var amountColumn: some View {
        VStack(alignment: .trailing, spacing: 2) {
            if amountHidden {
                Text(AmountPrivacy.masked)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .monospacedDigit()
                    .lineLimit(1)
                    .foregroundStyle(detail.transaction.type.tint)
            } else {
                MoneyText(minor: detail.transaction.amountMinor,
                          type: detail.transaction.type,
                          style: .plain,
                          font: .body, weight: .medium,
                          currencyCode: detail.transaction.effectiveOriginalCurrency)
            }
            if detail.transaction.effectiveOriginalCurrency != detail.transaction.effectiveBaseCurrency {
                if amountHidden {
                    Text(AmountPrivacy.masked)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else if let base = detail.transaction.statisticalBaseMinor {
                    Text(L10n.localized("≈ \(Money.plain(base, currencyCode: detail.transaction.effectiveBaseCurrency))"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("transaction.baseAmount.\(detail.transaction.id)")
                } else {
                    Text(L10n.localized("未换算"))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.orange)
                        .accessibilityIdentifier("transaction.unconverted.\(detail.transaction.id)")
                }
            }
        }
    }

    var body: some View {
        Group {
            if prefersStackedAccessibilityLayout && dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .top, spacing: 10) {
                        CategoryIcon(category: detail.category, size: 34)
                        titleColumn
                        Spacer(minLength: 0)
                    }
                    amountColumn
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            } else {
                HStack(spacing: 10) {
                    CategoryIcon(category: detail.category, size: 34)
                    titleColumn
                    Spacer(minLength: 8)
                    amountColumn
                }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(fullAccessibilityLabel)
        .accessibilityIdentifier("transaction.row.\(detail.transaction.id)")
    }
}
