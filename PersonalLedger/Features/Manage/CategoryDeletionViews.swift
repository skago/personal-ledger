import SwiftUI

struct CategoryDeletionSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let category: CategoryRecord

    @State private var counts: CategoryReferenceCounts?
    @State private var loadError: String?
    @State private var actionError: String?
    @State private var isWorking = false

    var body: some View {
        Group {
            if let counts {
                content(counts)
            } else if let loadError {
                ErrorStateView(message: loadError) { loadCounts() }
            } else {
                LoadingStateView(label: "正在检查引用关系…")
            }
        }
        .navigationTitle("删除分类")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("取消") { dismiss() }
            }
        }
        .task { loadCounts() }
    }

    @ViewBuilder
    private func content(_ counts: CategoryReferenceCounts) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    CategoryIcon(category: category, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(category.displayName)
                            .font(.title3.bold())
                        Text(category.type.title)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let actionError {
                    InlineNotice(icon: "exclamationmark.triangle.fill", text: actionError, tint: .orange)
                }

                if category.isSystem {
                    InlineNotice(
                        icon: "lock.fill",
                        text: "系统「待分类」不能删除。它用于承接无法映射分类的导入账单。你可以把其中的账单重新分类到其他分类，但系统分类本身会保留。"
                    )
                    Text("如需移动「待分类」中的账单，请在账单列表或搜索中编辑它们，选择新的分类。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else if !counts.isReferenced {
                    Text(L10n.localized("删除「\(category.displayName)」？"))
                        .font(.headline)
                    Text("这个分类没有关联账单或子分类，可以安全删除。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Button(role: .destructive) {
                        deleteUnreferenced()
                    } label: {
                        Label("确认删除分类", systemImage: "trash")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(isWorking)
                    .accessibilityIdentifier("categoryDelete.confirm")
                } else {
                    Text(L10n.localized("「\(category.displayName)」不能直接删除"))
                        .font(.title3.bold())
                    Text("下面这些数据仍在引用它。此操作不会修改或删除历史账单。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    VStack(spacing: 0) {
                        referenceRow("账单", counts.transactions, "笔")
                        Divider()
                        referenceRow("子分类", counts.children, "个")
                    }
                    .padding(.horizontal, 14)
                    .background(Color(uiColor: .secondarySystemBackground),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    if counts.children > 0 {
                        InlineNotice(icon: "info.circle",
                                     text: "它包含 \(counts.children) 个子分类。请先处理子分类，再回来迁移或停用当前分类。")
                    }
                    if counts.children == 0 && counts.transactions > 0 {
                        NavigationLink {
                            CategoryMigrationView(source: category) { dismiss() }
                        } label: {
                            Label("迁移并删除…", systemImage: "arrow.left.arrow.right")
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("categoryDelete.migrate")
                    }
                    if category.isActive {
                        Button {
                            deactivate()
                        } label: {
                            Label("改为停用", systemImage: "pause.circle")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                        .disabled(isWorking)
                        .accessibilityIdentifier("categoryDelete.deactivate")
                        Text(counts.children > 0
                             ? "停用后，此分类及其子分类不再出现在新记账中；历史账单、搜索与统计不受影响。"
                             : "停用后，此分类不再出现在新记账中；历史账单、搜索与统计不受影响。你之后可以随时重新启用。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("该分类当前已停用。历史账单和统计仍然完整保留。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(20)
        }
        .background(Color.ledgerCanvas)
    }

    private func referenceRow(_ title: String, _ count: Int, _ unit: String) -> some View {
        HStack {
            Text(L10n.localized(title))
                .foregroundStyle(.secondary)
            Spacer()
            Text(L10n.localized("\(count) \(unit)"))
                .monospacedDigit()
        }
        .font(.subheadline)
        .padding(.vertical, 13)
    }

    private func loadCounts() {
        do {
            counts = try app.categories.referenceCounts(id: category.id)
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func deleteUnreferenced() {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try app.categories.delete(id: category.id)
            app.categoryDataDidChange()
            app.showSuccessToast("已删除分类", once: .deletedCategory)
            dismiss()
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func deactivate() {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try app.categories.setActive(id: category.id, isActive: false)
            app.categoryDataDidChange()
            app.showSuccessToast("已停用分类", once: .disabledCategory)
            dismiss()
        } catch {
            actionError = error.localizedDescription
        }
    }
}

struct CategoryMigrationView: View {
    @Environment(AppModel.self) private var app
    let source: CategoryRecord
    let onFinished: () -> Void

    @State private var targets: [CategoryRecord] = []
    @State private var allCategories: [CategoryRecord] = []
    @State private var counts: CategoryReferenceCounts?
    @State private var selectedId: String?
    @State private var loading = true
    @State private var loadError: String?
    @State private var actionError: String?
    @State private var isWorking = false

    var body: some View {
        Group {
            if loading {
                LoadingStateView(label: "正在查找可迁移的分类…")
            } else if let loadError {
                ErrorStateView(message: loadError) { load() }
            } else {
                content
            }
        }
        .navigationTitle("迁移并删除")
        .navigationBarTitleDisplayMode(.inline)
        .task { load() }
    }

    private var content: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text(L10n.localized("迁移「\(source.displayName)」的引用"))
                        .font(.headline)
                    if let counts {
                        Text(L10n.localized("\(counts.transactions) 笔账单将改用下方所选分类；标签与备注保持不变。迁移和删除在同一事务中完成，失败不会改动任何数据。"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let actionError {
                        InlineNotice(icon: "exclamationmark.triangle.fill", text: actionError, tint: .orange)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("选择目标分类（\(source.type.title)）") {
                if targets.isEmpty {
                    Text("没有兼容的目标分类。请先创建一个同类型且可用于记账的一级或二级分类。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 12)
                } else {
                    ForEach(targets) { target in
                        let selected = selectedId == target.id
                        Button {
                            selectedId = target.id
                        } label: {
                            HStack(spacing: 10) {
                                CategoryIcon(category: target, size: 34)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(target.displayName).foregroundStyle(.primary)
                                    if let parent = parentName(target) {
                                        Text(parent)
                                            .font(.caption2).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("migration.target.\(target.id)")
                    }
                }
            }
        }
        .ledgerGroupedList()
        .safeAreaInset(edge: .bottom) {
            VStack {
                Button {
                    migrateAndDelete()
                } label: {
                    Text(selectedId == nil ? "请选择目标分类" : "迁移并删除「\(source.displayName)」")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
                .disabled(selectedId == nil || isWorking)
                .accessibilityIdentifier("migration.confirm")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.bar)
        }
    }

    private func parentName(_ category: CategoryRecord) -> String? {
        guard let parentId = category.parentId else { return nil }
        return allCategories.first(where: { $0.id == parentId })?.displayName
    }

    private func load() {
        do {
            counts = try app.categories.referenceCounts(id: source.id)
            let all = try app.categories.fetchAll()
            allCategories = all
            targets = all.filter { candidate in
                guard candidate.type == source.type, candidate.id != source.id,
                      candidate.isActive, candidate.parentId != source.id else { return false }
                if all.contains(where: { $0.parentId == candidate.id }) { return false }
                if let parentId = candidate.parentId,
                   all.first(where: { $0.id == parentId })?.isActive != true { return false }
                return true
            }.sorted {
                if $0.parentId == nil && $1.parentId != nil { return true }
                if $0.parentId != nil && $1.parentId == nil { return false }
                return ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name)
            }
            loadError = nil
            loading = false
        } catch {
            loadError = error.localizedDescription
            loading = false
        }
    }

    private func migrateAndDelete() {
        guard !isWorking, let selectedId else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try app.categories.migrateAndDelete(sourceId: source.id, targetId: selectedId)
            app.categoryDataDidChange()
            app.showSuccessToast("已迁移引用并删除「\(source.displayName)」",
                                 once: .deletedCategory)
            onFinished()
        } catch {
            actionError = error.localizedDescription
        }
    }
}
