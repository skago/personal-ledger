import SwiftUI

struct TagListView: View {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @State private var usages: [TagUsage] = []
    @State private var loading = true
    @State private var loadError: String?
    @State private var showNewTag = false
    @State private var editingTag: TagRecord?
    @State private var pendingDeletion: TagUsage?
    @State private var editMode: EditMode = .inactive

    var body: some View {
        Group {
            if loading && usages.isEmpty {
                LoadingStateView(label: "正在读取标签…")
            } else if let loadError, usages.isEmpty {
                ErrorStateView(message: loadError) { load() }
            } else if usages.isEmpty {
                EmptyStateView(icon: "tag", title: "还没有标签",
                               message: "用标签记录「家庭」「工作」「旅游」等跨分类场景。",
                               actionTitle: "新建标签") { showNewTag = true }
            } else {
                tagList
            }
        }
        .navigationTitle("标签管理")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    withAnimation { editMode = editMode == .active ? .inactive : .active }
                } label: {
                    Text(editMode == .active ? "完成" : "排序")
                }
                .accessibilityIdentifier("tags.sort")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showNewTag = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("新建标签")
                    .accessibilityIdentifier("tags.add")
            }
        }
        .task(id: app.dataVersion) { load() }
        .sheet(isPresented: $showNewTag) {
            NavigationStack { TagEditorView() }
        }
        .sheet(item: $editingTag) { tag in
            NavigationStack { TagEditorView(tag: tag) }
        }
        .alert("删除标签？", isPresented: deleteAlertBinding, presenting: pendingDeletion) { usage in
            Button("取消", role: .cancel) { pendingDeletion = nil }
            Button("删除", role: .destructive) { delete(usage) }
        } message: { usage in
            Text(L10n.localized("「\(usage.tag.name)」关联 \(usage.transactionCount) 笔账单。删除后不会删除这些账单，只会移除标签关联。"))
        }
    }

    private var tagList: some View {
        List {
            Section {
                ForEach(usages) { usage in
                    tagRow(usage)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 12))
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button {
                                pendingDeletion = usage
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                            .tint(.red)
                            Button {
                                editingTag = usage.tag
                            } label: {
                                Label("编辑", systemImage: "pencil")
                            }
                            .tint(.accentColor)
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button {
                                router.pushInCurrentTab(.search(SearchFilter(tagIds: [usage.tag.id])))
                            } label: {
                                Label("看账单", systemImage: "list.bullet.rectangle")
                            }
                            .tint(.accentColor)
                        }
                        .contextMenu {
                            Button {
                                router.pushInCurrentTab(.search(SearchFilter(tagIds: [usage.tag.id])))
                            } label: {
                                Label("查看账单", systemImage: "list.bullet.rectangle")
                            }
                            Button {
                                editingTag = usage.tag
                            } label: {
                                Label("编辑", systemImage: "pencil")
                            }
                            Button(role: .destructive) {
                                pendingDeletion = usage
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                }
                .onMove(perform: moveTags)
            } footer: {
                Text("标签可用于收入和支出，一笔账单可添加多个标签。删除标签只移除关联，不删除账单。拖动排序仅改变标签显示顺序。")
            }
        }
        .ledgerGroupedList()
        .environment(\.editMode, $editMode)
        .refreshable { load() }
    }

    private func tagRow(_ usage: TagUsage) -> some View {
        HStack(spacing: 6) {
            Button {
                if editMode != .active { editingTag = usage.tag }
            } label: {
                HStack(spacing: 12) {
                    Circle()
                        .fill(Color(hex: usage.tag.color))
                        .frame(width: 14, height: 14)
                    Text(usage.tag.name)
                        .font(.body)
                        .foregroundStyle(.primary)
                    Spacer(minLength: 4)
                    Text(L10n.localized("\(usage.transactionCount) 笔"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if editMode != .active {
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(editMode == .active)
            .accessibilityIdentifier("tags.row.\(usage.tag.id)")

            if editMode != .active {
                Menu {
                    Button { editingTag = usage.tag } label: {
                        Label("编辑", systemImage: "pencil")
                    }
                    Button(role: .destructive) { pendingDeletion = usage } label: {
                        Label("删除", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("更多操作：\(usage.tag.name)")
                .accessibilityIdentifier("tags.menu.\(usage.tag.id)")
            }
        }
    }

    private var deleteAlertBinding: Binding<Bool> {
        Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } })
    }

    private func moveTags(from source: IndexSet, to destination: Int) {
        var reordered = usages
        reordered.move(fromOffsets: source, toOffset: destination)
        do {
            try app.tags.reorder(orderedIds: reordered.map(\.tag.id))
            app.dataDidChange()
            load()
        } catch {
            app.showToast("排序失败：\(error.localizedDescription)", style: .failure)
            load()
        }
    }

    private func delete(_ usage: TagUsage) {
        pendingDeletion = nil
        do {
            try app.tags.delete(id: usage.tag.id)
            app.dataDidChange()
            app.showSuccessToast("已删除标签，账单保留", once: .deletedTag)
        } catch {
            app.showToast("删除失败：\(error.localizedDescription)", style: .failure)
        }
    }

    private func load() {
        do {
            usages = try app.tags.fetchAllWithUsage()
            loadError = nil
            loading = false
        } catch {
            if usages.isEmpty { loadError = error.localizedDescription }
            loading = false
        }
    }
}

struct TagEditorView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let tag: TagRecord?

    @State private var name: String
    @State private var color: String
    @State private var saveError: String?
    @State private var isSaving = false

    init(tag: TagRecord? = nil) {
        self.tag = tag
        _name = State(initialValue: tag?.name ?? "")
        _color = State(initialValue: tag?.color ?? SeedData.tagColors[0])
    }

    private var palette: [String] {
        var seen = Set<String>()
        return (SeedData.tagColors + SeedData.categoryColors).filter { seen.insert($0).inserted }
    }

    var body: some View {
        Form {
            Section("名称") {
                TextField("例如：家庭", text: $name)
                    .accessibilityIdentifier("tagEditor.name")
            }
            Section("颜色") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 12) {
                    ForEach(palette, id: \.self) { hex in
                        let selected = hex == color
                        Button { color = hex } label: {
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 30, height: 30)
                                .overlay {
                                    if selected {
                                        Image(systemName: "checkmark")
                                            .font(.caption.bold())
                                            .foregroundStyle(.white)
                                    }
                                }
                                .frame(width: 44, height: 44)
                                .overlay {
                                    Circle().stroke(selected ? Color.primary : Color.clear, lineWidth: 2)
                                }
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("颜色 \(hex)")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("tagEditor.color.\(hex)")
                    }
                }
            }
            if let saveError {
                Section {
                    Label(saveError, systemImage: "exclamationmark.circle")
                        .font(.footnote).foregroundStyle(.red)
                }
            }
        }
        .navigationTitle(tag == nil ? "新建标签" : "编辑标签")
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
                    .accessibilityIdentifier("tagEditor.save")
            }
        }
    }

    private func save() {
        guard !isSaving else { return }
        let trimmed = name.trimmed
        guard !trimmed.isEmpty else {
            saveError = "请输入标签名称。"
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            if let tag {
                try app.tags.update(id: tag.id, name: trimmed, color: color)
                app.showSuccessToast("已更新标签", once: .updatedTag)
            } else {
                _ = try app.tags.create(name: trimmed, color: color)
                app.showSuccessToast("已新建标签", once: .createdTag)
            }
            app.dataDidChange()
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }
}
