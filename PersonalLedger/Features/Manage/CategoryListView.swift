import SwiftUI

struct CategoryListView: View {
    @Environment(AppModel.self) private var app

    @State private var allCategories: [CategoryRecord] = []
    @State private var usageStats: [String: CategoryUsageStats] = [:]
    @State private var favoriteIdsByType: [TransactionType: [String]] = [:]
    @State private var visibleRows: [CategoryListRowItem] = []
    @State private var duplicateGroupsCount = 0
    @State private var type: TransactionType = .expense
    @State private var sortMode: ManageCategorySort = .defaultOrder
    @State private var searchQuery = ""
    @State private var collapsedRoots: Set<String> = []
    @State private var loading = true
    @State private var loadError: String?
    @State private var showNewCategory = false
    @State private var newChildParent: CategoryRecord?
    @State private var editingCategory: CategoryRecord?
    @State private var inspectingCategory: CategoryRecord?
    @State private var pendingDeletion: CategoryRecord?
    @State private var actionCategory: CategoryRecord?
    @State private var showSort = false
    @State private var showOrganizer = false

    private struct CategoryListRowItem: Identifiable, Equatable {
        let category: CategoryRecord
        let isChild: Bool
        let childCount: Int
        let subtitle: String?
        let indentChild: Bool
        let canBeFavorite: Bool
        let isFavorite: Bool

        var id: String { category.id }
    }

    private enum ManageCategorySort: String, CaseIterable, Identifiable {
        case defaultOrder
        case byUsage

        var id: String { rawValue }
        var title: String {
            switch self {
            case .defaultOrder: L10n.localized("默认顺序")
            case .byUsage: L10n.localized("按使用笔数")
            }
        }
    }

    var body: some View {
        Group {
            if let loadError, allCategories.isEmpty, !loading {
                ErrorStateView(message: loadError) { Task { await load() } }
            } else {
                categoryList
            }
        }
        .navigationTitle("分类管理")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchQuery, placement: .navigationBarDrawer(displayMode: .automatic),
                    prompt: "搜索分类名称或路径")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("整理") {
                    showOrganizer = true
                }
                .accessibilityLabel("整理分类")
                .accessibilityIdentifier("categories.organize")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showSort = true
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                }
                .accessibilityLabel("拖动排序")
                .accessibilityIdentifier("categories.sort")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showNewCategory = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("新建分类")
                .accessibilityIdentifier("categories.add")
            }
        }
        .task(id: app.dataVersion) { await load() }
        .onAppear { applyCachedSnapshotIfAvailable() }
        .onChange(of: type) { _, _ in rebuildVisibleRows() }
        .onChange(of: sortMode) { _, _ in rebuildVisibleRows() }
        .onChange(of: searchQuery) { _, _ in rebuildVisibleRows() }
        .onChange(of: collapsedRoots) { _, _ in rebuildVisibleRows() }
        .confirmationDialog(
            actionCategory?.displayName ?? "",
            isPresented: Binding(
                get: { actionCategory != nil },
                set: { if !$0 { actionCategory = nil } }
            ),
            titleVisibility: .visible,
            presenting: actionCategory
        ) { category in
            Button("查看账单") {
                actionCategory = nil
                inspectingCategory = category
            }
            Button("编辑") {
                actionCategory = nil
                editingCategory = category
            }
            if !category.isSystem && category.parentId == nil {
                Button("添加子分类") {
                    actionCategory = nil
                    newChildParent = category
                }
            }
            if canFavorite(category) {
                let starred = isFavorite(category)
                Button(starred ? "移出常用" : "设为常用") {
                    actionCategory = nil
                    toggleFavorite(category)
                }
            }
            if !category.isSystem {
                Button(category.isActive ? "停用" : "启用") {
                    actionCategory = nil
                    toggleActive(category)
                }
                Button("删除…", role: .destructive) {
                    actionCategory = nil
                    pendingDeletion = category
                }
            }
            Button("取消", role: .cancel) {
                actionCategory = nil
            }
        }
        .sheet(isPresented: $showNewCategory) {
            NavigationStack {
                CategoryEditorView(type: type)
            }
        }
        .sheet(item: $newChildParent) { parent in
            NavigationStack {
                CategoryEditorView(type: parent.type, initialParentId: parent.id)
            }
        }
        .sheet(item: $editingCategory) { category in
            NavigationStack {
                CategoryEditorView(category: category)
            }
        }
        .sheet(item: $pendingDeletion) { category in
            NavigationStack {
                CategoryDeletionSheet(category: category)
            }
        }
        .sheet(isPresented: $showSort) {
            NavigationStack {
                CategorySortView(type: type)
            }
        }
        .sheet(isPresented: $showOrganizer) {
            NavigationStack {
                CategoryOrganizerView(initialType: type)
            }
        }
        .navigationDestination(item: $inspectingCategory) { category in
            CategoryBillsPreviewView(category: category, allCategories: allCategories)
        }
    }

    private func applyCachedSnapshotIfAvailable() {
        guard allCategories.isEmpty, let cached = app.cachedCategoryListSnapshot() else { return }
        allCategories = cached.categories
        usageStats = cached.usageStats
        favoriteIdsByType = cached.favoriteIdsByType
        loading = false
        loadError = nil
        rebuildVisibleRows()
    }

    /// Rebuilds the flat, virtualized `List` rows and duplicate count in O(N)
    /// once per state change instead of re-scanning all categories inside
    /// `body` for every row on every layout pass.
    private func rebuildVisibleRows() {
        let categoriesForType = allCategories.filter { $0.type == type }
        var byId: [String: CategoryRecord] = Dictionary(minimumCapacity: categoriesForType.count)
        var childrenByParent: [String: [CategoryRecord]] = [:]
        var rootsList: [CategoryRecord] = []
        for category in categoriesForType {
            byId[category.id] = category
            if let parentId = category.parentId {
                childrenByParent[parentId, default: []].append(category)
            } else {
                rootsList.append(category)
            }
        }

        // O(N) effective usage count lookup (direct count for leaves; direct +
        // sum of child counts for parents).
        var effectiveCountById: [String: Int] = Dictionary(minimumCapacity: categoriesForType.count)
        for category in categoriesForType {
            var count = usageStats[category.id]?.transactionCount ?? 0
            if category.parentId == nil, let kids = childrenByParent[category.id] {
                for child in kids {
                    count += usageStats[child.id]?.transactionCount ?? 0
                }
            }
            effectiveCountById[category.id] = count
        }

        duplicateGroupsCount = CategoryRepository.duplicateNameGroups(
            in: allCategories, type: type, stats: usageStats
        ).count

        func makeSubtitle(for category: CategoryRecord, isChild: Bool, childCount: Int) -> String? {
            let usageCount = effectiveCountById[category.id] ?? 0
            if category.isSystem {
                return usageCount > 0
                    ? L10n.localized("系统分类 · \(usageCount) 笔")
                    : L10n.localized("系统分类 · 用于承接待分类账单")
            }
            let created = category.createdDateText()
            let baseSubtitle: String? = {
                if childCount > 0 {
                    return usageCount > 0
                        ? L10n.localized("\(childCount) 个子分类 · \(usageCount) 笔")
                        : L10n.localized("\(childCount) 个子分类")
                }
                if isChild, let parentId = category.parentId, let parent = byId[parentId] {
                    return usageCount > 0
                        ? L10n.localized("\(parent.displayName) · \(usageCount) 笔")
                        : parent.displayName
                }
                if usageCount > 0 {
                    return L10n.localized("\(usageCount) 笔")
                }
                return nil
            }()
            let parts = [baseSubtitle, created.map { L10n.localized("创建于 \($0)") }].compactMap { $0 }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }

        let favoriteSet = Set(favoriteIdsByType[type] ?? [])
        func canRowBeFavorite(_ category: CategoryRecord, childCount: Int) -> Bool {
            guard !category.isSystem, category.isActive, childCount == 0 else { return false }
            if let parentId = category.parentId {
                return byId[parentId]?.isActive ?? false
            }
            return true
        }

        let needle = searchQuery.trimmed
        if !needle.isEmpty {
            let matched = categoriesForType
                .filter { CategoryRepository.matchesQuery(needle, category: $0, byId: byId) }
                .sorted { lhs, rhs in
                    let leftCount = effectiveCountById[lhs.id] ?? 0
                    let rightCount = effectiveCountById[rhs.id] ?? 0
                    if leftCount != rightCount { return leftCount > rightCount }
                    return (lhs.sortOrder, lhs.displayName) < (rhs.sortOrder, rhs.displayName)
                }
            visibleRows = matched.map { category in
                let childCount = category.parentId == nil ? (childrenByParent[category.id]?.count ?? 0) : 0
                let isChild = category.parentId != nil
                return CategoryListRowItem(
                    category: category,
                    isChild: isChild,
                    childCount: childCount,
                    subtitle: makeSubtitle(for: category, isChild: isChild, childCount: childCount),
                    indentChild: false,
                    canBeFavorite: canRowBeFavorite(category, childCount: childCount),
                    isFavorite: favoriteSet.contains(category.id)
                )
            }
            return
        }

        rootsList.sort { lhs, rhs in
            if sortMode == .byUsage {
                let leftCount = effectiveCountById[lhs.id] ?? 0
                let rightCount = effectiveCountById[rhs.id] ?? 0
                if leftCount != rightCount { return leftCount > rightCount }
            }
            return (lhs.sortOrder, lhs.name) < (rhs.sortOrder, rhs.name)
        }

        var flatRows: [CategoryListRowItem] = []
        flatRows.reserveCapacity(categoriesForType.count)
        for root in rootsList {
            var kids = childrenByParent[root.id] ?? []
            if !kids.isEmpty {
                kids.sort { lhs, rhs in
                    if sortMode == .byUsage {
                        let leftCount = effectiveCountById[lhs.id] ?? 0
                        let rightCount = effectiveCountById[rhs.id] ?? 0
                        if leftCount != rightCount { return leftCount > rightCount }
                    }
                    return (lhs.sortOrder, lhs.name) < (rhs.sortOrder, rhs.name)
                }
            }
            flatRows.append(CategoryListRowItem(
                category: root,
                isChild: false,
                childCount: kids.count,
                subtitle: makeSubtitle(for: root, isChild: false, childCount: kids.count),
                indentChild: true,
                canBeFavorite: canRowBeFavorite(root, childCount: kids.count),
                isFavorite: favoriteSet.contains(root.id)
            ))
            if !kids.isEmpty && !collapsedRoots.contains(root.id) {
                for child in kids {
                    flatRows.append(CategoryListRowItem(
                        category: child,
                        isChild: true,
                        childCount: 0,
                        subtitle: makeSubtitle(for: child, isChild: true, childCount: 0),
                        indentChild: true,
                        canBeFavorite: canRowBeFavorite(child, childCount: 0),
                        isFavorite: favoriteSet.contains(child.id)
                    ))
                }
            }
        }
        visibleRows = flatRows
    }

    private var categoryList: some View {
        List {
            Section {
                VStack(spacing: 8) {
                    HStack(spacing: 0) {
                        typeButton("支出", .expense)
                        typeButton("收入", .income)
                    }
                    .padding(3)
                    .background(Color(uiColor: .secondarySystemBackground), in: Capsule())

                    HStack(spacing: 8) {
                        HStack(spacing: 2) {
                            ForEach(ManageCategorySort.allCases) { mode in
                                let selected = sortMode == mode
                                Button {
                                    sortMode = mode
                                } label: {
                                    Text(mode.title)
                                        .font(.caption.weight(selected ? .semibold : .regular))
                                        .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(selected ? Color.accentColor.opacity(0.13) : Color.clear,
                                                    in: Capsule())
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("categories.sortMode.\(mode.rawValue)")
                            }
                        }
                        .padding(3)
                        .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
                        Spacer(minLength: 4)
                        if duplicateGroupsCount > 0 {
                            Button {
                                showOrganizer = true
                            } label: {
                                Text(L10n.localized("\(duplicateGroupsCount) 组同名 · 去整理"))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color.orange)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(Color.orange.opacity(0.12), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("categories.duplicatesBanner")
                        }
                    }
                }
                .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 8, trailing: 16))
                .listRowBackground(Color.clear)
            }

            if !searchQuery.trimmed.isEmpty {
                Section {
                    if visibleRows.isEmpty {
                        EmptyStateView(icon: "magnifyingglass",
                                       title: "没有找到匹配的分类",
                                       message: "试试其他名称或路径关键词。")
                    } else {
                        ForEach(visibleRows) { item in
                            categoryRow(item)
                        }
                    }
                }
                .listRowBackground(Color.ledgerCard)
            } else {
                Section {
                    if loading && visibleRows.isEmpty {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("正在读取分类…")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 24)
                    } else if visibleRows.isEmpty {
                        EmptyStateView(icon: "square.grid.2x2", title: "还没有分类",
                                       message: "新建一个分类后即可开始记账。",
                                       actionTitle: "新建分类") { showNewCategory = true }
                    } else {
                        ForEach(visibleRows) { item in
                            categoryRow(item)
                        }
                    }
                } footer: {
                    Text("停用分类不会影响历史账单和统计。已被账单引用的分类不能直接删除，需先迁移或停用。")
                }
                .listRowBackground(Color.ledgerCard)
            }
        }
        .ledgerGroupedList()
        .refreshable { await load(forceRefresh: true) }
    }

    private func typeButton(_ title: String, _ value: TransactionType) -> some View {
        let selected = type == value
        return Button {
            type = value
        } label: {
            Text(L10n.localized(title))
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? value.tint : Color.secondary)
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(selected ? value.softTint : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("categories.type.\(value.rawValue)")
    }

    private func categoryRow(_ item: CategoryListRowItem) -> some View {
        let category = item.category
        let isChild = item.isChild
        let childCount = item.childCount
        let indentChild = item.indentChild
        return HStack(spacing: 6) {
            Button {
                editingCategory = category
            } label: {
                HStack(spacing: 11) {
                    CategoryIcon(category: category, size: isChild ? 30 : 34)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(category.displayName)
                                .font(isChild ? .subheadline : .subheadline.weight(.medium))
                                .foregroundStyle(category.isActive ? .primary : .secondary)
                                .lineLimit(1)
                            if item.isFavorite {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.orange)
                                    .accessibilityLabel("常用分类")
                            }
                        }
                        if let subtitle = item.subtitle {
                            Text(subtitle)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 4)
                    if !category.isActive {
                        Text("已停用")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color(uiColor: .tertiarySystemFill), in: Capsule())
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("categories.row.\(category.id)")

            if !isChild && childCount > 0 && indentChild {
                Button {
                    if collapsedRoots.contains(category.id) { collapsedRoots.remove(category.id) }
                    else { collapsedRoots.insert(category.id) }
                } label: {
                    Image(systemName: collapsedRoots.contains(category.id) ? "chevron.right" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(collapsedRoots.contains(category.id) ? "展开\(category.displayName)" : "折叠\(category.displayName)")
                .accessibilityIdentifier("categories.collapse.\(category.id)")
            }

            Button {
                actionCategory = category
            } label: {
                Image(systemName: "ellipsis")
                    .font(.body.weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("更多操作：\(category.displayName)")
            .accessibilityIdentifier("categories.menu.\(category.id)")
        }
        .padding(.leading, (isChild && indentChild) ? 20 : 0)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !category.isSystem {
                // Do not use `role: .destructive` here: tapping presents a
                // confirmation sheet instead of removing the row immediately,
                // and UIKit's destructive contextual action crashes iOS 26
                // UICollectionView with an invalid section item count.
                Button {
                    pendingDeletion = category
                } label: {
                    Label("删除", systemImage: "trash")
                }
                .tint(.red)
                Button {
                    toggleActive(category)
                } label: {
                    Label(category.isActive ? "停用" : "启用",
                          systemImage: category.isActive ? "eye.slash" : "eye")
                }
                .tint(category.isActive ? .orange : .green)
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if !category.isSystem {
                if item.canBeFavorite {
                    Button {
                        toggleFavorite(category)
                    } label: {
                        Label(item.isFavorite ? "移出常用" : "设为常用",
                              systemImage: item.isFavorite ? "star.slash" : "star.fill")
                    }
                    .tint(.orange)
                }
                if !isChild {
                    Button {
                        newChildParent = category
                    } label: {
                        Label("加子分类", systemImage: "folder.badge.plus")
                    }
                    .tint(.accentColor)
                }
            }
        }
        .contextMenu {
            Button {
                inspectingCategory = category
            } label: {
                Label("查看账单", systemImage: "list.bullet.rectangle")
            }
            Button {
                editingCategory = category
            } label: {
                Label("编辑", systemImage: "pencil")
            }
            if !isChild && !category.isSystem {
                Button {
                    newChildParent = category
                } label: {
                    Label("添加子分类", systemImage: "folder.badge.plus")
                }
            }
            if item.canBeFavorite {
                Button {
                    toggleFavorite(category)
                } label: {
                    Label(item.isFavorite ? "移出常用" : "设为常用",
                          systemImage: item.isFavorite ? "star.slash" : "star.fill")
                }
            }
            if !category.isSystem {
                Button {
                    toggleActive(category)
                } label: {
                    Label(category.isActive ? "停用" : "启用",
                          systemImage: category.isActive ? "eye.slash" : "eye")
                }
                Button(role: .destructive) {
                    pendingDeletion = category
                } label: {
                    Label("删除…", systemImage: "trash")
                }
            }
        }
    }

    private func canFavorite(_ category: CategoryRecord) -> Bool {
        guard !category.isSystem, category.isActive else { return false }
        if allCategories.contains(where: { $0.parentId == category.id }) { return false }
        if let parentId = category.parentId {
            return allCategories.first(where: { $0.id == parentId })?.isActive ?? false
        }
        return true
    }

    private func isFavorite(_ category: CategoryRecord) -> Bool {
        (favoriteIdsByType[category.type] ?? []).contains(category.id)
    }

    private func toggleFavorite(_ category: CategoryRecord) {
        var current = favoriteIdsByType[category.type] ?? []
        let removing = current.contains(category.id)
        if removing {
            current.removeAll { $0 == category.id }
        } else {
            if current.count >= 5 {
                app.showToast("常用分类最多 5 个，请先移出一个。", style: .warning)
                return
            }
            current.append(category.id)
        }
        do {
            try app.categories.updatePins(type: category.type, ids: current)
            favoriteIdsByType[category.type] = current
            app.categoryDataDidChange()
            app.showSuccessToast(removing ? "已移出常用分类" : "已设为常用分类",
                                 once: .updatedFavorites)
            rebuildVisibleRows()
        } catch {
            app.showToast("操作失败：\(error.localizedDescription)", style: .failure)
        }
    }

    private func toggleActive(_ category: CategoryRecord) {
        do {
            try app.categories.setActive(id: category.id, isActive: !category.isActive)
            app.categoryDataDidChange()
            app.showSuccessToast(category.isActive ? "已停用分类" : "已启用分类",
                                 once: category.isActive ? .disabledCategory : .enabledCategory)
        } catch {
            app.showToast("操作失败：\(error.localizedDescription)", style: .failure)
        }
    }

    private func load(forceRefresh: Bool = false) async {
        let requestedVersion = app.dataVersion
        if !forceRefresh, let cached = app.cachedCategoryListSnapshot() {
            allCategories = cached.categories
            usageStats = cached.usageStats
            favoriteIdsByType = cached.favoriteIdsByType
            loadError = nil
            loading = false
            rebuildVisibleRows()
            return
        }
        do {
            let snapshot = try await app.categories.fetchCategoryListSnapshotAsync()
            guard !Task.isCancelled else { return }
            app.storeCategoryListSnapshot(snapshot, forVersion: requestedVersion)
            allCategories = snapshot.categories
            usageStats = snapshot.usageStats
            favoriteIdsByType = snapshot.favoriteIdsByType
            loadError = nil
            loading = false
            rebuildVisibleRows()
        } catch {
            guard !Task.isCancelled else { return }
            if allCategories.isEmpty { loadError = error.localizedDescription }
            loading = false
        }
    }
}

// MARK: - 轻量分类整理助手

/// Surfaces duplicate-name conflicts, high-frequency categories and unused
/// leaves so large imported category trees can be tidied one confirmed merge
/// at a time. Never merges or deactivates automatically.
private struct CategoryBillsPreviewView: View {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router

    let category: CategoryRecord
    let allCategories: [CategoryRecord]

    @State private var items: [TransactionDetails] = []
    @State private var totalCount = 0
    @State private var incomeMinor: Int64 = 0
    @State private var expenseMinor: Int64 = 0
    @State private var unconverted: [UnconvertedCurrencyBucket] = []
    @State private var hasMore = false
    @State private var loading = true
    @State private var isLoadingMore = false
    @State private var loadError: String?
    @State private var editingTransactionId: String?
    @State private var pendingDelete: TransactionDetails?

    private let pageSize = 60

    private var categoryById: [String: CategoryRecord] {
        Dictionary(uniqueKeysWithValues: allCategories.map { ($0.id, $0) })
    }

    private var fullPath: String {
        CategoryRepository.fullPath(of: category, byId: categoryById)
    }

    private var childCategories: [CategoryRecord] {
        guard category.parentId == nil else { return [] }
        return allCategories.filter { $0.parentId == category.id }
    }

    private var matchingCategoryIds: Set<String> {
        var ids: Set<String> = [category.id]
        for child in childCategories {
            ids.insert(child.id)
        }
        return ids
    }

    private var totalDisplayAmount: String {
        let minor = category.type == .income ? incomeMinor : expenseMinor
        return Money.plain(minor, type: category.type)
    }

    var body: some View {
        Group {
            if loading && items.isEmpty {
                LoadingStateView(label: "正在读取账单…")
            } else if let loadError, items.isEmpty {
                ErrorStateView(message: loadError) { Task { await reloadFirst() } }
            } else {
                contentList
            }
        }
        .navigationTitle(category.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .background(Color.ledgerCanvas.ignoresSafeArea())
        .navigationDestination(item: $editingTransactionId) { id in
            EntryEditorView(mode: .edit(id))
                .id("cat-preview-edit-\(id)")
        }
        .task(id: app.dataVersion) { await reloadFirst() }
        .alert("删除这笔账单？", isPresented: Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        ), presenting: pendingDelete) { detail in
            Button("取消", role: .cancel) { pendingDelete = nil }
            Button("删除", role: .destructive) { delete(detail) }
        } message: { _ in
            Text("删除后将从收支记录及相关统计中移除。")
        }
    }

    private var contentList: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        CategoryIcon(category: category, size: 42)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(fullPath)
                                .font(.headline)
                                .lineLimit(2)
                                .accessibilityIdentifier("categoryBills.path")
                            let subtitleParts: [String] = [
                                category.type.title,
                                childCategories.isEmpty ? nil : L10n.localized("含 \(childCategories.count) 个子分类"),
                                category.createdDateText().map { L10n.localized("创建于 \($0)") }
                            ].compactMap { $0 }
                            Text(subtitleParts.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(totalDisplayAmount)
                            .font(.title3.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(category.type.tint)
                        Text(L10n.localized("共 \(totalCount) 笔"))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("categoryBills.count")
                        Spacer(minLength: 0)
                    }
                    if !unconverted.isEmpty {
                        UnconvertedCurrencySummary(buckets: unconverted)
                    }
                    if totalCount > 0 {
                        Text("点按任意账单可直接修改，点左上角返回继续整理分类。")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
                .listRowBackground(Color.ledgerHeroSurface)
            }

            if items.isEmpty {
                Section {
                    EmptyStateView(
                        icon: "tray",
                        title: "这个分类还没有记账记录",
                        message: "点左上角返回即可继续整理分类。"
                    )
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            } else {
                Section("分类账单明细") {
                    ForEach(items) { detail in
                        Button {
                            editingTransactionId = detail.transaction.id
                        } label: {
                            TransactionRowView(detail: detail)
                        }
                        .buttonStyle(.plain)
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                        .listRowBackground(Color.ledgerCard)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button {
                                pendingDelete = detail
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                            .tint(.red)
                            Button {
                                editingTransactionId = detail.transaction.id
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
                        .accessibilityIdentifier("categoryBills.row.\(detail.transaction.id)")
                    }
                    if hasMore {
                        HStack {
                            Spacer()
                            ProgressView()
                            Spacer()
                        }
                        .padding(.vertical, 8)
                        .listRowBackground(Color.clear)
                        .onAppear { Task { await loadMore() } }
                        .id("categoryBills.loadMore.\(items.count)")
                    }
                }
            }
        }
        .ledgerGroupedList()
        .refreshable { await reloadFirst() }
    }

    private func reloadFirst() async {
        let filter = SearchFilter(categoryIds: matchingCategoryIds, sort: .dateDesc)
        do {
            let page = try await app.transactions.searchAsync(filter: filter, limit: pageSize, offset: 0)
            guard !Task.isCancelled else { return }
            items = page.items
            totalCount = page.totalCount
            incomeMinor = page.incomeMinor
            expenseMinor = page.expenseMinor
            unconverted = page.unconverted
            hasMore = page.hasMore
            loadError = nil
            loading = false
        } catch {
            guard !Task.isCancelled else { return }
            if items.isEmpty { loadError = error.localizedDescription }
            loading = false
        }
    }

    private func loadMore() async {
        guard hasMore, !isLoadingMore else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        let filter = SearchFilter(categoryIds: matchingCategoryIds, sort: .dateDesc)
        do {
            let page = try await app.transactions.searchAsync(filter: filter, limit: pageSize, offset: items.count)
            guard !Task.isCancelled else { return }
            let existing = Set(items.map(\.id))
            items.append(contentsOf: page.items.filter { !existing.contains($0.id) })
            totalCount = page.totalCount
            hasMore = page.hasMore
        } catch {
            guard !Task.isCancelled else { return }
            app.showToast("加载更多失败：\(error.localizedDescription)", style: .failure)
        }
    }

    private func delete(_ detail: TransactionDetails) {
        pendingDelete = nil
        do {
            try app.transactions.delete(id: detail.transaction.id)
            app.categoryDataDidChange()
            app.showSuccessToast("已删除账单", once: .deletedTransaction)
        } catch {
            app.showToast("删除失败：\(error.localizedDescription)", style: .failure)
        }
    }
}

struct CategoryOrganizerView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var type: TransactionType
    @State private var allCategories: [CategoryRecord] = []
    @State private var usageStats: [String: CategoryUsageStats] = [:]
    @State private var loading = true
    @State private var errorMessage: String?
    @State private var pendingMergeGroup: DuplicateCategoryNameGroup?
    @State private var pendingDeleteUnused: CategoryRecord?

    init(initialType: TransactionType = .expense) {
        _type = State(initialValue: initialType)
    }

    private var categoryById: [String: CategoryRecord] {
        Dictionary(uniqueKeysWithValues: allCategories.map { ($0.id, $0) })
    }

    private var duplicateGroups: [DuplicateCategoryNameGroup] {
        CategoryRepository.duplicateNameGroups(in: allCategories, type: type, stats: usageStats)
    }

    private var topUsedCategories: [CategoryRecord] {
        allCategories
            .filter { $0.type == type && !$0.isSystem && !hasChildren($0) }
            .filter { (usageStats[$0.id]?.transactionCount ?? 0) > 0 }
            .sorted { lhs, rhs in
                let leftCount = usageStats[lhs.id]?.transactionCount ?? 0
                let rightCount = usageStats[rhs.id]?.transactionCount ?? 0
                if leftCount != rightCount { return leftCount > rightCount }
                let leftLast = usageStats[lhs.id]?.lastUsedDate ?? ""
                let rightLast = usageStats[rhs.id]?.lastUsedDate ?? ""
                if leftLast != rightLast { return leftLast > rightLast }
                return (lhs.sortOrder, lhs.displayName) < (rhs.sortOrder, rhs.displayName)
            }
            .prefix(20)
            .map { $0 }
    }

    private var unusedLeafCategories: [CategoryRecord] {
        allCategories
            .filter { $0.type == type && !$0.isSystem && !hasChildren($0) }
            .filter { (usageStats[$0.id]?.transactionCount ?? 0) == 0 }
            .sorted { ($0.sortOrder, $0.displayName) < ($1.sortOrder, $1.displayName) }
    }

    private func hasChildren(_ category: CategoryRecord) -> Bool {
        allCategories.contains { $0.parentId == category.id }
    }

    private func isSelectableTargetLeaf(_ category: CategoryRecord) -> Bool {
        guard category.isActive, !category.isSystem, !hasChildren(category) else { return false }
        if let parentId = category.parentId {
            return categoryById[parentId]?.isActive == true
        }
        return true
    }

    private func canMergeWithinGroup(_ group: DuplicateCategoryNameGroup) -> Bool {
        let sources = group.categories.filter { !hasChildren($0) }
        let targets = group.categories.filter { isSelectableTargetLeaf($0) }
        return sources.contains { src in targets.contains { $0.id != src.id } }
    }

    var body: some View {
        Group {
            if loading && allCategories.isEmpty {
                LoadingStateView(label: "正在分析分类使用情况…")
            } else if let errorMessage, allCategories.isEmpty {
                ErrorStateView(message: errorMessage) { load() }
            } else {
                organizerList
            }
        }
        .navigationTitle("整理分类")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("完成") { dismiss() }
                    .accessibilityIdentifier("organizer.close")
            }
        }
        .task(id: app.dataVersion) { load() }
        .sheet(item: $pendingMergeGroup) { group in
            NavigationStack {
                DuplicateCategoryMergeSheet(
                    group: group,
                    allCategories: allCategories,
                    usageStats: usageStats
                )
            }
        }
        .confirmationDialog("删除未使用的分类？",
                            isPresented: Binding(
                                get: { pendingDeleteUnused != nil },
                                set: { if !$0 { pendingDeleteUnused = nil } }
                            ),
                            presenting: pendingDeleteUnused) { category in
            Button("删除", role: .destructive) { deleteUnused(category) }
            Button("取消", role: .cancel) { pendingDeleteUnused = nil }
        } message: { category in
            Text(L10n.localized("「\(CategoryRepository.fullPath(of: category, byId: categoryById))」当前没有关联账单，删除后不可恢复。"))
        }
    }

    private var organizerList: some View {
        List {
            Section {
                HStack(spacing: 0) {
                    organizerTypeButton("支出", .expense)
                    organizerTypeButton("收入", .income)
                }
                .padding(3)
                .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
                .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 8, trailing: 16))
                .listRowBackground(Color.clear)
            }

            Section {
                if duplicateGroups.isEmpty {
                    Label("当前没有同名分类冲突", systemImage: "checkmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(Color.accentColor)
                        .accessibilityIdentifier("organizer.duplicates.empty")
                } else {
                    ForEach(Array(duplicateGroups.enumerated()), id: \.element.id) { index, group in
                        duplicateGroupCard(group, index: index)
                    }
                }
            } header: {
                Text(duplicateGroups.isEmpty
                     ? L10n.localized("同名分类")
                     : L10n.localized("同名分类（\(duplicateGroups.count) 组）"))
            } footer: {
                Text("仅按相同名称列出供你核对，绝不自动合并；确认合并时会把原分类的账单安全迁移到目标分类。")
            }

            if !topUsedCategories.isEmpty {
                Section("高频分类（按使用笔数）") {
                    ForEach(topUsedCategories) { category in
                        organizerStatRow(category)
                    }
                }
            }

            Section {
                if unusedLeafCategories.isEmpty {
                    Text("没有从未使用的末级分类。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(unusedLeafCategories) { category in
                        unusedRow(category)
                    }
                }
            } header: {
                Text(L10n.localized("从未使用（\(unusedLeafCategories.count) 个）"))
            } footer: {
                Text("仅列出 0 笔账单的末级分类，可按需逐个停用或删除。")
            }
        }
        .listStyle(.insetGrouped)
        .refreshable { load() }
    }

    private func organizerTypeButton(_ title: String, _ value: TransactionType) -> some View {
        let selected = type == value
        return Button {
            type = value
        } label: {
            Text(L10n.localized(title))
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? value.tint : Color.secondary)
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(selected ? value.softTint : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("organizer.type.\(value.rawValue)")
    }

    private func duplicateGroupCard(_ group: DuplicateCategoryNameGroup, index: Int) -> some View {
        let mergeable = canMergeWithinGroup(group)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(group.displayName)
                    .font(.headline)
                Spacer(minLength: 8)
                Text(L10n.localized("\(group.categories.count) 项 · 共 \(group.totalTransactions) 笔"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(group.categories) { item in
                let path = CategoryRepository.fullPath(of: item, byId: categoryById)
                let stats = usageStats[item.id] ?? .zero
                let kidsCount = allCategories.filter { $0.parentId == item.id }.count
                HStack(spacing: 10) {
                    CategoryIcon(category: item, size: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.parentId == nil
                             ? L10n.localized("\(path)（一级）")
                             : path)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(item.isActive ? .primary : .secondary)
                        HStack(spacing: 6) {
                            Text(L10n.localized("\(stats.transactionCount) 笔"))
                            if let last = stats.lastUsedDate {
                                Text(L10n.localized("最近 \(last)"))
                            }
                            if kidsCount > 0 {
                                Text(L10n.localized("含 \(kidsCount) 个子分类"))
                                    .foregroundStyle(.orange)
                            }
                            if !item.isActive {
                                Text("已停用")
                            }
                        }
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
            }
            if mergeable {
                Button {
                    pendingMergeGroup = group
                } label: {
                    Label("选择合并方向…", systemImage: "arrow.triangle.merge")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("organizer.mergeGroup.\(index)")
            } else {
                Text("组内包含带子分类的一级分类，请先在「分类管理」中处理子分类。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("organizer.duplicateGroup.\(index)")
    }

    private func organizerStatRow(_ category: CategoryRecord) -> some View {
        let stats = usageStats[category.id] ?? .zero
        let path = CategoryRepository.fullPath(of: category, byId: categoryById)
        return HStack(spacing: 10) {
            CategoryIcon(category: category, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(path)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(category.isActive ? .primary : .secondary)
                if let last = stats.lastUsedDate {
                    Text(L10n.localized("最近使用 \(last)"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            Text(L10n.localized("\(stats.transactionCount) 笔"))
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }

    private func unusedRow(_ category: CategoryRecord) -> some View {
        let path = CategoryRepository.fullPath(of: category, byId: categoryById)
        return HStack(spacing: 10) {
            CategoryIcon(category: category, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(path)
                    .font(.subheadline)
                    .foregroundStyle(category.isActive ? .primary : .secondary)
                if !category.isActive {
                    Text("已停用")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if category.isActive {
                Button("停用") {
                    deactivateUnused(category)
                }
                .font(.caption.weight(.medium))
                .buttonStyle(.bordered)
                .accessibilityIdentifier("organizer.unused.deactivate.\(category.id)")
            }
            Button("删除", role: .destructive) {
                pendingDeleteUnused = category
            }
            .font(.caption.weight(.medium))
            .buttonStyle(.bordered)
            .accessibilityIdentifier("organizer.unused.delete.\(category.id)")
        }
    }

    private func deactivateUnused(_ category: CategoryRecord) {
        do {
            try app.categories.setActive(id: category.id, isActive: false)
            app.dataDidChange()
            app.showSuccessToast("已停用分类", once: .disabledCategory)
            load()
        } catch {
            app.showToast("操作失败：\(error.localizedDescription)", style: .failure)
        }
    }

    private func deleteUnused(_ category: CategoryRecord) {
        do {
            try app.categories.delete(id: category.id)
            pendingDeleteUnused = nil
            app.dataDidChange()
            app.showSuccessToast("已删除分类", once: .deletedCategory)
            load()
        } catch {
            app.showToast("删除失败：\(error.localizedDescription)", style: .failure)
        }
    }

    private func load() {
        do {
            allCategories = try app.categories.fetchAll()
            usageStats = (try? app.categories.fetchUsageStats()) ?? [:]
            errorMessage = nil
            loading = false
        } catch {
            errorMessage = error.localizedDescription
            loading = false
        }
    }
}

private struct DuplicateCategoryMergeSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let group: DuplicateCategoryNameGroup
    let allCategories: [CategoryRecord]
    let usageStats: [String: CategoryUsageStats]

    @State private var sourceId: String
    @State private var targetId: String
    @State private var isMerging = false
    @State private var actionError: String?

    init(group: DuplicateCategoryNameGroup,
         allCategories: [CategoryRecord],
         usageStats: [String: CategoryUsageStats]) {
        self.group = group
        self.allCategories = allCategories
        self.usageStats = usageStats

        let hasKids: (CategoryRecord) -> Bool = { cat in
            allCategories.contains { $0.parentId == cat.id }
        }
        let byId = Dictionary(uniqueKeysWithValues: allCategories.map { ($0.id, $0) })
        let validTargets = group.categories.filter { cat in
            guard cat.isActive, !cat.isSystem, !hasKids(cat) else { return false }
            if let parentId = cat.parentId { return byId[parentId]?.isActive == true }
            return true
        }
        let validSources = group.categories.filter { !hasKids($0) }
        // Default suggestion: keep the higher-usage target and merge the lower-usage source.
        let defaultTarget = validTargets.first?.id ?? ""
        let defaultSource = validSources.reversed().first(where: { $0.id != defaultTarget })?.id ?? ""
        _targetId = State(initialValue: defaultTarget)
        _sourceId = State(initialValue: defaultSource)
    }

    private var byId: [String: CategoryRecord] {
        Dictionary(uniqueKeysWithValues: allCategories.map { ($0.id, $0) })
    }

    private var validSources: [CategoryRecord] {
        group.categories.filter { cat in !allCategories.contains { $0.parentId == cat.id } }
    }

    private var validTargets: [CategoryRecord] {
        group.categories.filter { cat in
            guard cat.isActive, !cat.isSystem,
                  !allCategories.contains(where: { $0.parentId == cat.id }) else { return false }
            if let parentId = cat.parentId { return byId[parentId]?.isActive == true }
            return true
        }
    }

    private var sourceCategory: CategoryRecord? { byId[sourceId] }
    private var targetCategory: CategoryRecord? { byId[targetId] }
    private var canConfirm: Bool {
        !sourceId.isEmpty && !targetId.isEmpty && sourceId != targetId && !isMerging
    }

    var body: some View {
        Form {
            Section("要被合并并删除的分类") {
                ForEach(validSources) { item in
                    selectionRow(item, selected: sourceId == item.id) {
                        sourceId = item.id
                        if targetId == item.id {
                            targetId = validTargets.first(where: { $0.id != item.id })?.id ?? ""
                        }
                    }
                    .accessibilityIdentifier("organizer.merge.source.\(item.id)")
                }
            }

            Section("要保留并接收账单的目标分类") {
                ForEach(validTargets.filter { $0.id != sourceId }) { item in
                    selectionRow(item, selected: targetId == item.id) {
                        targetId = item.id
                    }
                    .accessibilityIdentifier("organizer.merge.target.\(item.id)")
                }
            }

            if let source = sourceCategory, let target = targetCategory, source.id != target.id {
                let count = usageStats[source.id]?.transactionCount ?? 0
                Section("确认影响") {
                    Text(L10n.localized("将把「\(label(for: source))」的 \(count) 笔账单迁移到「\(label(for: target))」，然后删除「\(label(for: source))」。原账单金额、日期、标签与备注均不变。"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("确认合并", role: .destructive) {
                        performMerge(source: source, target: target)
                    }
                    .disabled(!canConfirm)
                    .accessibilityIdentifier("organizer.merge.confirm")
                }
            }

            if let actionError {
                Section {
                    Text(actionError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("合并同名分类")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
                    .accessibilityIdentifier("organizer.merge.cancel")
            }
        }
    }

    private func label(for category: CategoryRecord) -> String {
        let path = CategoryRepository.fullPath(of: category, byId: byId)
        return category.parentId == nil ? L10n.localized("\(path)（一级）") : path
    }

    private func selectionRow(_ item: CategoryRecord, selected: Bool,
                              action: @escaping () -> Void) -> some View {
        let stats = usageStats[item.id] ?? .zero
        return Button(action: action) {
            HStack(spacing: 10) {
                CategoryIcon(category: item, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(label(for: item))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(stats.lastUsedDate.map { L10n.localized("\(stats.transactionCount) 笔 · 最近 \($0)") }
                         ?? L10n.localized("\(stats.transactionCount) 笔"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.accentColor)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func performMerge(source: CategoryRecord, target: CategoryRecord) {
        guard canConfirm else { return }
        isMerging = true
        defer { isMerging = false }
        do {
            try app.categories.migrateAndDelete(sourceId: source.id, targetId: target.id)
            app.dataDidChange()
            app.showSuccessToast("已迁移引用并删除「\(source.displayName)」",
                                 once: .deletedCategory)
            dismiss()
        } catch {
            actionError = error.localizedDescription
        }
    }
}
