import SwiftUI
import UniformTypeIdentifiers

private func safetyDateText(_ date: Date?) -> String {
    guard let date else { return L10n.localized("未知时间") }
    return DateDisplay.dateTime(date)
}

private func safetyDateRangeText(_ first: String?, _ last: String?) -> String {
    guard let first, let last else { return L10n.localized("没有账单") }
    if first == last { return first }
    return "\(first) – \(last)"
}

struct SafetyBackupListView: View {
    @Environment(AppModel.self) private var app
    @State private var items: [SafetyBackupItem] = []
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var pendingDelete: SafetyBackupItem?
    @State private var isDeleting = false
    @State private var deleteError: String?
    @State private var exportDocument: JSONBackupDocument?
    @State private var exportFileName = ""
    @State private var exportItemIsReadable = false
    @State private var feedback = TransferFeedback()
    @State private var showExporter = false
    @State private var isExporting = false
    @State private var exportError: String?

    var body: some View {
        List {
            Section {
                Text("这些是每次恢复前为保护当前账本而自动生成的安全副本。它们只保存在这台设备，删除 App 会一并删除，不能替代保存到其他位置的独立备份。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let loadError {
                Section {
                    Label(loadError, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                        .font(.footnote)
                }
            }

            if isLoading && items.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在读取安全副本…")
                        .foregroundStyle(.secondary)
                }
                .accessibilityIdentifier("safety.list.loading")
            } else if items.isEmpty {
                Section {
                    Text("还没有安全副本")
                        .foregroundStyle(.secondary)
                } footer: {
                    Text("执行恢复或导入前，App 会自动生成一份安全副本。已有历史安全副本不会被自动删除；可以在这里手动管理。")
                }
            } else {
                Section {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        NavigationLink {
                            SafetyBackupDetailView(item: item) {
                                Task { await load() }
                            }
                        } label: {
                            row(item)
                        }
                        .accessibilityIdentifier("safetyBackup.row.\(index)")
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button {
                                pendingDelete = item
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                            .tint(.red)
                            .accessibilityIdentifier("safetyBackup.swipe.delete.\(index)")
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button {
                                exportItem(item)
                            } label: {
                                Label("导出", systemImage: "square.and.arrow.up")
                            }
                            .tint(.accentColor)
                            .accessibilityIdentifier("safetyBackup.swipe.export.\(index)")
                        }
                        .contextMenu {
                            Button {
                                exportItem(item)
                            } label: {
                                Label("导出", systemImage: "square.and.arrow.up")
                            }
                            Button(role: .destructive) {
                                pendingDelete = item
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    Text("本机安全副本")
                } footer: {
                    Text("安全副本不会自动删除。导出、恢复或删除都只处理你选中的这一份；列表中有损坏文件时，其他副本仍可查看。删除 App 可能一并删除它们，请另行保存一份独立备份。")
                }
            }
        }
        .navigationTitle("安全副本")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .onChange(of: app.dataVersion) { _, _ in Task { await load() } }
        .refreshable { await load() }
        .alert("删除这份安全副本？", isPresented: Binding(
            get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }
        )) {
            Button("删除", role: .destructive) { deletePending() }
            Button("取消", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("只删除这份保存在本机的安全副本，不会修改当前账本。删除后无法恢复这份副本。")
        }
        .alert("无法删除安全副本", isPresented: Binding(
            get: { deleteError != nil }, set: { if !$0 { deleteError = nil } }
        )) {
            Button("知道了", role: .cancel) { deleteError = nil }
        } message: {
            Text(deleteError ?? "")
        }
        .transferFeedback($feedback)
        .fileExporter(isPresented: $showExporter, document: exportDocument,
                      contentType: .json, defaultFilename: exportFileName) { result in
            switch result {
            case .success:
                if exportItemIsReadable {
                    app.backupReminder.recordIndependentBackup(.safetyBackupExport)
                }
                feedback.show("安全副本已导出")
            case .failure(let error):
                exportError = error.localizedDescription
            }
            exportDocument = nil
        }
        .alert("无法导出安全副本", isPresented: Binding(
            get: { exportError != nil }, set: { if !$0 { exportError = nil } }
        )) {
            Button("知道了", role: .cancel) { exportError = nil }
        } message: {
            Text(exportError ?? "")
        }
    }

    @ViewBuilder
    private func row(_ item: SafetyBackupItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(safetyDateText(item.createdAt))
                    .font(.subheadline.weight(.medium))
                Spacer()
                if case .unreadable = item.state {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .accessibilityLabel("无法读取")
                }
            }
            switch item.state {
            case .readable(let summary):
                Text(L10n.localized("\(summary.transactionCount) 笔 · \(safetyDateRangeText(summary.firstTransactionDate, summary.lastTransactionDate))"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .unreadable(let message):
                Text(L10n.localized("无法读取此安全副本：\(message)"))
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .lineLimit(2)
            }
            Text(L10n.localized("\(ByteCountFormatter.string(fromByteCount: item.fileSize, countStyle: .file)) · \(item.fileName)"))
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
        .padding(.vertical, 2)
    }

    private func load() async {
        isLoading = true
        loadError = nil
        let manager = app.manager
        do {
            let loaded = try await Task.detached(priority: .utility) {
                try SafetyBackupStore.list(manager: manager)
            }.value
            guard !Task.isCancelled else { return }
            items = loaded
            isLoading = false
        } catch {
            guard !Task.isCancelled else { return }
            loadError = error.localizedDescription
            isLoading = false
        }
    }

    private func exportItem(_ item: SafetyBackupItem) {
        guard !isExporting else { return }
        isExporting = true
        let isReadable: Bool
        if case .readable = item.state { isReadable = true } else { isReadable = false }
        Task { @MainActor in
            do {
                let data = try await Task.detached(priority: .utility) {
                    try SafetyBackupStore.readData(for: item)
                }.value
                exportDocument = JSONBackupDocument(data: data)
                exportFileName = item.fileName
                exportItemIsReadable = isReadable
                showExporter = true
            } catch {
                exportError = error.localizedDescription
            }
            isExporting = false
        }
    }

    private func deletePending() {
        guard !isDeleting, let item = pendingDelete else { return }
        isDeleting = true
        pendingDelete = nil
        let manager = app.manager
        Task { @MainActor in
            do {
                try await Task.detached(priority: .utility) {
                    try SafetyBackupStore.delete(item, manager: manager)
                }.value
                app.showSuccessToast("安全副本已删除", once: .deletedSafetyCopy)
                await load()
            } catch {
                deleteError = error.localizedDescription
            }
            isDeleting = false
        }
    }
}

struct SafetyBackupDetailView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let item: SafetyBackupItem
    let onChanged: () -> Void

    @State private var exportDocument: JSONBackupDocument?
    @State private var exportFileName = ""
    @State private var feedback = TransferFeedback()
    @State private var showExporter = false
    @State private var restoreSource: RestoreBackupSource?
    @State private var showDeleteAlert = false
    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var exportError: String?

    private var readableSummary: SafetyBackupSummary? {
        if case .readable(let summary) = item.state { return summary }
        return nil
    }

    var body: some View {
        List {
            Section("文件") {
                LabeledContent("创建时间", value: safetyDateText(item.createdAt))
                LabeledContent("文件大小", value: ByteCountFormatter.string(fromByteCount: item.fileSize, countStyle: .file))
                Text(item.fileName)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }

            if let summary = readableSummary {
                Section("内容摘要") {
                    LabeledContent("账单数量", value: "\(summary.transactionCount) 笔")
                    LabeledContent("日期范围", value: safetyDateRangeText(summary.firstTransactionDate, summary.lastTransactionDate))
                    LabeledContent("分类 / 标签", value: "\(summary.categoryCount) / \(summary.tagCount)")
                    LabeledContent("基准货币", value: summary.baseCurrency)
                    LabeledContent("备份版本", value: "\(summary.schemaVersion) · \(summary.appVersion)")
                }
            } else if case .unreadable(let message) = item.state {
                Section("无法读取") {
                    Label("这个文件已损坏，或由不兼容的版本生成，无法用于恢复。", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .font(.subheadline)
                    Text(L10n.localized(message))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("你仍可导出原始文件留存或交给开发者排查；它不会影响其他安全副本或当前账本。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section {
                Button {
                    export()
                } label: {
                    Label("导出安全副本…", systemImage: "square.and.arrow.up")
                }
                .disabled(isWorking)
                .accessibilityIdentifier("safetyBackup.detail.export")

                Button {
                    prepareRestore()
                } label: {
                    Label("用此副本恢复…", systemImage: "arrow.counterclockwise")
                }
                .disabled(isWorking || readableSummary == nil)
                .accessibilityIdentifier("safetyBackup.detail.restore")
            } footer: {
                Text("用此副本恢复会用其中的全量账本替换当前账本。确认后，App 会先为当前账本再创建一份新的安全副本，再执行原子替换；校验失败不会改动当前账本。")
            }

            Section {
                Button(role: .destructive) {
                    showDeleteAlert = true
                } label: {
                    Label("删除这份安全副本…", systemImage: "trash")
                }
                .disabled(isWorking)
                .accessibilityIdentifier("safetyBackup.detail.delete")
            } footer: {
                Text("只会删除这一份保存在本机的安全副本，不会修改当前账本，也不会删除其他文件。删除后不能撤回这份副本。")
            }

            Section {
                Text("安全副本只保存在这台设备，删除 App 可能一并删除，不能替代保存到其他位置的独立备份。请把重要的完整备份另行保存到 iCloud Drive、Mac 或其他安全位置。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .navigationTitle("安全副本详情")
        .navigationBarTitleDisplayMode(.inline)
        .transferFeedback($feedback)
        .fileExporter(isPresented: $showExporter, document: exportDocument,
                      contentType: .json, defaultFilename: exportFileName) { result in
            switch result {
            case .success:
                if readableSummary != nil {
                    app.backupReminder.recordIndependentBackup(.safetyBackupExport)
                }
                feedback.show("安全副本已导出")
            case .failure(let error):
                exportError = error.localizedDescription
            }
            exportDocument = nil
        }
        .alert("无法导出安全副本", isPresented: Binding(
            get: { exportError != nil }, set: { if !$0 { exportError = nil } }
        )) {
            Button("知道了", role: .cancel) { exportError = nil }
        } message: { Text(exportError ?? "") }
        .alert("删除这份安全副本？", isPresented: $showDeleteAlert) {
            Button("删除", role: .destructive) { deleteItem() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("只删除这份保存在本机的安全副本，不会修改当前账本。删除后无法恢复这份副本。")
        }
        .alert("操作未完成", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { errorMessage = nil }
        } message: { Text(L10n.localized(errorMessage ?? "")) }
        .sheet(item: $restoreSource, onDismiss: {
            feedback.presentPending()
            onChanged()
        }) { source in
            NavigationStack {
                RestoreConfirmSheet(backup: source.backup, data: source.data, completion: $feedback.pending)
            }
        }
    }

    private func export() {
        guard !isWorking else { return }
        isWorking = true
        Task { @MainActor in
            do {
                let data = try await Task.detached(priority: .utility) {
                    try SafetyBackupStore.readData(for: item)
                }.value
                exportDocument = JSONBackupDocument(data: data)
                exportFileName = item.fileName
                showExporter = true
            } catch {
                errorMessage = error.localizedDescription
            }
            isWorking = false
        }
    }

    private func prepareRestore() {
        guard !isWorking, readableSummary != nil else { return }
        isWorking = true
        Task { @MainActor in
            do {
                let source = try await Task.detached(priority: .userInitiated) { () -> RestoreBackupSource in
                    let data = try SafetyBackupStore.readData(for: item)
                    let decoded = try BackupFileCodec.decode(data)
                    return RestoreBackupSource(backup: decoded.backup, data: decoded.raw)
                }.value
                restoreSource = source
            } catch {
                errorMessage = error.localizedDescription
            }
            isWorking = false
        }
    }

    private func deleteItem() {
        guard !isWorking else { return }
        isWorking = true
        let manager = app.manager
        Task { @MainActor in
            do {
                try await Task.detached(priority: .utility) {
                    try SafetyBackupStore.delete(item, manager: manager)
                }.value
                app.showSuccessToast("安全副本已删除", once: .deletedSafetyCopy)
                onChanged()
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
            isWorking = false
        }
    }
}
