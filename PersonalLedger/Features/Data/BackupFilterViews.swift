import SwiftUI

/// UI-side filter state. It converts to the persisted `BackupExportScope`
/// only at the boundary, so date pickers stay easy to bind.
struct BackupFilterDraft: Equatable, Hashable {
    var usesDateRange = false
    var startDate: Date
    var endDate: Date
    var type: TransactionType?
    var categoryIds: Set<String>?

    init(startDate: Date = DateOnly.today().date, endDate: Date = DateOnly.today().date) {
        self.startDate = startDate
        self.endDate = endDate
    }

    var scope: BackupExportScope {
        BackupExportScope(
            dateFrom: usesDateRange ? DateOnly(date: startDate).string : nil,
            dateTo: usesDateRange ? DateOnly(date: endDate).string : nil,
            type: type,
            categoryIds: categoryIds.map { Array($0).sorted() },
            includeSettings: false
        )
    }

    var dateProblem: String? {
        guard usesDateRange else { return nil }
        return DateOnly(date: startDate) > DateOnly(date: endDate) ? "开始日期不能晚于结束日期。" : nil
    }
}

struct BackupFilterEditor: View {
    @Binding var draft: BackupFilterDraft
    let categories: [CategoryRecord]

    private var categorySummary: String {
        guard let ids = draft.categoryIds else { return L10n.localized("全部分类") }
        if ids.isEmpty { return L10n.localized("未选择分类") }
        return L10n.localized("已选 \(ids.count) 个分类")
    }

    var body: some View {
        Group {
            Section("日期范围") {
                Toggle("限定日期范围", isOn: $draft.usesDateRange)
                    .accessibilityIdentifier("backupFilter.date.enabled")
                if draft.usesDateRange {
                    DatePicker("开始日期", selection: $draft.startDate, displayedComponents: .date)
                        .accessibilityIdentifier("backupFilter.date.start")
                    DatePicker("结束日期", selection: $draft.endDate, displayedComponents: .date)
                        .accessibilityIdentifier("backupFilter.date.end")
                    if let problem = draft.dateProblem {
                        Text(L10n.localized(problem))
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("backupFilter.date.error")
                    }
                }
            }

            Section("收支类型") {
                Picker("收支类型", selection: $draft.type) {
                    Text("全部").tag(TransactionType?.none)
                    ForEach(TransactionType.allCases) { type in
                        Text(type.title).tag(Optional(type))
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("backupFilter.type")
            }

            Section("分类") {
                NavigationLink {
                    BackupCategoryFilterView(
                        categories: categories, selectedIds: $draft.categoryIds)
                } label: {
                    HStack {
                        Image(systemName: "square.grid.2x2")
                            .foregroundStyle(.secondary)
                        Text("包含分类")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(categorySummary)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("backupFilter.category")
            }
        }
    }
}

/// Multi-select picker over selectable (leaf) categories. `nil` means all
/// categories; an explicit empty set means none.
struct BackupCategoryFilterView: View {
    let categories: [CategoryRecord]
    @Binding var selectedIds: Set<String>?
    @Environment(\.dismiss) private var dismiss

    private var parentIds: Set<String> { Set(categories.compactMap(\.parentId)) }
    private var leaves: [CategoryRecord] { categories.filter { !parentIds.contains($0.id) } }
    private var byId: [String: CategoryRecord] {
        Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
    }

    var body: some View {
        List {
            Section {
                Button {
                    selectedIds = nil
                } label: {
                    HStack {
                        Text("全部分类（不限）").foregroundStyle(.primary)
                        Spacer()
                        if selectedIds == nil {
                            Image(systemName: "checkmark")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("backupFilter.category.all")
            } footer: {
                Text("只列出可选择的具体分类；选择一级分类时，导出/恢复会自动包含其子分类。")
            }

            ForEach(TransactionType.allCases) { type in
                let items = leaves.filter { $0.type == type }
                if !items.isEmpty {
                    Section(L10n.localized(type.title)) {
                        ForEach(items) { category in
                            Button {
                                toggle(category.id)
                            } label: {
                                HStack {
                                    Text(pathLabel(category))
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if let ids = selectedIds, ids.contains(category.id) {
                                        Image(systemName: "checkmark")
                                            .font(.body.weight(.semibold))
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("backupFilter.category.\(category.id)")
                            .accessibilityAddTraits(
                                selectedIds?.contains(category.id) == true ? .isSelected : [])
                        }
                    }
                }
            }
        }
        .navigationTitle("选择分类")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("完成") { dismiss() }
                    .accessibilityIdentifier("backupFilter.category.done")
            }
        }
    }

    private func toggle(_ id: String) {
        var next = selectedIds ?? []
        if next.contains(id) { next.remove(id) } else { next.insert(id) }
        selectedIds = next
    }

    private func pathLabel(_ category: CategoryRecord) -> String {
        if let parentId = category.parentId, let parent = byId[parentId] {
            return "\(parent.displayName) / \(category.displayName)"
        }
        return category.displayName
    }
}
