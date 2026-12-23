import SwiftUI

struct CategoryListView: View {
    @Environment(AppModel.self) private var app

    @State private var allCategories: [CategoryRecord] = []
    @State private var type: TransactionType = .expense
    @State private var collapsedRoots: Set<String> = []
    @State private var loading = true
    @State private var loadError: String?
    @State private var showNewCategory = false
    @State private var editingCategory: CategoryRecord?
    @State private var pendingDeletion: CategoryRecord?
    @State private var showSort = false

    var body: some View {
        Group {
            if loading && allCategories.isEmpty {
                LoadingStateView(label: "正在读取分类…")
            } else if let loadError, allCategories.isEmpty {
                ErrorStateView(message: loadError) { load() }
            } else {
                categoryList
            }
        }
        .navigationTitle("分类管理")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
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
        .task(id: app.dataVersion) { load() }
        .sheet(isPresented: $showNewCategory) {
            NavigationStack {
                CategoryEditorView(type: type)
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
    }

    private var roots: [CategoryRecord] {
        allCategories.filter { $0.type == type && $0.parentId == nil }
            .sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
    }

    private func children(of root: CategoryRecord) -> [CategoryRecord] {
        allCategories.filter { $0.parentId == root.id }
            .sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
    }

    private var categoryList: some View {
        List {
            Section {
                HStack(spacing: 0) {
                    typeButton("支出", .expense)
                    typeButton("收入", .income)
                }
                .padding(3)
                .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
                .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 8, trailing: 16))
                .listRowBackground(Color.clear)
            }

            Section {
                if roots.isEmpty {
                    EmptyStateView(icon: "square.grid.2x2", title: "还没有分类",
                                   message: "新建一个分类后即可开始记账。",
                                   actionTitle: "新建分类") { showNewCategory = true }
                } else {
                    ForEach(roots) { root in
                        let kids = children(of: root)
                        VStack(spacing: 0) {
                            categoryRow(root, isChild: false, childCount: kids.count)
                            if !kids.isEmpty && !collapsedRoots.contains(root.id) {
                                ForEach(kids) { child in
                                    Divider().padding(.leading, 56)
                                    categoryRow(child, isChild: true, childCount: 0)
                                }
                            }
                        }
                        .padding(.vertical, 1)
                    }
                }
            } footer: {
                Text("停用分类不会影响历史账单和统计。已被账单引用的分类不能直接删除，需先迁移或停用。")
            }
        }
        .listStyle(.insetGrouped)
        .refreshable { load() }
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

    private func categoryRow(_ category: CategoryRecord, isChild: Bool, childCount: Int) -> some View {
        HStack(spacing: 6) {
            Button {
                editingCategory = category
            } label: {
                HStack(spacing: 11) {
                    CategoryIcon(category: category, size: isChild ? 32 : 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(category.displayName)
                            .font(isChild ? .subheadline : .body.weight(.medium))
                            .foregroundStyle(category.isActive ? .primary : .secondary)
                            .lineLimit(1)
                        if category.isSystem {
                            Text("系统分类 · 用于承接待分类账单")
                                .font(.caption2).foregroundStyle(.secondary)
                        } else if childCount > 0 {
                            Text(L10n.localized("\(childCount) 个子分类"))
                                .font(.caption2).foregroundStyle(.secondary)
                        } else if isChild, let parentId = category.parentId,
                                  let parent = allCategories.first(where: { $0.id == parentId }) {
                            Text(parent.displayName)
                                .font(.caption2).foregroundStyle(.secondary)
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

            if !isChild && childCount > 0 {
                Button {
                    if collapsedRoots.contains(category.id) { collapsedRoots.remove(category.id) }
                    else { collapsedRoots.insert(category.id) }
                } label: {
                    Image(systemName: collapsedRoots.contains(category.id) ? "chevron.right" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(collapsedRoots.contains(category.id) ? "展开\(category.displayName)" : "折叠\(category.displayName)")
                .accessibilityIdentifier("categories.collapse.\(category.id)")
            }

            Menu {
                Button {
                    editingCategory = category
                } label: {
                    Label("编辑", systemImage: "pencil")
                }
                if !category.isSystem {
                    Button {
                        toggleActive(category)
                    } label: {
                        Label(category.isActive ? "停用" : "启用", systemImage: category.isActive ? "pause.circle" : "play.circle")
                    }
                    Button(role: .destructive) {
                        pendingDeletion = category
                    } label: {
                        Label("删除…", systemImage: "trash")
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.body.weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("更多操作：\(category.displayName)")
            .accessibilityIdentifier("categories.menu.\(category.id)")
        }
        .padding(.leading, isChild ? 20 : 0)
    }

    private func toggleActive(_ category: CategoryRecord) {
        do {
            try app.categories.setActive(id: category.id, isActive: !category.isActive)
            app.dataDidChange()
            app.showSuccessToast(category.isActive ? "已停用分类" : "已启用分类",
                                 once: category.isActive ? .disabledCategory : .enabledCategory)
        } catch {
            app.showToast("操作失败：\(error.localizedDescription)", style: .failure)
        }
    }

    private func load() {
        do {
            allCategories = try app.categories.fetchAll()
            loadError = nil
            loading = false
        } catch {
            if allCategories.isEmpty { loadError = error.localizedDescription }
            loading = false
        }
    }
}
