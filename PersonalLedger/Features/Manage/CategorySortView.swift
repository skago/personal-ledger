import SwiftUI

struct CategorySortView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let type: TransactionType

    @State private var allCategories: [CategoryRecord] = []
    @State private var loading = true
    @State private var errorMessage: String?
    @State private var editMode: EditMode = .active

    private var roots: [CategoryRecord] {
        allCategories.filter { $0.type == type && $0.parentId == nil }
            .sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
    }

    private func children(of root: CategoryRecord) -> [CategoryRecord] {
        allCategories.filter { $0.parentId == root.id }
            .sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
    }

    var body: some View {
        Group {
            if loading {
                LoadingStateView(label: "正在读取分类…")
            } else if let errorMessage {
                ErrorStateView(message: errorMessage) { load() }
            } else {
                List {
                    Section {
                        ForEach(roots) { root in
                            sortRow(root)
                        }
                        .onMove(perform: moveRoots)
                    } header: {
                        Text(L10n.localized("\(type.title) · 一级分类"))
                    } footer: {
                        Text("按住右侧拖动柄调整顺序。每个一级分类下的二级分类在各自分组内排序。")
                    }

                    ForEach(roots) { root in
                        if !children(of: root).isEmpty {
                            Section(root.displayName) {
                                ForEach(children(of: root)) { child in
                                    sortRow(child)
                                }
                                .onMove { source, destination in
                                    moveChildren(of: root, from: source, to: destination)
                                }
                            }
                        }
                    }
                }
                .ledgerGroupedList()
                .environment(\.editMode, $editMode)
            }
        }
        .navigationTitle("排序分类")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("取消") { dismiss() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("保存") { dismiss() }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("categorySort.done")
            }
        }
        .task(id: app.dataVersion) { load() }
    }

    private func sortRow(_ category: CategoryRecord) -> some View {
        HStack(spacing: 10) {
            CategoryIcon(category: category, size: 32)
            Text(category.displayName)
                .foregroundStyle(category.isActive ? .primary : .secondary)
            Spacer()
            if !category.isActive {
                Text("已停用").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private func moveRoots(from source: IndexSet, to destination: Int) {
        var ordered = roots
        ordered.move(fromOffsets: source, toOffset: destination)
        do {
            try app.categories.reorder(type: type, parentId: nil, orderedIds: ordered.map(\.id))
            app.categoryDataDidChange()
            load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func moveChildren(of root: CategoryRecord, from source: IndexSet, to destination: Int) {
        var ordered = children(of: root)
        ordered.move(fromOffsets: source, toOffset: destination)
        do {
            try app.categories.reorder(type: type, parentId: root.id, orderedIds: ordered.map(\.id))
            app.categoryDataDidChange()
            load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func load() {
        do {
            allCategories = try app.categories.fetchAll()
            errorMessage = nil
            loading = false
        } catch {
            errorMessage = error.localizedDescription
            loading = false
        }
    }
}
