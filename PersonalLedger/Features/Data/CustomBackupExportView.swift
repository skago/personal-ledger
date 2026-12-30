import SwiftUI

struct CustomBackupExportView: View {
    @Environment(AppModel.self) private var app

    @State private var draft = BackupFilterDraft()
    @State private var categories: [CategoryRecord] = []
    @State private var preview: BackupScopeSummary?
    @State private var previewError: String?
    @State private var isPreviewing = false
    @State private var isPreparing = false
    @State private var exportDocument: JSONBackupDocument?
    @State private var exportFileName = ""
    @State private var feedback = TransferFeedback()
    @State private var showExporter = false
    @State private var errorMessage: String?

    var body: some View {
        Form {
            BackupFilterEditor(draft: $draft, categories: categories)

            Section("预览") {
                if let problem = draft.dateProblem {
                    Text(L10n.localized(problem))
                        .font(.footnote)
                        .foregroundStyle(.red)
                } else if let previewError {
                    Text(L10n.localized(previewError))
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("customBackup.preview.error")
                } else if let preview {
                    if preview.transactionCount == 0 {
                        Label("没有符合当前范围的交易", systemImage: "tray")
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("customBackup.preview.empty")
                    } else {
                        LabeledContent("将导出", value: L10n.localized("\(preview.transactionCount) 笔"))
                            .accessibilityIdentifier("customBackup.preview.count")
                        LabeledContent("收入合计", value: Money.currency(preview.incomeMinor))
                        LabeledContent("支出合计", value: Money.currency(preview.expenseMinor))
                        LabeledContent("日期范围", value: dateRangeText(preview))
                        LabeledContent("涉及", value: L10n.localized("\(preview.categoryCount) 个分类 · \(preview.tagCount) 个标签"))
                        if preview.unconvertedCount > 0 {
                            Text(L10n.localized("其中 \(preview.unconvertedCount) 笔未换算，不计入收入/支出合计"))
                                .font(.footnote)
                                .foregroundStyle(.orange)
                        }
                    }
                } else if isPreviewing {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("正在计算范围…")
                    }
                }
            }

            Section {
                Button {
                    exportBackup()
                } label: {
                    HStack {
                        if isPreparing { ProgressView().tint(.white) }
                        Text(isPreparing ? "正在生成…" : "导出自定义备份…")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .disabled(isPreparing || preview == nil || (preview?.transactionCount ?? 0) == 0 || previewError != nil)
                .accessibilityIdentifier("customBackup.export")
            } footer: {
                Text("自定义备份（format_version 2）只包含所选交易及其引用的分类、标签、分类图标、导入批次和汇率历史；不包含应用设置，也不包含未引用的常用配置。恢复时只能通过选择性合并，不会覆盖范围外数据。")
            }
        }
        .ledgerGroupedList()
        .navigationTitle("导出自定义备份")
        .navigationBarTitleDisplayMode(.inline)
        .task { loadCategoriesAndRange() }
        .task(id: draft) { await refreshPreview() }
        .transferFeedback($feedback)
        .fileExporter(isPresented: $showExporter, document: exportDocument,
                      contentType: .json, defaultFilename: exportFileName) { result in
            switch result {
            case .success:
                feedback.show("自定义备份已导出")
            case .failure(let error):
                app.showToast("备份导出失败：\(error.localizedDescription)", style: .failure)
            }
            exportDocument = nil
        }
        .alert("操作未完成", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { errorMessage = nil }
        } message: {
            Text(L10n.localized(errorMessage ?? ""))
        }
    }

    private func dateRangeText(_ preview: BackupScopeSummary) -> String {
        guard let first = preview.firstDate, let last = preview.lastDate else {
            return L10n.localized("无")
        }
        return "\(first) ～ \(last)"
    }

    private func loadCategoriesAndRange() {
        categories = (try? app.categories.fetchAll()) ?? []
        if let range = try? app.transactions.dateRange() {
            draft.startDate = range.first.date
            draft.endDate = range.last.date
        }
    }

    private func refreshPreview() async {
        isPreviewing = true
        defer { isPreviewing = false }

        let scope = draft.scope
        if let problem = scope.validationProblem() {
            preview = nil
            previewError = problem
            return
        }
        let manager = app.manager
        do {
            let summary = try await Task.detached(priority: .utility) {
                try BackupService.previewScopedBackup(manager: manager, scope: scope)
            }.value
            guard !Task.isCancelled else { return }
            preview = summary
            previewError = nil
        } catch {
            guard !Task.isCancelled else { return }
            preview = nil
            previewError = error.localizedDescription
        }
    }

    private func exportBackup() {
        guard !isPreparing else { return }
        isPreparing = true
        errorMessage = nil
        let manager = app.manager
        let scope = draft.scope
        Task { @MainActor in
            await Task.yield()
            do {
                let data = try await Task.detached(priority: .userInitiated) {
                    let backup = try BackupService.makeScopedBackup(manager: manager, scope: scope)
                    return try BackupService.encode(backup)
                }.value
                exportDocument = JSONBackupDocument(data: data)
                exportFileName = CSVExportService.customBackupFileName()
                showExporter = true
            } catch {
                errorMessage = error.localizedDescription
            }
            isPreparing = false
        }
    }
}
