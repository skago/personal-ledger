import SwiftUI

struct FavoriteCategoriesEditorView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var type: TransactionType = .expense
    @State private var allCategories: [CategoryRecord] = []
    @State private var selectedByType: [TransactionType: [String]] = [:]
    @State private var loading = true
    @State private var loadError: String?
    @State private var saveError: String?
    @State private var isSaving = false

    private var byId: [String: CategoryRecord] {
        Dictionary(uniqueKeysWithValues: allCategories.map { ($0.id, $0) })
    }

    private var selectable: [CategoryRecord] {
        CategoryRepository.orderedSelectableLeaves(allCategories)
            .filter { !$0.isSystem && $0.type == type }
    }

    private var selectedIds: [String] { selectedByType[type] ?? [] }

    private var addable: [CategoryRecord] {
        let selected = Set(selectedIds)
        return selectable.filter { !selected.contains($0.id) }
    }

    var body: some View {
        Group {
            if loading && allCategories.isEmpty {
                LoadingStateView(label: "正在读取分类…")
            } else if let loadError, allCategories.isEmpty {
                ErrorStateView(message: loadError) { load() }
            } else {
                editor
            }
        }
        .navigationTitle("常用分类")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("取消") { dismiss() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("保存") { save() }
                    .fontWeight(.semibold)
                    .disabled(isSaving)
                    .accessibilityIdentifier("favorites.save")
            }
        }
        .task { load() }
    }

    private var editor: some View {
        List {
            Section {
                HStack(spacing: 8) {
                    typeButton("支出常用", type: .expense, id: "favorites.type.expense")
                    typeButton("收入常用", type: .income, id: "favorites.type.income")
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowBackground(Color.clear)
            } footer: {
                Text("支出与收入各维护一套常用分类，互不影响；切换类型会自动显示对应配置。")
            }

            Section {
                if selectedIds.isEmpty {
                    Text(L10n.localized("还没有\(type.title)常用分类，可从下方添加。"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(selectedIds, id: \.self) { id in
                        selectedRow(id)
                    }
                    .onMove(perform: moveSelected)
                }
            } header: {
                HStack {
                    Text(L10n.localized("\(type.title)常用 · 已选 \(selectedIds.count) / 5"))
                    Spacer()
                    Text("长按拖动排序")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("最多保留 5 个，也可以留空。记一笔时会在对应收支类型顶部显示。")
            }

            Section {
                if selectedIds.count >= 5 {
                    Text("已选满 5 个。先移除一个，再把新的分类加入常用。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else if addable.isEmpty {
                    Text("没有更多可添加的分类了。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(addable) { category in
                        addRow(category)
                    }
                }
            } header: {
                Text(L10n.localized("添加\(type.title)常用分类"))
            } footer: {
                if let saveError {
                    Text(L10n.localized(saveError))
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("favorites.error")
                } else {
                    Text("这里只列出该类型下可用于新记账的末级分类。新增、改名、图标或停用分类请到「分类管理」。")
                }
            }
        }
        .listStyle(.insetGrouped)
        .environment(\.editMode, .constant(.active))
    }

    private func typeButton(_ title: String, type: TransactionType, id: String) -> some View {
        let selected = self.type == type
        return Button {
            self.type = type
            saveError = nil
        } label: {
            Text(L10n.localized(title))
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? type.tint : Color.secondary)
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(selected ? type.softTint : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private func selectedRow(_ id: String) -> some View {
        let category = byId[id]
        return HStack(spacing: 10) {
            if let category {
                CategoryIcon(category: category, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(category.displayName).font(.subheadline)
                    Text(pathLabel(category)).font(.caption2).foregroundStyle(.secondary)
                }
            } else {
                Text("无效分类").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                remove(id)
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Color.red)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("移除 \((category?.displayName ?? "分类"))")
            .accessibilityIdentifier("favorites.remove.\(id)")
        }
        .padding(.vertical, 1)
    }

    private func addRow(_ category: CategoryRecord) -> some View {
        Button {
            guard (selectedByType[type] ?? []).count < 5 else { return }
            selectedByType[type, default: []].append(category.id)
        } label: {
            HStack(spacing: 10) {
                CategoryIcon(category: category, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(category.displayName).foregroundStyle(.primary)
                    Text(pathLabel(category)).font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "plus.circle")
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled((selectedByType[type] ?? []).count >= 5)
        .accessibilityLabel("添加 \(pathLabel(category)) 到常用")
        .accessibilityIdentifier("favorites.add.\(category.id)")
    }

    private func pathLabel(_ category: CategoryRecord) -> String {
        if let parentId = category.parentId, let parent = byId[parentId] {
            return "\(parent.displayName) / \(category.displayName)"
        }
        return category.displayName
    }

    private func moveSelected(from source: IndexSet, to destination: Int) {
        var ids = selectedByType[type] ?? []
        ids.move(fromOffsets: source, toOffset: destination)
        selectedByType[type] = ids
    }

    private func remove(_ id: String) {
        selectedByType[type] = (selectedByType[type] ?? []).filter { $0 != id }
    }

    private func load() {
        do {
            let all = try app.categories.fetchAll()
            let selectable = CategoryRepository.orderedSelectableLeaves(all).filter { !$0.isSystem }
            let idsByType = Dictionary(grouping: selectable, by: \.type)
            var loaded: [TransactionType: [String]] = [:]
            for type in TransactionType.allCases {
                let validIds = Set((idsByType[type] ?? []).map(\.id))
                let stored = try app.categories.fetchFavoriteCategories(type: type).map(\.id)
                loaded[type] = Array(stored.filter { validIds.contains($0) }.prefix(5))
            }
            allCategories = all
            selectedByType = loaded
            loadError = nil
            loading = false
        } catch {
            loadError = error.localizedDescription
            loading = false
        }
    }

    private func save() {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            for type in TransactionType.allCases {
                try app.categories.replaceFavoriteCategories(
                    type: type, orderedIds: selectedByType[type] ?? []
                )
            }
            app.dataDidChange()
            app.showSuccessToast("已更新常用分类", once: .updatedFavorites)
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }
}
