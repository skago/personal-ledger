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
    @State private var errorMessage: String?
    @State private var collapsedGroupIds: Set<String> = []
    @State private var pendingDelete: TransactionDetails?
    @State private var seenResetVersion = 0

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
            if loading && details.isEmpty {
                LoadingStateView(label: "正在读取账单…")
            } else if let errorMessage, details.isEmpty {
                ErrorStateView(message: errorMessage) { Task { await load() } }
            } else {
                billList
            }
        }
        .navigationTitle("明细")
        .navigationBarTitleDisplayMode(.inline)
        .background(Color.ledgerCanvas.ignoresSafeArea())
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    router.openSearch(range.searchFilter())
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("搜索账单")
                .accessibilityIdentifier("home.search")
                groupingMenu
            }
        }
        .task(id: RefreshKey(range: range, version: app.dataVersion)) {
            await load()
        }
        .onChange(of: range) { _, newRange in
            collapsedGroupIds = []
            HomeTimeRangePreference.save(newRange)
        }
        .onChange(of: grouping) { _, _ in
            collapsedGroupIds = []
            rebuildPresentation()
        }
        .onChange(of: typeFilter) { _, _ in
            rebuildPresentation()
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

    private var billList: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    TimeRangeBar(
                        selection: $range,
                        allStart: allDataStart,
                        allEnd: allDataEnd,
                        allowedKinds: HomeTimeRangePreference.allowedKinds,
                        quickVisibleLimit: 2,
                        titleIdentifier: "home.monthPicker",
                        previousIdentifier: "home.previousMonth",
                        nextIdentifier: "home.nextMonth"
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    SummaryHeader(
                        incomeMinor: incomeMinor, expenseMinor: expenseMinor,
                        netMinor: incomeMinor - expenseMinor,
                        onIncome: { router.openSearch(range.searchFilter(type: .income)) },
                        onExpense: { router.openSearch(range.searchFilter(type: .expense)) },
                        onNet: { router.openSearch(range.searchFilter()) }
                    )
                    if !unconvertedBuckets.isEmpty {
                        UnconvertedCurrencySummary(buckets: unconvertedBuckets)
                    }
                    typeFilterBar
                    Group {
                        if dynamicTypeSize.isAccessibilitySize {
                            VStack(alignment: .leading, spacing: 8) {
                                homeCountLabel
                                homeAddButton
                            }
                        } else {
                            HStack(spacing: 10) {
                                homeCountLabel
                                Spacer(minLength: 8)
                                homeAddButton
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(
                    Color.ledgerHeroSurface,
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.ledgerHeroBorder, lineWidth: 1)
                }
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            if details.isEmpty {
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
                    LedgerFlowRows(nodes: groups, depth: 0,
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
            .font(.footnote.weight(.medium))
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("home.count")
    }

    private var homeAddButton: some View {
        Button {
            router.openNewEntry()
        } label: {
            Label("记一笔", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(minHeight: 38)
                .background(Color.accentColor, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.addTransaction")
    }

    private var typeFilterBar: some View {
        HStack(spacing: 8) {
            typeFilterChip("全部", type: nil, id: "home.type.all")
            typeFilterChip("支出", type: .expense, id: "home.type.expense")
            typeFilterChip("收入", type: .income, id: "home.type.income")
        }
    }

    private func typeFilterChip(_ title: String, type: TransactionType?, id: String) -> some View {
        let selected = typeFilter == type
        return Button {
            typeFilter = type
        } label: {
            Text(L10n.localized(title))
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.white : Color.primary)
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(selected ? Color.accentColor : Color.ledgerFill,
                            in: Capsule())
                // Keep the compact capsule look while meeting the 44pt hit target.
                .frame(minHeight: 44)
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
                Image(systemName: "rectangle.3.group")
                Text(grouping.title)
                Image(systemName: "chevron.down")
                    .font(.caption2)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("时间分组，当前\(grouping.title)")
        .accessibilityIdentifier("home.groupingMenu")
    }

    private var deleteAlertBinding: Binding<Bool> {
        Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
    }

    private func rebuildPresentation() {
        if let typeFilter {
            visibleDetails = details.filter { $0.transaction.type == typeFilter }
        } else {
            visibleDetails = details
        }
        groups = TimeGroupingBuilder.build(details: visibleDetails, grouping: grouping,
                                           presorted: true)
        var income: Int64 = 0
        var expense: Int64 = 0
        for detail in details {
            guard let amount = detail.transaction.statisticalBaseMinor else { continue }
            if detail.transaction.type == .income {
                income += amount
            } else {
                expense += amount
            }
        }
        incomeMinor = income
        expenseMinor = expense
        unconvertedBuckets = UnconvertedCurrencyAggregation.buckets(from: details.map(\.transaction))
    }

    private func load() async {
        do {
            let bounds = try await app.transactions.dateRangeAsync()
            guard !Task.isCancelled else { return }
            let filter = range.searchFilter()
            let loaded = try await app.transactions.allDetailsAsync(matching: filter)
            guard !Task.isCancelled else { return }
            allDataStart = bounds?.first
            allDataEnd = bounds?.last
            details = loaded
            rebuildPresentation()
            if let pendingId = app.pendingCreatedTransactionId {
                app.pendingCreatedTransactionId = nil
                if !visibleDetails.contains(where: { $0.id == pendingId }) {
                    app.showToast("已记录，但当前收支类型或时间范围不包含这笔账单；筛选条件未改变。",
                                  style: .warning)
                }
            }
            errorMessage = nil
            loading = false
        } catch {
            guard !Task.isCancelled else { return }
            if details.isEmpty {
                errorMessage = error.localizedDescription
            } else {
                app.showToast("加载失败：\(error.localizedDescription)", style: .failure)
            }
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
    @Binding var collapsedGroupIds: Set<String>
    let onDelete: (TransactionDetails) -> Void

    var body: some View {
        ForEach(nodes) { node in
            TimeGroupHeaderRow(
                node: node, depth: depth,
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
                    LedgerFlowRows(nodes: node.children, depth: depth + 1,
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
        NavigationLink(value: BillsRoute.detail(detail.transaction.id)) {
            TransactionRowView(detail: detail)
        }
        .buttonStyle(.plain)
        .navigationLinkIndicatorVisibility(.hidden)
        .listRowInsets(EdgeInsets(top: 7, leading: 16 + CGFloat(depth) * 12, bottom: 7, trailing: 16))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                onDelete(detail)
            } label: {
                Label("删除", systemImage: "trash")
            }
            Button {
                router.pushInCurrentTab(.edit(detail.transaction.id))
            } label: {
                Label("编辑", systemImage: "pencil")
            }
            .tint(.accentColor)
        }
        .contextMenu {
            Button {
                router.pushInCurrentTab(.edit(detail.transaction.id))
            } label: {
                Label("编辑", systemImage: "pencil")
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
                Text(node.title)
                    .font(depth == 0 ? .subheadline.weight(.medium) : .footnote.weight(.medium))
                    .foregroundStyle(depth == 0 ? Color.primary : Color.secondary)
                    .lineLimit(2)
                Spacer(minLength: 6)
                if node.incomeMinor > 0 {
                    Text(Money.plain(node.incomeMinor, type: .income))
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if node.expenseMinor > 0 {
                    Text(Money.plain(node.expenseMinor, type: .expense))
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.leading, CGFloat(depth) * 12)
            .padding(.vertical, 7)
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
    /// P4.1.2: when true the amount strings (including the VoiceOver label) are
    /// replaced before formatting; opacity/blur is never used to mask data.
    var amountHidden: Bool = false
    /// P4.1.3: at AccessibilityXL/XXXL the related-bills amount column cannot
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
        VStack(alignment: .leading, spacing: 4) {
            Text(detail.displayCategoryName)
                .font(.body.weight(.medium))
                .foregroundStyle(.primary)
            if let subline {
                Text(subline)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    private var amountColumn: some View {
        VStack(alignment: .trailing, spacing: 2) {
            if amountHidden {
                Text(AmountPrivacy.masked)
                    .font(.body)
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
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if let base = detail.transaction.statisticalBaseMinor {
                    Text(L10n.localized("≈ \(Money.plain(base, currencyCode: detail.transaction.effectiveBaseCurrency))"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("transaction.baseAmount.\(detail.transaction.id)")
                } else {
                    Text(L10n.localized("未换算"))
                        .font(.caption.weight(.medium))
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
                    HStack(alignment: .top, spacing: 12) {
                        CategoryIcon(category: detail.category, size: 40)
                        titleColumn
                        Spacer(minLength: 0)
                    }
                    amountColumn
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            } else {
                HStack(spacing: 12) {
                    CategoryIcon(category: detail.category, size: 40)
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
