import SwiftUI

struct LedgerHomeView: View {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router

    @State private var range = HomeTimeRangePreference.load()
    @State private var typeFilter: TransactionType?
    @State private var grouping: LedgerTimeGrouping = .day
    @State private var details: [TransactionDetails] = []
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

    private enum FlowItem: Identifiable {
        case group(TimeGroupNode, depth: Int)
        case transaction(TransactionDetails, depth: Int)

        var id: String {
            switch self {
            case .group(let node, _): "group:\(node.id)"
            case .transaction(let detail, _): "tx:\(detail.id)"
            }
        }
    }

    private var incomeMinor: Int64 {
        details.filter { $0.transaction.type == .income }
            .compactMap { $0.transaction.statisticalBaseMinor }.reduce(0, +)
    }
    private var expenseMinor: Int64 {
        details.filter { $0.transaction.type == .expense }
            .compactMap { $0.transaction.statisticalBaseMinor }.reduce(0, +)
    }
    private var unconvertedBuckets: [UnconvertedCurrencyBucket] {
        UnconvertedCurrencyAggregation.buckets(from: details.map(\.transaction))
    }
    private func applyDisplayPreferencesReset() {
        seenResetVersion = app.preferencesResetVersion
        range = HomeTimeRangePreference.load()
        grouping = .day
        typeFilter = nil
        collapsedGroupIds = []
    }

    private var visibleDetails: [TransactionDetails] {
        guard let typeFilter else { return details }
        return details.filter { $0.transaction.type == typeFilter }
    }
    private var groups: [TimeGroupNode] {
        TimeGroupingBuilder.build(details: visibleDetails, grouping: grouping)
    }
    private var flowItems: [FlowItem] {
        flatten(groups, depth: 0)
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
                ErrorStateView(message: errorMessage) { load() }
            } else {
                billList
            }
        }
        .navigationTitle("明细")
        .navigationBarTitleDisplayMode(.large)
        .background(Color(uiColor: .systemBackground))
        .task(id: RefreshKey(range: range, version: app.dataVersion)) {
            load()
        }
        .onChange(of: range) { _, newRange in
            collapsedGroupIds = []
            HomeTimeRangePreference.save(newRange)
        }
        .onChange(of: grouping) { _, _ in collapsedGroupIds = [] }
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
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 0) {
                        TimeRangeBar(
                            selection: $range,
                            allStart: allDataStart,
                            allEnd: allDataEnd,
                            allowedKinds: HomeTimeRangePreference.allowedKinds,
                            titleIdentifier: "home.monthPicker",
                            previousIdentifier: "home.previousMonth",
                            nextIdentifier: "home.nextMonth"
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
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
                    }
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
                    Divider()
                    HStack(spacing: 8) {
                        Text("账单明细")
                            .font(.headline)
                        Text("共 \(visibleDetails.count) 笔")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("home.count")
                        Spacer()
                        groupingMenu
                    }
                }
                .padding(.top, 4)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 4, trailing: 16))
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
                    ForEach(flowItems) { item in
                        flowRow(item)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .listSectionSpacing(8)
        .refreshable { load() }
    }

    @ViewBuilder
    private func flowRow(_ item: FlowItem) -> some View {
        switch item {
        case .group(let node, let depth):
            TimeGroupHeaderRow(node: node, depth: depth, isCollapsed: collapsedGroupIds.contains(node.id)) {
                withAnimation(.easeInOut(duration: 0.18)) {
                    if collapsedGroupIds.contains(node.id) {
                        collapsedGroupIds.remove(node.id)
                    } else {
                        collapsedGroupIds.insert(node.id)
                    }
                }
            }
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 2, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)

        case .transaction(let detail, let depth):
            NavigationLink(value: BillsRoute.detail(detail.transaction.id)) {
                TransactionRowView(detail: detail)
            }
            .buttonStyle(.plain)
            .listRowInsets(EdgeInsets(top: 7, leading: 16 + CGFloat(depth) * 12, bottom: 7, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button(role: .destructive) {
                    pendingDelete = detail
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
                    pendingDelete = detail
                } label: {
                    Label("删除", systemImage: "trash")
                }
            }
        }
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
                .foregroundStyle(selected ? Color.accentColor : Color.primary)
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(selected ? Color.accentColor.opacity(0.13) : Color(uiColor: .secondarySystemBackground),
                            in: Capsule())
                .overlay {
                    Capsule().stroke(selected ? Color.accentColor.opacity(0.32) : Color.clear, lineWidth: 1)
                }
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
            Button("全部展开") { collapsedGroupIds = [] }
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
            .frame(minHeight: 34)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("时间分组，当前\(grouping.title)")
        .accessibilityIdentifier("home.groupingMenu")
    }

    private func flatten(_ nodes: [TimeGroupNode], depth: Int) -> [FlowItem] {
        var result: [FlowItem] = []
        for node in nodes {
            result.append(.group(node, depth: depth))
            guard !collapsedGroupIds.contains(node.id) else { continue }
            if !node.children.isEmpty {
                result.append(contentsOf: flatten(node.children, depth: depth + 1))
            } else {
                for detail in node.transactions {
                    result.append(.transaction(detail, depth: depth + 1))
                }
            }
        }
        return result
    }

    private var deleteAlertBinding: Binding<Bool> {
        Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
    }

    private func load() {
        do {
            let bounds = try app.transactions.dateRange()
            allDataStart = bounds?.first
            allDataEnd = bounds?.last
            let filter = range.searchFilter()
            let loaded = try app.transactions.allDetails(matching: filter)
            details = loaded
            if let pendingId = app.pendingCreatedTransactionId {
                app.pendingCreatedTransactionId = nil
                let visible = typeFilter == nil ? loaded : loaded.filter { $0.transaction.type == typeFilter }
                if !visible.contains(where: { $0.id == pendingId }) {
                    app.showToast("已记录，但当前收支类型或时间范围不包含这笔账单；筛选条件未改变。")
                }
            }
            errorMessage = nil
            loading = false
        } catch {
            if details.isEmpty {
                errorMessage = error.localizedDescription
            } else {
                app.showToast("加载失败：\(error.localizedDescription)")
            }
            loading = false
        }
    }

    private func delete(_ detail: TransactionDetails) {
        pendingDelete = nil
        do {
            try app.transactions.delete(id: detail.transaction.id)
            app.dataDidChange()
            app.showToast("已删除账单")
        } catch {
            app.showToast("删除失败：\(error.localizedDescription)")
        }
    }
}

private struct TimeGroupHeaderRow: View {
    let node: TimeGroupNode
    let depth: Int
    let isCollapsed: Bool
    let action: () -> Void

    private var netText: String {
        if node.netMinor < 0 { return "-\(Money.currency(-node.netMinor))" }
        if node.netMinor > 0 { return "+\(Money.currency(node.netMinor))" }
        return Money.currency(0)
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    if depth > 0 {
                        RoundedRectangle(cornerRadius: 1)
                            .fill(Color.secondary.opacity(0.25))
                            .frame(width: 2, height: 14)
                            .accessibilityHidden(true)
                    }
                    Text(node.title)
                        .font(depth == 0 ? .subheadline.weight(.semibold) : .footnote.weight(.medium))
                        .foregroundStyle(depth == 0 ? Color.primary : Color.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text("\(node.count) 笔")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                HStack(spacing: 10) {
                    aggregate("收", amount: node.incomeMinor, sign: "+", tint: .ledgerIncome)
                    aggregate("支", amount: node.expenseMinor, sign: "-", tint: .ledgerExpense)
                    Spacer(minLength: 2)
                    Text("净额 \(netText)")
                        .font(.caption2)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            .padding(.leading, CGFloat(depth) * 12)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(node.title)，\(node.count) 笔，收入 \(Money.currency(node.incomeMinor))，支出 \(Money.currency(node.expenseMinor))，净额 \(netText)，\(isCollapsed ? "已折叠" : "已展开")")
        .accessibilityHint("点按\(isCollapsed ? "展开" : "折叠")")
        .accessibilityIdentifier("home.group.\(node.id)")
    }

    private func aggregate(_ title: String, amount: Int64, sign: String, tint: Color) -> some View {
        Text("\(title) \(sign)\(Money.currency(amount))")
            .font(.caption2)
            .foregroundStyle(tint)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }
}

struct TransactionRowView: View {
    let detail: TransactionDetails

    private var subline: String {
        var parts: [String] = []
        if let parent = detail.parentCategoryName { parts.append(parent) }
        if let merchant = detail.transaction.merchant?.nilIfBlank { parts.append(merchant) }
        if let note = detail.transaction.note?.nilIfBlank { parts.append(note) }
        if !detail.tags.isEmpty { parts.append(detail.tags.map { "#\($0.name)" }.joined(separator: " ")) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: detail.category, size: 40)
            VStack(alignment: .leading, spacing: 4) {
                Text(detail.category.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                if !subline.isEmpty {
                    Text(subline)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                MoneyText(minor: detail.transaction.amountMinor,
                          type: detail.transaction.type, style: .signedCurrency,
                          font: .body, weight: .semibold,
                          currencyCode: detail.transaction.effectiveOriginalCurrency)
                if detail.transaction.effectiveOriginalCurrency != detail.transaction.effectiveBaseCurrency {
                    if let base = detail.transaction.statisticalBaseMinor {
                        Text("≈ \(Money.currency(base, currencyCode: detail.transaction.effectiveBaseCurrency))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("transaction.baseAmount.\(detail.transaction.id)")
                    } else {
                        Text("未换算")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.orange)
                            .accessibilityIdentifier("transaction.unconverted.\(detail.transaction.id)")
                    }
                }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("transaction.row.\(detail.transaction.id)")
    }
}
