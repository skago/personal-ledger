import SwiftUI
import PhotosUI

struct CategoryEditorView: View {
    enum Mode {
        case new(TransactionType)
        case edit(CategoryRecord)
    }

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let mode: Mode

    @State private var name: String
    @State private var type: TransactionType
    @State private var parentId: String?
    @State private var icon: String
    @State private var color: String
    @State private var isActive: Bool
    @State private var allCategories: [CategoryRecord] = []
    @State private var saveError: String?
    @State private var isSaving = false
    @State private var customIcon: String?
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var showPhotoPicker = false
    @State private var showDeleteSheet = false
    @State private var iconError: String?

    init(type: TransactionType, initialParentId: String? = nil) {
        self.mode = .new(type)
        _name = State(initialValue: "")
        _type = State(initialValue: type)
        _parentId = State(initialValue: initialParentId)
        _icon = State(initialValue: "tag.fill")
        _color = State(initialValue: SeedData.categoryColors[0])
        _isActive = State(initialValue: true)
        _customIcon = State(initialValue: nil)
    }

    init(category: CategoryRecord) {
        self.mode = .edit(category)
        _name = State(initialValue: CategoryEditorNamePolicy.initialName(for: category))
        _type = State(initialValue: category.type)
        _parentId = State(initialValue: category.parentId)
        _icon = State(initialValue: category.icon)
        _color = State(initialValue: category.color)
        _isActive = State(initialValue: category.isActive)
        _customIcon = State(initialValue: category.customIcon)
    }

    private var editingCategory: CategoryRecord? {
        if case .edit(let category) = mode { return category }
        return nil
    }
    private var isEditing: Bool { editingCategory != nil }
    private var isSystem: Bool { editingCategory?.isSystem == true }
    private var currentCategoryHasChildren: Bool {
        guard let id = editingCategory?.id else { return false }
        return allCategories.contains { $0.parentId == id }
    }

    private var parentOptions: [CategoryRecord] {
        let hasChildren = editingCategory.map { category in
            allCategories.contains { $0.parentId == category.id }
        } ?? false
        if isSystem || hasChildren { return [] }
        return allCategories.filter {
            $0.type == type && $0.parentId == nil && !$0.isSystem && $0.id != editingCategory?.id
        }.sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
    }

    private var iconOptions: [String] {
        var values = SeedData.iconChoices
        if !values.contains(icon) { values.insert(icon, at: 0) }
        return values
    }

    private var previewCategory: CategoryRecord {
        CategoryRecord(
            id: editingCategory?.id ?? "preview", name: name, type: type,
            parentId: parentId, icon: icon, color: color, sortOrder: 0,
            isActive: isActive, isSystem: isSystem, createdAt: "", updatedAt: "",
            customIcon: customIcon
        )
    }

    @ViewBuilder
    private var metadataSection: some View {
        if let existing = editingCategory {
            Section("分类信息") {
                if let created = existing.createdDateTimeText() {
                    LabeledContent("创建时间", value: created)
                        .accessibilityIdentifier("categoryEditor.createdAt")
                }
                if !existing.isSystem {
                    let isPreset = CategoryDisplay.canonicalNames[existing.id] != nil
                    LabeledContent("分类来源", value: isPreset ? L10n.localized("预置分类") : L10n.localized("自定义分类"))
                        .accessibilityIdentifier("categoryEditor.origin")
                }
            }
        }
    }

    var body: some View {
        Form {
            Section {
                TextField("例如：餐饮", text: $name)
                    .disabled(isSystem)
                    .submitLabel(.done)
                    .accessibilityIdentifier("categoryEditor.name")
            } header: {
                Text("名称")
            } footer: {
                if let original = editingCategory,
                   original.name != CategoryEditorNamePolicy.initialName(for: original) {
                    LabeledContent("原始名称") { Text(verbatim: original.name) }
                    Text("名称随界面语言显示。只改图标或颜色会保留原名。")
                }
            }

            Section {
                if isEditing {
                    LabeledContent("收支类型", value: type.title)
                } else {
                    Picker("收支类型", selection: $type) {
                        ForEach(TransactionType.allCases) { value in
                            Text(value.title).tag(value)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                if !isSystem {
                    Picker("所属一级分类", selection: $parentId) {
                        Text("无（作为一级分类）").tag(String?.none)
                        ForEach(parentOptions) { category in
                            Text(category.displayName).tag(Optional(category.id))
                        }
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("categoryEditor.parent")
                }
            } header: {
                Text("收支类型与层级")
            } footer: {
                if isSystem {
                    Text("系统「待分类」不可改名、停用、删除或移动，只可以调整图标和颜色。")
                } else if currentCategoryHasChildren {
                    Text("保持最多两级：包含子分类的一级分类不能再移动到其他分类下。")
                } else {
                    Text("最多两级。已有账单引用的一级分类在添加子分类前需要先迁移引用。包含子分类的一级分类不能直接用于记账。")
                }
            }

            Section {
                HStack(alignment: .center, spacing: 14) {
                    Button {
                            showPhotoPicker = true
                        iconError = nil
                    } label: {
                        CategoryIcon(category: previewCategory, size: 64)
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "camera.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 24, height: 24)
                                    .background(Color.accentColor, in: Circle())
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("点击选择相册图片作为分类图标")
                    .accessibilityIdentifier("categoryEditor.icon.choosePhoto")

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text("自定义图标")
                                .font(.subheadline.weight(.medium))
                        }
                        Text("点击左侧图标从相册选择；图片会自动居中裁剪为正方形，压缩为 256×256 JPEG 后保存在本机，不上传。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if customIcon != nil {
                            Button("恢复为系统图标", role: .destructive) {
                                customIcon = nil
                                iconError = nil
                            }
                            .font(.caption)
                            .accessibilityIdentifier("categoryEditor.icon.clearCustom")
                        }
                        if let iconError {
                            Text(L10n.localized(iconError)).font(.caption).foregroundStyle(.red)
                        }
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("分类图标")
            }

            Section {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 10) {
                    ForEach(iconOptions, id: \.self) { symbol in
                        let selected = customIcon == nil && symbol == icon
                        Button {
                            icon = symbol
                            customIcon = nil
                        } label: {
                            Image(systemName: LedgerSymbols.validName(symbol))
                                .font(.system(size: 19, weight: .medium))
                                .foregroundStyle(selected ? Color.white : Color.primary)
                                .frame(width: 42, height: 42)
                                .background(selected ? Color.accentColor : Color(uiColor: .tertiarySystemFill),
                                            in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("图标 \(symbol)")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("categoryEditor.icon.\(symbol)")
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("系统图标")
            }

            Section("颜色") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 12) {
                    ForEach(SeedData.categoryColors, id: \.self) { hex in
                        let selected = hex == color
                        Button {
                            color = hex
                        } label: {
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 32, height: 32)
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
                        .accessibilityIdentifier("categoryEditor.color.\(hex)")
                    }
                }
                .padding(.vertical, 2)
            }

            Section {
                Toggle("启用分类", isOn: $isActive)
                    .disabled(isSystem)
                if let saveError {
                    Label(L10n.localized(saveError), systemImage: "exclamationmark.circle")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            } footer: {
                Text("停用后不出现在新记账选择中，但历史账单、搜索与统计仍完整保留。")
            }

            metadataSection

            if let existing = editingCategory, !existing.isSystem {
                Section {
                    Button(role: .destructive) {
                        showDeleteSheet = true
                    } label: {
                        Label("删除分类…", systemImage: "trash")
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                    .accessibilityIdentifier("categoryEditor.delete")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.ledgerCanvas)
        .navigationTitle(isEditing ? "编辑分类" : "新建分类")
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
                    .accessibilityIdentifier("categoryEditor.save")
            }
        }
        .task(id: app.dataVersion) {
            allCategories = (try? app.categories.fetchAll()) ?? allCategories
        }
        .onChange(of: type) { _, newType in
            guard !isEditing else { return }
            if let parentId, let parent = allCategories.first(where: { $0.id == parentId }),
               parent.type != newType {
                self.parentId = nil
            }
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhoto, matching: .images)
        .onChange(of: selectedPhoto) { _, item in
            guard let item else { return }
            Task { await importPhoto(item) }
        }
        .sheet(isPresented: $showDeleteSheet, onDismiss: {
            guard let existing = editingCategory else { return }
            let live = (try? app.categories.fetchAll()) ?? []
            if !live.contains(where: { $0.id == existing.id }) {
                dismiss()
            } else if let updated = live.first(where: { $0.id == existing.id }) {
                isActive = updated.isActive
            }
        }) {
            if let existing = editingCategory {
                NavigationStack {
                    CategoryDeletionSheet(category: existing)
                }
            }
        }
    }

    private func importPhoto(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data),
                  let normalized = CategoryIconStore.normalisedIconData(from: image) else {
                iconError = "无法读取所选照片，请重试。"
                selectedPhoto = nil
                return
            }
            let filename = try app.categoryIcons.saveIconData(normalized)
            customIcon = filename
            iconError = nil
            selectedPhoto = nil
        } catch {
            iconError = "保存图标失败：\(error.localizedDescription)"
            selectedPhoto = nil
        }
    }

    private func save() {
        guard !isSaving else { return }
        let originalCategory: CategoryRecord?
        if case .edit(let category) = mode { originalCategory = category } else { originalCategory = nil }
        let resolvedName = CategoryEditorNamePolicy.resolvedName(entered: name,
                                                                  original: originalCategory)
        let draft = CategoryDraft(name: resolvedName, type: type, parentId: parentId,
                                  icon: icon, color: color, isActive: isActive,
                                  customIcon: customIcon)
        guard !draft.name.isEmpty else {
            saveError = "请输入分类名称。"
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            if case .edit(let category) = mode {
                try app.categories.update(id: category.id, draft: draft)
                app.categoryDataDidChange()
                app.showSuccessToast("已更新分类", once: .updatedCategory)
            } else {
                try app.categories.create(draft)
                app.categoryDataDidChange()
                app.showSuccessToast("已新建分类", once: .createdCategory)
            }
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }
}
