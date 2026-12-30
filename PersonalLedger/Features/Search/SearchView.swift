import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct SearchView: View {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router

    @State private var filter: SearchFilter
    @State private var range: TimeRangeSelection
    @State private var allDataStart: DateOnly?
    @State private var allDataEnd: DateOnly?
    @State private var results: [TransactionDetails] = []
    @State private var totalCount = 0
    @State private var incomeMinor: Int64 = 0
    @State private var expenseMinor: Int64 = 0
    @State private var unconverted: [UnconvertedCurrencyBucket] = []
    @State private var hasMore = false
    @State private var isLoading = true
    @State private var isReloading = false
    @State private var isLoadingMore = false
    @State private var didInitialLoad = false
    @State private var errorMessage: String?
    @State private var categories: [CategoryRecord] = []
    @State private var tags: [TagRecord] = []
    @State private var showFilterSheet = false
    @State private var pendingDelete: TransactionDetails?
    @State private var lastLoadedFilter: SearchFilter?

    private struct RefreshKey: Hashable {
        let filter: SearchFilter
        let version: Int
    }

    init(initialFilter: SearchFilter) {
        _filter = State(initialValue: initialFilter)
        _range = State(initialValue: TimeRangeSelection.infer(
            start: initialFilter.startDate, end: initialFilter.endDate
        ))
    }

    var body: some View {
        Group {
            if isLoading && results.isEmpty {
                LoadingStateView(label: "正在搜索本地账单…")
            } else if let errorMessage, results.isEmpty {
                ErrorStateView(message: errorMessage) { Task { await handleFilterChange() } }
            } else {
                searchList
            }
        }
        .navigationTitle("搜索账单")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $filter.keyword, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "搜索备注、商户、分类、标签")
        .onSubmit(of: .search) {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                            to: nil, from: nil, for: nil)
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                                    to: nil, from: nil, for: nil)
                }
                .accessibilityIdentifier("search.keyboardDone")
            }
        }
        .task(id: RefreshKey(filter: filter, version: app.dataVersion)) {
            await handleFilterChange()
        }
        .task(id: app.dataVersion) {
            await loadLookups()
        }
        .onChange(of: range) { _, newRange in
            let resolved = newRange.searchFilter()
            filter.startDate = resolved.startDate
            filter.endDate = resolved.endDate
        }
        .sheet(isPresented: $showFilterSheet) {
            SearchFilterSheet(initialFilter: filter, categories: categories, tags: tags) { newFilter in
                filter = newFilter
            }
        }
        .alert("删除这笔账单？", isPresented: deleteAlertBinding, presenting: pendingDelete) { detail in
            Button("取消", role: .cancel) { pendingDelete = nil }
            Button("删除", role: .destructive) { delete(detail) }
        } message: { _ in
            Text("删除后将从收支记录及相关统计中移除。")
        }
    }

    private var searchList: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 14) {
                    TimeRangeBar(
                        selection: $range,
                        allStart: allDataStart,
                        allEnd: allDataEnd,
                        titleIdentifier: "search.timeRange",
                        previousIdentifier: "search.previousPeriod",
                        nextIdentifier: "search.nextPeriod", presentation: .title
                    )
                    quickFilterBar
                    filterAndSortBar
                    if hasDetailConditions {
                        activeFilterBar
                    }
                    Divider()
                    HStack {
                        Text("搜索结果")
                            .font(.headline)
                        if isReloading {
                            ProgressView().controlSize(.small)
                        }
                        Spacer()
                        Text(L10n.localized("共 \(totalCount) 笔"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("search.count")
                    }
                    resultSummary
                    if !unconverted.isEmpty {
                        UnconvertedCurrencySummary(buckets: unconverted)
                    }
                    HStack {
                        Text("账单明细")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(filter.sort.title)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 2)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 5, trailing: 16))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            if results.isEmpty && totalCount == 0 {
                Section {
                    EmptyStateView(
                        icon: "magnifyingglass",
                        title: "没有找到符合条件的账单。",
                        message: filter.hasAnyCondition
                            ? "当前筛选条件没有匹配结果，可以放宽条件或清除筛选。"
                            : "这个账本还没有记录，记下第一笔收支后会显示在这里。",
                        actionTitle: filter.hasAnyCondition ? "清除筛选" : "记一笔",
                        action: {
                            if filter.hasAnyCondition {
                                filter.clearAll()
                                range = TimeRangeSelection(kind: .all)
                            } else {
                                router.openNewEntry()
                            }
                        }
                    )
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            } else {
                Section {
                    ForEach(results) { detail in
                        NavigationLink(value: BillsRoute.edit(detail.transaction.id)) {
                            TransactionRowView(detail: detail)
                        }
                        .buttonStyle(.plain)
                        .listRowInsets(EdgeInsets(top: 7, leading: 16, bottom: 7, trailing: 16))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button {
                                pendingDelete = detail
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
                                pendingDelete = detail
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                        .accessibilityIdentifier("search.row.\(detail.transaction.id)")
                    }
                    if hasMore {
                        HStack {
                            Spacer()
                            ProgressView()
                            Spacer()
                        }
                        .padding(.vertical, 8)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .onAppear { Task { await loadMore() } }
                        .id("search.loadMore.\(results.count)")
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await reloadFirst() }
    }

    private var quickFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                quickChip("全部", selected: filter.type == nil, id: "search.quick.all") {
                    filter.type = nil
                }
                quickChip("收入", selected: filter.type == .income, id: "search.quick.income") {
                    filter.type = .income
                }
                quickChip("支出", selected: filter.type == .expense, id: "search.quick.expense") {
                    filter.type = .expense
                }
            }
        }
    }

    private func quickChip(_ title: String, selected: Bool, id: String,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(L10n.localized(title))
                .font(.footnote.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.accentColor : Color.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(selected ? Color.accentColor.opacity(0.13) : Color(uiColor: .secondarySystemBackground),
                            in: Capsule())
                .overlay {
                    Capsule().stroke(selected ? Color.accentColor.opacity(0.35) : Color.clear, lineWidth: 1)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private var filterAndSortBar: some View {
        HStack(spacing: 10) {
            Button {
                showFilterSheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "line.3.horizontal.decrease")
                    Text("筛选条件")
                    if activeDetailConditionCount > 0 {
                        Text(L10n.localized("\(activeDetailConditionCount)"))
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(Color.accentColor, in: Circle())
                    }
                }
                .font(.subheadline.weight(.medium))
                .padding(.vertical, 6)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("search.filterButton")

            Spacer(minLength: 8)

            Menu {
                ForEach(SearchSort.allCases) { sort in
                    Button {
                        filter.sort = sort
                    } label: {
                        if filter.sort == sort {
                            Label(sort.title, systemImage: "checkmark")
                        } else {
                            Text(sort.title)
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.arrow.down")
                    Text(filter.sort.title)
                        .lineLimit(1)
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("search.sortMenu")
        }
    }

    private var activeDetailConditionCount: Int {
        var count = 0
        if filter.type != nil { count += 1 }
        if filter.minAmountMinor != nil || filter.maxAmountMinor != nil { count += 1 }
        if !filter.categoryIds.isEmpty { count += 1 }
        if !filter.tagIds.isEmpty { count += 1 }
        if !filter.trimmedKeyword.isEmpty { count += 1 }
        return count
    }

    private var hasDetailConditions: Bool {
        filter.minAmountMinor != nil || filter.maxAmountMinor != nil ||
        !filter.categoryIds.isEmpty || !filter.tagIds.isEmpty ||
        !filter.trimmedKeyword.isEmpty
    }

    private var activeFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                if filter.minAmountMinor != nil || filter.maxAmountMinor != nil {
                    removableChip(amountFilterLabel) {
                        filter.minAmountMinor = nil
                        filter.maxAmountMinor = nil
                    }
                }
                if !filter.categoryIds.isEmpty {
                    removableChip(categoryFilterLabel) { filter.categoryIds = [] }
                }
                if !filter.tagIds.isEmpty {
                    removableChip(tagFilterLabel) { filter.tagIds = [] }
                }
                if !filter.trimmedKeyword.isEmpty {
                    removableChip("关键词：\(filter.trimmedKeyword)") { filter.keyword = "" }
                }
            }
        }
    }

    private func removableChip(_ title: String, remove: @escaping () -> Void) -> some View {
        HStack(spacing: 4) {
            Text(L10n.localized(title))
                .lineLimit(1)
            Button(action: remove) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("移除\(title)")
        }
        .font(.caption)
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .padding(.vertical, 5)
        .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
    }

    private var resultSummary: some View {
        HStack(alignment: .top, spacing: 6) {
            resultMetric("收入") {
                MoneyText(minor: incomeMinor, type: .income, style: .plain,
                          font: .headline, weight: .semibold)
            }
            resultMetric("支出") {
                MoneyText(minor: expenseMinor, type: .expense, style: .plain,
                          font: .headline, weight: .semibold)
            }
            resultMetric("净额") {
                MoneyText(minor: incomeMinor - expenseMinor, type: nil, style: .plain,
                          font: .headline, weight: .semibold)
            }
        }
    }

    private func resultMetric<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.localized(title)).font(.caption).foregroundStyle(.secondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var amountFilterLabel: String {
        switch (filter.minAmountMinor, filter.maxAmountMinor) {
        case (let min?, let max?): return "金额 \(Money.plain(min)) – \(Money.plain(max))"
        case (let min?, nil): return "金额 ≥ \(Money.plain(min))"
        case (nil, let max?): return "金额 ≤ \(Money.plain(max))"
        default: return "金额"
        }
    }

    private var categoryFilterLabel: String {
        if filter.categoryIds.count == 1, let id = filter.categoryIds.first,
           let category = categories.first(where: { $0.id == id }) {
            return "分类 \(category.displayName)"
        }
        return "分类 \(filter.categoryIds.count) 项"
    }

    private var tagFilterLabel: String {
        if filter.tagIds.count == 1, let id = filter.tagIds.first,
           let tag = tags.first(where: { $0.id == id }) {
            return "标签 \(tag.name)"
        }
        return "标签 \(filter.tagIds.count) 项"
    }

    private var deleteAlertBinding: Binding<Bool> {
        Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
    }

    private func filterIgnoringKeyword(_ value: SearchFilter) -> SearchFilter {
        var copy = value
        copy.keyword = ""
        return copy
    }

    private func handleFilterChange() async {
        // Typing should settle before querying; changing a chip, range or sort
        // is an explicit command and must not inherit an artificial 180ms wait.
        if didInitialLoad, let previous = lastLoadedFilter,
           previous.keyword != filter.keyword,
           filterIgnoringKeyword(previous) == filterIgnoringKeyword(filter),
           !filter.trimmedKeyword.isEmpty {
            isReloading = true
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard !Task.isCancelled else { return }
        } else if didInitialLoad {
            isReloading = true
        }
        await reloadFirst()
        guard !Task.isCancelled else { return }
        lastLoadedFilter = filter
        didInitialLoad = true
        isLoading = false
        isReloading = false
    }

    private func reloadFirst() async {
        let requestedFilter = filter
        do {
            let page = try await app.transactions.searchAsync(filter: requestedFilter, limit: 80, offset: 0)
            guard !Task.isCancelled, requestedFilter == filter else { return }
            results = page.items
            totalCount = page.totalCount
            incomeMinor = page.incomeMinor
            expenseMinor = page.expenseMinor
            unconverted = page.unconverted
            hasMore = page.hasMore
            errorMessage = nil
        } catch {
            guard !Task.isCancelled else { return }
            if results.isEmpty {
                errorMessage = error.localizedDescription
            } else {
                app.showToast("搜索失败：\(error.localizedDescription)", style: .failure)
            }
        }
    }

    private func loadMore() async {
        guard hasMore, !isLoadingMore else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        let requestedFilter = filter
        let offset = results.count
        do {
            let page = try await app.transactions.searchAsync(
                filter: requestedFilter, limit: 80, offset: offset
            )
            guard !Task.isCancelled, requestedFilter == filter else { return }
            if page.totalCount == totalCount {
                let existing = Set(results.map(\.id))
                results.append(contentsOf: page.items.filter { !existing.contains($0.id) })
                hasMore = page.hasMore
                // Keep the summary from the fresh page in case data changed.
                incomeMinor = page.incomeMinor
                expenseMinor = page.expenseMinor
            } else {
                await reloadFirst()
            }
        } catch {
            guard !Task.isCancelled else { return }
            app.showToast("加载更多失败：\(error.localizedDescription)", style: .failure)
        }
    }

    private func loadLookups() async {
        if let loaded = try? await app.categories.fetchAllAsync() {
            categories = loaded
        }
        if let loaded = try? await app.tags.fetchAllAsync() {
            tags = loaded
        }
        if let bounds = try? await app.transactions.dateRangeAsync() {
            guard !Task.isCancelled else { return }
            allDataStart = bounds.first
            allDataEnd = bounds.last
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
