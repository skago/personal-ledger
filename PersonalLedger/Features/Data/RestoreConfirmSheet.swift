import SwiftUI

struct RestoreConfirmSheet: View {
    private enum Mode: Hashable {
        case replaceAll
        case merge
    }

    private struct PreviewInput: Hashable {
        let mode: Mode
        let filter: BackupFilterDraft
        let overwriteExisting: Bool
    }

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let backup: LedgerBackup
    let data: Data

    @State private var mode: Mode
    @State private var filter: BackupFilterDraft
    @State private var overwriteExisting = false
    @State private var mergePreview: BackupMergePreview?
    @State private var mergePreviewError: String?
    @State private var isPreviewing = false
    @State private var isRestoring = false
    @State private var errorMessage: String?
    @State private var result: RestoreResult?

    init(backup: LedgerBackup, data: Data) {
        self.backup = backup
        self.data = data
        let dates = backup.transactions.map(\.transactionDate).sorted()
        let first = dates.first.flatMap { DateOnly(string: $0)?.date } ?? Date()
        let last = dates.last.flatMap { DateOnly(string: $0)?.date } ?? Date()
        _mode = State(initialValue: backup.formatVersion == BackupService.scopedFormatVersion ? .merge : .replaceAll)
        _filter = State(initialValue: BackupFilterDraft(startDate: first, endDate: last))
    }

    var body: some View {
        Group {
            if let result {
                successView(result)
            } else if isScopedBackup && !app.pro.isPro {
                scopedBackupProRequiredView
            } else {
                confirmationForm
            }
        }
        .navigationTitle(result == nil ? "恢复备份" : "恢复完成")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if result == nil {
                    Button("取消") { dismiss() }
                        .disabled(isRestoring)
                }
            }
        }
        .interactiveDismissDisabled(isRestoring)
        .onChange(of: app.pro.isPro) { _, isPro in
            if !isPro, !isScopedBackup { mode = .replaceAll }
        }
    }

    private var isScopedBackup: Bool { backup.formatVersion == BackupService.scopedFormatVersion }

    private var previewInput: PreviewInput {
        PreviewInput(mode: mode, filter: filter, overwriteExisting: overwriteExisting)
    }

    private var confirmationForm: some View {
        Form {
            Section {
                Label(
                    mode == .replaceAll ? "用这个备份整体替换当前账本？" : "把所选范围合并进当前账本",
                    systemImage: mode == .replaceAll ? "exclamationmark.triangle.fill" : "arrow.down.doc.fill"
                )
                .font(.headline)
                .foregroundStyle(mode == .replaceAll ? .orange : Color.accentColor)
                Text(mode == .replaceAll
                     ? "完整替换会用备份内容取代当前账本的账单、分类、标签、常用配置、设置与导入批次。"
                     : "选择性合并只补入所选范围的账单；不会删除当前账本的其他数据，也不会修改应用设置。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("备份摘要") {
                LabeledContent("账单", value: L10n.localized("\(backup.counts.transactions) 笔"))
                LabeledContent("分类", value: L10n.localized("\(backup.counts.categories) 个"))
                LabeledContent("备份时间", value: DateDisplay.timestamp(backup.backupCreatedAt))
                LabeledContent("App 版本", value: backup.appVersion)
                LabeledContent("格式 / 数据库版本", value: "v\(backup.formatVersion) / v\(backup.schemaVersion)")
                LabeledContent("基准货币", value: backup.currency)
                if let scope = backup.exportScope {
                    LabeledContent("源文件范围", value: BackupScopeDescription.text(for: scope, categories: backup.categories))
                        .accessibilityIdentifier("restore.sourceScope")
                }
                if isScopedBackup {
                    Text("这是范围备份，只包含导出时选定的交易。它只能通过选择性合并恢复，不能完整替换。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if !isScopedBackup, app.pro.isPro {
                Section {
                    Picker("恢复方式", selection: $mode) {
                        Text("完整替换").tag(Mode.replaceAll)
                        Text("选择性合并").tag(Mode.merge)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("restore.mode")
                } footer: {
                    Text("完整替换会清空当前账本后使用备份；选择性合并只对所选范围新增/覆盖交易，保留其余数据。")
                }
            } else if !isScopedBackup {
                Section {
                    NavigationLink {
                        ProUpgradeView(featureTitle: "范围备份与合并")
                    } label: {
                        Label("选择性合并恢复为账页 Pro 功能", systemImage: "lock.fill")
                    }
                    .accessibilityIdentifier("restore.merge.proLock")
                }
            }

            if mode == .merge {
                BackupFilterEditor(draft: $filter, categories: backup.categories)

                Section {
                    Toggle("同 ID 记录用备份覆盖", isOn: $overwriteExisting)
                        .accessibilityIdentifier("restore.overwriteExisting")
                } footer: {
                    Text("默认关闭：当前账本已有相同 ID 的账单会跳过并保留当前内容。开启后会用备份里的对应账单覆盖；备份中没有的账单仍不会删除。")
                }

                Section("恢复预览") {
                    if let problem = filter.dateProblem {
                        Text(L10n.localized(problem))
                            .font(.footnote)
                            .foregroundStyle(.red)
                    } else if let mergePreviewError {
                        Text(L10n.localized(mergePreviewError))
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("restore.merge.error")
                    } else if let p = mergePreview {
                        LabeledContent("范围内账单", value: L10n.localized("\(p.selectedTransactions) 笔"))
                            .accessibilityIdentifier("restore.merge.selected")
                        LabeledContent("将新增", value: L10n.localized("\(p.addedTransactions) 笔"))
                        if overwriteExisting {
                            LabeledContent("将覆盖", value: L10n.localized("\(p.overwrittenTransactions) 笔"))
                        } else {
                            LabeledContent("将覆盖", value: L10n.localized("0 笔（同 ID 已存在 \(p.skippedTransactions) 笔，跳过）"))
                        }
                        LabeledContent("新增分类", value: L10n.localized("\(p.newCategories) 个"))
                        LabeledContent("新增标签", value: L10n.localized("\(p.newTags) 个"))
                        LabeledContent("新增导入批次", value: L10n.localized("\(p.newImportBatches) 个"))
                        LabeledContent("备份金额合计", value: L10n.localized("收入 \(Money.currency(p.selectedIncomeMinor)) · 支出 \(Money.currency(p.selectedExpenseMinor))"))
                        if p.unconvertedCount > 0 {
                            Text(L10n.localized("其中 \(p.unconvertedCount) 笔未换算，不计入合计"))
                                .font(.footnote)
                                .foregroundStyle(.orange)
                        }
                    } else if isPreviewing {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("正在计算恢复预览…")
                        }
                    }
                }

                Section {
                    Label("不会删除所选范围之外的当前数据", systemImage: "checkmark.shield")
                    Label("应用设置、常用配置、模板与汇率预设不会被修改", systemImage: "checkmark.shield")
                    Label("缺失的分类按 ID 或类型+分类路径复用；缺失的标签按名称复用", systemImage: "checkmark.shield")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            } else {
                Section {
                    Label("恢复前会自动生成当前数据的全量安全副本", systemImage: "checkmark.shield")
                    Label("完整备份会先在临时数据库中构建并校验，失败不会改动当前数据", systemImage: "checkmark.shield")
                    Label("校验通过后原子替换数据库，并立即刷新账单、搜索和统计", systemImage: "checkmark.shield")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }

            if let errorMessage {
                Section {
                    InlineNotice(icon: "exclamationmark.triangle.fill", text: errorMessage, tint: .red)
                        .accessibilityIdentifier("restore.error")
                }
            }
        }
        .listStyle(.insetGrouped)
        .disabled(isRestoring)
        .task(id: previewInput) { await refreshMergePreview() }
        .safeAreaInset(edge: .bottom) { bottomBar }
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            Button {
                if mode == .replaceAll { restoreFull() } else { restoreMerge() }
            } label: {
                HStack(spacing: 8) {
                    if isRestoring { ProgressView().tint(.white) }
                    Text(isRestoring ? "正在恢复…" : (mode == .replaceAll ? "确认恢复并替换当前数据" : "确认合并恢复"))
                        .font(.headline)
                }
                .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
            .tint(mode == .replaceAll ? .red : Color.accentColor)
            .disabled(isRestoring || !canSubmit)
            .accessibilityIdentifier(mode == .replaceAll ? "restore.confirm" : "restore.merge.confirm")
            Text(mode == .replaceAll
                 ? "此操作不能撤销；恢复前的数据仅保存在本机安全副本中。"
                 : "不会删除范围外数据；恢复前会自动保存当前全量安全副本。")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var scopedBackupProRequiredView: some View {
        Form {
            Section {
                Label("范围备份需要账页 Pro", systemImage: "lock.fill")
                    .font(.headline)
                Text("这份备份只包含部分交易，只能通过选择性合并恢复。完整 JSON 备份的完整替换仍然免费。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Section {
                NavigationLink {
                    ProUpgradeView(featureTitle: "范围备份与合并")
                } label: {
                    Label("查看账页 Pro", systemImage: "crown.fill")
                }
                .accessibilityIdentifier("restore.scoped.proUpgrade")
            }
        }
        .listStyle(.insetGrouped)
    }

    private var canSubmit: Bool {
        guard mode == .merge else { return true }
        guard mergePreviewError == nil, filter.dateProblem == nil, let mergePreview else { return false }
        return mergePreview.selectedTransactions > 0
    }

    private func refreshMergePreview() async {
        guard mode == .merge else {
            mergePreview = nil
            mergePreviewError = nil
            isPreviewing = false
            return
        }
        let scope = filter.scope
        if let problem = scope.validationProblem() {
            mergePreview = nil
            mergePreviewError = problem
            return
        }
        isPreviewing = true
        defer { isPreviewing = false }
        let manager = app.manager
        let backup = self.backup
        let policy: BackupMergePolicy = overwriteExisting ? .overwriteExisting : .skipExisting
        do {
            let p = try await Task.detached(priority: .utility) {
                try BackupMergeService.preview(backup: backup, scope: scope, policy: policy, manager: manager)
            }.value
            guard !Task.isCancelled else { return }
            mergePreview = p
            mergePreviewError = nil
        } catch {
            guard !Task.isCancelled else { return }
            mergePreview = nil
            mergePreviewError = error.localizedDescription
        }
    }

    private func restoreFull() {
        guard !isRestoring else { return }
        isRestoring = true
        errorMessage = nil
        let manager = app.manager
        let payload = data
        Task { @MainActor in
            await Task.yield()
            do {
                let restored = try await Task.detached(priority: .userInitiated) {
                    try BackupService.restore(data: payload, manager: manager)
                }.value
                app.dataDidChange()
                result = restored
                app.showToast("恢复完成")
            } catch {
                errorMessage = error.localizedDescription
                app.showToast("恢复失败，原数据未改变")
            }
            isRestoring = false
        }
    }

    private func restoreMerge() {
        guard !isRestoring else { return }
        guard app.pro.isPro else {
            errorMessage = "选择性合并恢复为账页 Pro 功能。"
            return
        }
        isRestoring = true
        errorMessage = nil
        let manager = app.manager
        let scope = filter.scope
        let policy: BackupMergePolicy = overwriteExisting ? .overwriteExisting : .skipExisting
        let backup = self.backup
        Task { @MainActor in
            await Task.yield()
            do {
                let merged = try await Task.detached(priority: .userInitiated) {
                    try BackupMergeService.merge(backup: backup, scope: scope, policy: policy, manager: manager)
                }.value
                app.dataDidChange()
                result = merged
                app.showToast("合并恢复完成")
            } catch {
                errorMessage = error.localizedDescription
                app.showToast("合并恢复失败，原数据未改变")
            }
            isRestoring = false
        }
    }

    private func successView(_ result: RestoreResult) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 58))
                    .foregroundStyle(Color.ledgerIncome)
                    .accessibilityHidden(true)
                Text("恢复完成")
                    .font(.title2.bold())
                Text("已从备份恢复 \(result.summary)。首页、搜索、统计和管理页面已使用恢复后的数据。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 8) {
                    Label("恢复前的数据安全副本", systemImage: "checkmark.shield")
                        .font(.subheadline.weight(.semibold))
                    Text(result.safetyBackupURL.lastPathComponent)
                        .font(.footnote.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    Text("安全副本保存在本 App 的 Application Support / PersonalLedger / SafetyBackups 目录，不会自动上传。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(uiColor: .secondarySystemBackground),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Button {
                    dismiss()
                } label: {
                    Text("完成")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("restore.done")
            }
            .padding(24)
        }
    }
}
