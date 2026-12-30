import SwiftUI

struct MerchantPresetListView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var presets: [MerchantPresetRecord] = []
    @State private var newName = ""
    @State private var loading = true
    @State private var loadError: String?
    @State private var errorMessage: String?
    @State private var editingPreset: MerchantPresetRecord?
    @State private var renameText = ""
    @State private var pendingDelete: MerchantPresetRecord?
    @State private var editMode: EditMode = .inactive
    @State private var isWorking = false

    var body: some View {
        Group {
            if loading && presets.isEmpty {
                LoadingStateView(label: "正在读取常用商户…")
            } else if let loadError, presets.isEmpty {
                ErrorStateView(message: loadError) { load() }
            } else {
                content
            }
        }
        .navigationTitle("常用商户")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    withAnimation { editMode = editMode == .active ? .inactive : .active }
                } label: {
                    Text(editMode == .active ? "完成" : "排序")
                }
                .accessibilityIdentifier("merchants.sort")
            }
        }
        .task(id: app.dataVersion) { load() }
        .alert("编辑常用商户", isPresented: renameBinding, presenting: editingPreset) { preset in
            TextField("商户 / 对象", text: $renameText)
            Button("取消", role: .cancel) { editingPreset = nil }
            Button("保存") { rename(preset) }
        } message: { _ in
            Text("修改常用商户名称不会改动已记账单中的商户文字。")
        }
        .alert("删除常用商户？", isPresented: deleteBinding, presenting: pendingDelete) { preset in
            Button("取消", role: .cancel) { pendingDelete = nil }
            Button("删除", role: .destructive) { delete(preset) }
        } message: { preset in
            Text(L10n.localized("删除常用商户「\(preset.name)」不会改动已记的账单。"))
        }
    }

    private var content: some View {
        List {
            Section {
                HStack(spacing: 8) {
                    TextField("添加商户 / 对象，例如：超市", text: $newName)
                        .submitLabel(.done)
                        .onSubmit { add() }
                        .accessibilityIdentifier("merchants.newName")
                    Button("添加") { add() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(newName.trimmed.isEmpty || isWorking)
                        .accessibilityIdentifier("merchants.add")
                }
                if let errorMessage {
                    Label(L10n.localized(errorMessage), systemImage: "exclamationmark.circle")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("merchants.error")
                }
            } header: {
                Text("添加常用商户")
            } footer: {
                Text("记一笔时可通过「商户」快捷按钮直接选择这些对象，也可以临时输入任意名称。")
            }

            Section {
                if presets.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "storefront")
                            .font(.title2)
                            .foregroundStyle(.tertiary)
                        Text("还没有常用商户，在上方添加一个吧。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                } else {
                    ForEach(presets) { preset in
                        merchantRow(preset)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button {
                                    pendingDelete = preset
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                                .tint(.red)
                                Button {
                                    beginRename(preset)
                                } label: {
                                    Label("改名", systemImage: "pencil")
                                }
                                .tint(.accentColor)
                            }
                            .contextMenu {
                                Button {
                                    beginRename(preset)
                                } label: {
                                    Label("编辑名称", systemImage: "pencil")
                                }
                                Button(role: .destructive) {
                                    pendingDelete = preset
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                    }
                    .onMove(perform: move)
                }
            } header: {
                Text(L10n.localized("已有常用商户（\(presets.count)）"))
            } footer: {
                Text("排序决定「商户 / 对象」快捷列表中的显示顺序。删除或改名均不影响历史账单。")
            }
        }
        .ledgerGroupedList()
        .environment(\.editMode, $editMode)
    }

    private func merchantRow(_ preset: MerchantPresetRecord) -> some View {
        HStack(spacing: 8) {
            Button {
                if editMode != .active { beginRename(preset) }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "storefront")
                        .font(.footnote)
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    Text(preset.name)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer()
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(editMode == .active)
            .accessibilityIdentifier("merchants.row.\(preset.id)")
            if editMode != .active {
                Menu {
                    Button {
                        beginRename(preset)
                    } label: {
                        Label("编辑名称", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        pendingDelete = preset
                    } label: {
                        Label("删除", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 40)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("更多操作：\(preset.name)")
                .accessibilityIdentifier("merchants.menu.\(preset.id)")
            }
        }
    }

    private var renameBinding: Binding<Bool> {
        Binding(get: { editingPreset != nil }, set: { if !$0 { editingPreset = nil } })
    }

    private var deleteBinding: Binding<Bool> {
        Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
    }

    private func load() {
        do {
            presets = try app.merchants.fetchAll()
            loadError = nil
            loading = false
        } catch {
            if presets.isEmpty { loadError = error.localizedDescription }
            loading = false
        }
    }

    private func add() {
        let name = newName.trimmed
        guard !name.isEmpty, !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try app.merchants.save(name: name)
            newName = ""
            errorMessage = nil
            app.dataDidChange()
            load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func beginRename(_ preset: MerchantPresetRecord) {
        renameText = preset.name
        editingPreset = preset
    }

    private func rename(_ preset: MerchantPresetRecord) {
        editingPreset = nil
        do {
            try app.merchants.save(name: renameText, editing: preset.id)
            errorMessage = nil
            app.dataDidChange()
            load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete(_ preset: MerchantPresetRecord) {
        pendingDelete = nil
        do {
            try app.merchants.delete(id: preset.id)
            errorMessage = nil
            app.dataDidChange()
            load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func move(from source: IndexSet, to destination: Int) {
        var reordered = presets
        reordered.move(fromOffsets: source, toOffset: destination)
        do {
            try app.merchants.reorder(orderedIds: reordered.map(\.id))
            app.dataDidChange()
            load()
        } catch {
            errorMessage = error.localizedDescription
            load()
        }
    }
}

/// Presented from the amount keyboard's 商户 shortcut. Presets are quick fill
/// choices; the user can still type any arbitrary merchant/object.
struct MerchantPickerSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let initialName: String
    let onSelect: (String) -> Void

    @State private var name: String
    @State private var presets: [MerchantPresetRecord] = []
    @State private var errorMessage: String?
    @State private var loading = true

    init(initialName: String, onSelect: @escaping (String) -> Void) {
        self.initialName = initialName
        self.onSelect = onSelect
        _name = State(initialValue: initialName)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("输入商户或对象（可选）", text: $name)
                        .submitLabel(.done)
                        .accessibilityIdentifier("merchantPicker.text")
                } header: {
                    Text("商户 / 对象")
                } footer: {
                    Text("可以直接输入任意内容；选择下方常用商户会立即填入并关闭。")
                }
                Section("常用商户") {
                    if loading {
                        ProgressView()
                    } else if presets.isEmpty {
                        Text("还没有常用商户，可在「管理 → 常用商户」中添加。")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        ForEach(presets) { preset in
                            Button {
                                name = preset.name
                                onSelect(preset.name)
                                dismiss()
                            } label: {
                                HStack {
                                    Image(systemName: "storefront")
                                        .font(.footnote)
                                        .foregroundStyle(Color.accentColor)
                                        .frame(width: 22)
                                    Text(preset.name).foregroundStyle(.primary)
                                    Spacer()
                                    if name == preset.name {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("merchantPicker.preset.\(preset.id)")
                        }
                    }
                }
                Section {
                    NavigationLink {
                        MerchantPresetListView()
                    } label: {
                        Label("管理常用商户", systemImage: "slider.horizontal.3")
                    }
                }
                if let errorMessage {
                    Section {
                        Label(L10n.localized(errorMessage), systemImage: "exclamationmark.circle")
                            .font(.footnote).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("商户 / 对象")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") {
                        onSelect(name.trimmed)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("merchantPicker.done")
                }
            }
            .task(id: app.dataVersion) { load() }
        }
    }

    private func load() {
        do {
            presets = try app.merchants.fetchAll()
            loading = false
            errorMessage = nil
        } catch {
            loading = false
            errorMessage = error.localizedDescription
        }
    }
}
