import SwiftUI

struct CategoryPickerView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let type: TransactionType
    let selectedId: String?
    let onSelect: (CategoryRecord) -> Void

    @State private var categories: [CategoryRecord] = []
    @State private var expanded: Set<String> = []
    @State private var query = ""
    @State private var loading = true
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                if loading {
                    LoadingStateView(label: "正在读取分类…")
                } else if let errorMessage {
                    ErrorStateView(message: errorMessage) { load() }
                } else {
                    categoryList
                }
            }
            .navigationTitle("选择分类 · \(type.title)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink("管理分类") {
                        CategoryListView()
                    }
                    .accessibilityIdentifier("categoryPicker.manage")
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "搜索一级或二级分类")
            .task(id: app.dataVersion) { load() }
        }
    }

    private var categoryList: some View {
        List {
            if query.trimmed.isEmpty {
                ForEach(roots) { root in
                    let children = children(of: root)
                    if children.isEmpty {
                        rootRow(root, isLeaf: true)
                    } else {
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                if expanded.contains(root.id) { expanded.remove(root.id) }
                                else { expanded.insert(root.id) }
                            }
                        } label: {
                            HStack(spacing: 12) {
                                CategoryIcon(category: root, size: 38)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(root.displayName)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(root.isActive ? .primary : .secondary)
                                    Text(L10n.localized("\(children.count) 个子分类"))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: expanded.contains(root.id) ? "chevron.up" : "chevron.down")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(root.displayName)，\(children.count) 个子分类")
                        .accessibilityHint(expanded.contains(root.id) ? "点按折叠" : "点按展开")
                        .accessibilityIdentifier("categoryPicker.root.\(root.id)")
                    }
                    if !children.isEmpty && expanded.contains(root.id) {
                        ForEach(children) { child in
                            leafRow(child)
                                .padding(.leading, 48)
                        }
                    }
                }
            } else {
                let results = searchResults
                if results.isEmpty {
                    EmptyStateView(icon: "magnifyingglass",
                                   title: "没有找到匹配的分类",
                                   message: "试试其他名称，或清除搜索条件。")
                        .listRowSeparator(.hidden)
                } else {
                    ForEach(results) { category in
                        leafRow(category)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private var roots: [CategoryRecord] {
        categories.filter { $0.type == type && $0.parentId == nil }
            .sorted { ($0.sortOrder, $0.displayName) < ($1.sortOrder, $1.displayName) }
    }

    private func children(of root: CategoryRecord) -> [CategoryRecord] {
        categories.filter { $0.parentId == root.id }
            .sorted { ($0.sortOrder, $0.displayName) < ($1.sortOrder, $1.displayName) }
    }

    private var searchResults: [CategoryRecord] {
        let needle = query.trimmed.lowercased()
        guard !needle.isEmpty else { return [] }
        return categories.filter { category in
            guard category.type == type, isSelectable(category) else { return false }
            let parent = category.parentId.flatMap { id in categories.first(where: { $0.id == id }) }
            let haystack = [category.name, category.displayName, parent?.name ?? "", parent?.displayName ?? ""]
                .joined(separator: " ").lowercased()
            return haystack.contains(needle)
        }.sorted { lhs, rhs in
            let leftRoot = rootID(of: lhs) ?? lhs.id
            let rightRoot = rootID(of: rhs) ?? rhs.id
            let leftOrder = categories.first(where: { $0.id == leftRoot })?.sortOrder ?? 0
            let rightOrder = categories.first(where: { $0.id == rightRoot })?.sortOrder ?? 0
            if leftOrder != rightOrder { return leftOrder < rightOrder }
            return lhs.sortOrder < rhs.sortOrder
        }
    }

    private func rootID(of category: CategoryRecord) -> String? {
        if let parentId = category.parentId { return parentId }
        return category.parentId == nil ? nil : category.parentId
    }

    private func isSelectable(_ category: CategoryRecord) -> Bool {
        guard category.isActive else { return false }
        if categories.contains(where: { $0.parentId == category.id }) { return false }
        if let parentId = category.parentId {
            return categories.first(where: { $0.id == parentId })?.isActive == true
        }
        return true
    }

    private func rootRow(_ category: CategoryRecord, isLeaf: Bool) -> some View {
        let selectable = isSelectable(category)
        return Button {
            choose(category)
        } label: {
            HStack(spacing: 12) {
                CategoryIcon(category: category, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(category.displayName)
                        .font(.body.weight(.medium))
                        .foregroundStyle(selectable ? .primary : .secondary)
                    if !category.isActive {
                        Text("已停用")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if selectedId == category.id {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!selectable)
        .accessibilityIdentifier("categoryPicker.row.\(category.id)")
        .listRowBackground(selectedId == category.id ? Color.accentColor.opacity(0.08) : Color(uiColor: .secondarySystemBackground))
    }

    private func leafRow(_ category: CategoryRecord) -> some View {
        let selectable = isSelectable(category)
        let parentName = category.parentId.flatMap { id in categories.first(where: { $0.id == id })?.displayName }
        return Button {
            choose(category)
        } label: {
            HStack(spacing: 12) {
                CategoryIcon(category: category, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(category.displayName)
                        .font(.body)
                        .foregroundStyle(selectable ? .primary : .secondary)
                    if let parentName {
                        Text(L10n.localized("\(parentName)\(category.isActive ? "" : " · 已停用")"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if !category.isActive {
                        Text("已停用").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if selectedId == category.id {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.accentColor)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!selectable)
        .accessibilityIdentifier("categoryPicker.row.\(category.id)")
        .listRowBackground(selectedId == category.id ? Color.accentColor.opacity(0.08) : Color(uiColor: .secondarySystemBackground))
    }

    private func choose(_ category: CategoryRecord) {
        guard isSelectable(category) else { return }
        onSelect(category)
        dismiss()
    }

    private func load() {
        do {
            categories = try app.categories.fetchAll()
            if let selectedId,
               let selected = categories.first(where: { $0.id == selectedId }),
               let parentId = selected.parentId {
                expanded.insert(parentId)
            }
            errorMessage = nil
            loading = false
        } catch {
            if categories.isEmpty { errorMessage = error.localizedDescription }
            loading = false
        }
    }
}
