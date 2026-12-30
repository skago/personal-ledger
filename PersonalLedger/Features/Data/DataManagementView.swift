import SwiftUI
import UniformTypeIdentifiers

/// Data management page: full JSON backup/restore, safety-copy rollback,
/// readable CSV import/export and the lightweight backup reminder.
struct DataManagementView: View {
    enum StartAction: Hashable { case backup, importCSV, exportCSV }
    var startAction: StartAction? = nil
    @State private var started = false
    @Environment(AppModel.self) private var app

    @State private var transactionCount = 0
    @State private var categoryCount = 0
    @State private var tagCount = 0
    @State private var merchantCount = 0
    @State private var dateRangeText = "还没有账单"
    @State private var earliestTransactionDate: Date?
    @State private var showRestorePicker = false
    @State private var restoreSource: RestoreBackupSource?
    @State private var exportType: UTType = .json
    @State private var feedback = TransferFeedback()
    @State private var errorMessage: String?
    @State private var loading = true
    @State private var isExportingBackup = false
    @State private var isReadingBackup = false
    @State private var exportDocument: LedgerExportDocument?
    @State private var exportFileName = ""
    @State private var showExporter = false
    @State private var isExportingCSV = false
    @State private var showImportPicker = false
    @State private var importTable: ImportTableSource?
    @State private var isReadingImport = false
    @State private var didAutoOpenUITestImport = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label(L10n.localized("\(transactionCount) 笔账单"), systemImage: "list.bullet.rectangle")
                            .font(.headline)
                        Spacer()
                        Text(L10n.localized(dateRangeText))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text(L10n.localized("\(categoryCount) 个分类 · \(tagCount) 个标签 · \(merchantCount) 个常用商户"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            } header: {
                Text("账本概况")
            } footer: {
                Text("全部数据保存在这台设备的 App 沙盒中。删除 App 可能丢失本地数据，请定期主动备份。")
            }

            BackupReminderSection(transactionCount: transactionCount,
                                  earliestTransactionDate: earliestTransactionDate,
                                  onExportFullBackup: createBackup)

            Section {
                NavigationLink {
                        AutoBackupSettingsView()
                } label: {
                    dataActionRow(icon: "clock.arrow.circlepath",
                                  tint: .ledgerSage, softTint: .ledgerSageSoft,
                                  title: "自动备份",
                                  subtitle: autoBackupSubtitle)
                }
                .accessibilityIdentifier("data.autoBackup")
            } header: {
                Text("自动备份")
            } footer: {
                Text("可定时保存完整快照到本机、iCloud Drive 或其他云盘文件夹；仅在你启用后才会写入。")
            }
            .listRowBackground(Color.ledgerCard)

            Section {
                NavigationLink {
                        CustomBackupExportView()
                } label: {
                    dataActionRow(icon: "line.3.horizontal.decrease.circle",
                                  tint: .ledgerSlate, softTint: .ledgerSlateSoft,
                                  title: "导出自定义备份…",
                                  subtitle: "按日期、收支类型和分类选择；自动带上必要的分类、标签、图标与导入批次")
                }
                .accessibilityIdentifier("data.customBackup")
            } header: {
                Text("自定义备份")
            } footer: {
                Text("自定义备份是范围备份（format_version 2），只含所选交易与引用数据；不含应用设置。可用它选择性合并恢复。")
            }
            .listRowBackground(Color.ledgerCard)

            Section {
                Button {
                    createBackup()
                } label: {
                    dataActionRow(icon: "archivebox",
                                  tint: .ledgerSage, softTint: .ledgerSageSoft,
                                  title: "导出完整 JSON 备份",
                                  subtitle: "包含全部账单、分类、标签、常用配置、设置、货币与汇率、分类图标和版本信息")
                }
                .accessibilityIdentifier("data.backupJSON")
                Button {
                    showRestorePicker = true
                } label: {
                    dataActionRow(icon: "arrow.counterclockwise",
                                  tint: .ledgerGold, softTint: .ledgerGoldSoft,
                                  title: "从备份文件恢复…",
                                  subtitle: "完整备份可完整替换；也可以按日期、类型、分类选择性合并恢复")
                }
                .accessibilityIdentifier("data.restoreJSON")
            } header: {
                Text("JSON 完整备份")
            } footer: {
                Text("手动导出为可读 JSON；自动备份是压缩格式，两者都可用于完整恢复。包含敏感财务信息，请妥善保管；只有启用自动备份后才会写入你选择的位置。")
            }
            .listRowBackground(Color.ledgerCard)

            Section {
                NavigationLink {
                    SafetyBackupListView()
                } label: {
                    dataActionRow(icon: "clock.arrow.circlepath",
                                  tint: .ledgerInk, softTint: .ledgerInkSoft,
                                  title: "安全副本",
                                  subtitle: "查看、导出、删除或使用恢复前自动生成的本机副本回滚")
                }
                .accessibilityIdentifier("data.safetyBackups")
            } header: {
                Text("恢复前安全副本")
            } footer: {
                Text("每次恢复或导入前自动生成，显示为“安全副本”管理入口。只保存在本机，删除 App 会一并删除；不能替代保存到其他位置的独立备份。")
            }
            .listRowBackground(Color.ledgerCard)

            Section {
                Button {
                    exportCSV()
                } label: {
                    dataActionRow(icon: "tablecells",
                                  tint: .ledgerSage, softTint: .ledgerSageSoft,
                                  title: "导出全部账单为 CSV…",
                                  subtitle: "方便在 Excel、Numbers 中查看和整理；包含原始币种、基准金额与汇率快照")
                }
                .accessibilityIdentifier("data.exportCSV")
                Button {
                    showImportPicker = true
                } label: {
                    dataActionRow(icon: "square.and.arrow.down",
                                  tint: .ledgerSlate, softTint: .ledgerSlateSoft,
                                  title: "导入 CSV 账单…",
                                  subtitle: "识别字段、预览、检查异常和重复，确认后在事务中写入并先生成安全副本")
                }
                .accessibilityIdentifier("data.import")
            } header: {
                Text("CSV 账单")
            } footer: {
                Text("CSV 用于阅读、整理和迁移账单；它不是完整应用备份，不包含所有设置、常用配置等。完整账本备份和恢复请使用 JSON / .plbackup。")
            }
            .listRowBackground(Color.ledgerCard)

            Section("备份内容") {
                Label("全部账单及原始金额、交易货币、基准货币和汇率快照", systemImage: "list.bullet")
                Label("分类、标签、常用分类、常用商户与自定义分类图标", systemImage: "square.grid.2x2")
                Label("应用设置、展示偏好、货币和汇率配置", systemImage: "gearshape")
                Label("schema_version、应用版本、导出时间和数量校验", systemImage: "checkmark.seal")
            }
            .font(.subheadline)
            .listRowBackground(Color.ledgerCard)
        }
        .ledgerGroupedList()
        .navigationTitle("数据管理")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: app.dataVersion) {
            await load()
            if let startAction, !started, !Task.isCancelled {
                started = true
                switch startAction {
                case .backup: createBackup()
                case .importCSV: showImportPicker = true
                case .exportCSV: exportCSV()
                }
            }
            // DEBUG UI-test hook: open the deterministic duplicate-review
            // fixture once without automating the system Files picker. This is
            // nil for every production / ordinary test launch.
            if !didAutoOpenUITestImport, let table = app.uiTestImportReviewTable {
                didAutoOpenUITestImport = true
                importTable = ImportTableSource(table: table)
            }
        }
        .fileImporter(isPresented: $showRestorePicker, allowedContentTypes: [.json, BackupFileCodec.compressedContentType]) { result in
            switch result {
            case .success(let url): loadRestoreFile(url)
            case .failure(let error): errorMessage = "无法选择备份文件：\(error.localizedDescription)"
            }
        }
        .transferFeedback($feedback)
        // Keep one exporter on this screen so both formats can present the system picker.
        .fileExporter(isPresented: $showExporter, document: exportDocument,
                      contentType: exportType, defaultFilename: exportFileName) { result in
            switch result {
            case .success:
                if exportType == .json {
                    app.backupReminder.recordIndependentBackup(.manualFullJSONExport)
                    feedback.show("完整备份已导出")
                } else {
                    feedback.show("CSV 已导出")
                }
            case .failure(let error):
                errorMessage = exportType == .json
                    ? "备份导出失败：\(error.localizedDescription)"
                    : "CSV 导出失败：\(error.localizedDescription)"
            }
            exportDocument = nil
        }
        .fileImporter(isPresented: $showImportPicker,
                      allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .delimitedText, LedgerUTType.xlsx]) { result in
            switch result {
            case .success(let url): loadImportFile(url)
            case .failure(let error): errorMessage = "无法选择导入文件：\(error.localizedDescription)"
            }
        }
        .sheet(item: $restoreSource, onDismiss: { feedback.presentPending() }) { source in
            NavigationStack {
                RestoreConfirmSheet(backup: source.backup, data: source.data, completion: $feedback.pending)
            }
        }
        .sheet(item: $importTable, onDismiss: { feedback.presentPending() }) { source in
            NavigationStack {
                ImportFlowView(table: source.table, completion: $feedback.pending)
            }
        }
        .alert("操作未完成", isPresented: errorBinding) {
            Button("知道了", role: .cancel) { errorMessage = nil }
        } message: {
            Text(L10n.localized(errorMessage ?? ""))
        }
        .overlay {
            if let label = busyOverlayLabel {
                LoadingStateView(label: label)
                    .background(Color.ledgerCanvas)
            }
        }
    }

    private var busyOverlayLabel: String? {
        if isExportingBackup { return "正在生成备份…" }
        if isReadingBackup { return "正在读取备份…" }
        if isExportingCSV { return "正在生成 CSV…" }
        if isReadingImport { return "正在读取导入文件…" }
        if loading && transactionCount == 0 { return "正在读取数据概况…" }
        return nil
    }

    private func dataActionRow(icon: String, tint: Color, softTint: Color,
                               title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            LedgerIconBadge(systemImage: icon, tint: tint, softTint: softTint)
            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringKey(title)).font(.body).foregroundStyle(.primary)
                Text(LocalizedStringKey(subtitle))
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    }

    private var autoBackupSubtitle: String {
        guard app.autoBackup.isEnabled else {
            return L10n.localized("开启后自动保存最近快照到本机、iCloud Drive 或其他云盘")
        }
        let place = app.autoBackup.destination == .local
            ? L10n.localized("本机")
            : L10n.localized("选择的文件夹")
        return L10n.localized("已开启 · \(place) · 可查看上次成功时间")
    }

    private func load() async {
        do {
            let transactions = try await app.transactions.totalCountAsync()
            let range = try await app.transactions.dateRangeAsync()
            let categories = try await app.categories.countAsync()
            let tags = try await app.tags.countAsync()
            let merchants = try await app.merchants.countAsync()
            guard !Task.isCancelled else { return }
            transactionCount = transactions
            if let range {
                dateRangeText = "\(range.first.string) – \(range.last.string)"
                earliestTransactionDate = range.first.date
            } else {
                dateRangeText = "还没有账单"
                earliestTransactionDate = nil
            }
            categoryCount = categories
            tagCount = tags
            merchantCount = merchants
            loading = false
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
            loading = false
        }
    }

    private nonisolated static func coordinatedRead<T>(url: URL, reader: (URL) throws -> T) throws -> T {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        var coordinatorError: NSError?
        var result: Result<T, Error>?
        NSFileCoordinator(filePresenter: nil).coordinate(
            readingItemAt: url, options: [], error: &coordinatorError
        ) { coordinatedURL in
            result = Result { try reader(coordinatedURL) }
        }
        if let coordinatorError { throw coordinatorError }
        guard let result else {
            throw LedgerError.file("无法读取所选文件，请重试。")
        }
        return try result.get()
    }

    private func loadRestoreFile(_ url: URL) {
        guard !isReadingBackup else { return }
        isReadingBackup = true
        Task { @MainActor in
            await Task.yield()
            do {
                let decoded = try await Task.detached(priority: .userInitiated) {
                    try Self.coordinatedRead(url: url) { coordinatedURL in
                        let data = try Data(contentsOf: coordinatedURL)
                        return try BackupFileCodec.decode(data)
                    }
                }.value
                restoreSource = RestoreBackupSource(backup: decoded.backup, data: decoded.raw)
            } catch {
                errorMessage = error.localizedDescription
            }
            isReadingBackup = false
        }
    }

    private func exportCSV() {
        guard !isExportingCSV else { return }
        isExportingCSV = true
        let manager = app.manager
        Task { @MainActor in
            await Task.yield()
            do {
                let data = try await Task.detached(priority: .userInitiated) {
                    let details = try TransactionRepository(manager: manager)
                        .allDetails(matching: SearchFilter(sort: .dateAsc))
                    return CSVExportService.makeCSV(details: details)
                }.value
                exportType = .commaSeparatedText
                exportDocument = LedgerExportDocument(data: data)
                exportFileName = CSVExportService.fileName()
                showExporter = true
            } catch {
                errorMessage = "生成 CSV 失败：\(error.localizedDescription)"
            }
            isExportingCSV = false
        }
    }

    private func loadImportFile(_ url: URL) {
        guard !isReadingImport else { return }
        isReadingImport = true
        Task { @MainActor in
            await Task.yield()
            do {
                let table = try await Task.detached(priority: .userInitiated) {
                    try Self.coordinatedRead(url: url) { coordinatedURL in
                        try TabularFile.load(url: coordinatedURL)
                    }
                }.value
                importTable = ImportTableSource(table: table)
            } catch {
                errorMessage = error.localizedDescription
            }
            isReadingImport = false
        }
    }

    private func createBackup() {
        guard !isExportingBackup else { return }
        isExportingBackup = true
        let manager = app.manager
        Task { @MainActor in
            await Task.yield()
            do {
                let data = try await Task.detached(priority: .userInitiated) {
                    let backup = try BackupService.makeBackup(manager: manager)
                    return try BackupService.encode(backup)
                }.value
                exportType = .json
                exportDocument = LedgerExportDocument(data: data)
                exportFileName = CSVExportService.backupFileName()
                showExporter = true
            } catch {
                errorMessage = "生成备份失败：\(error.localizedDescription)"
            }
            isExportingBackup = false
        }
    }
}

struct RestoreBackupSource: Identifiable {
    let id = UUID()
    let backup: LedgerBackup
    let data: Data
}

struct ImportTableSource: Identifiable {
    let id = UUID()
    let table: TabularFile
}

/// Keep feedback in the current presentation, including nested safety-copy sheets.
struct TransferFeedback {
    struct Notice: Identifiable {
        let id = UUID()
        let message: String
    }

    private(set) var notice: Notice?
    var pending: String?

    mutating func show(_ message: String) {
        notice = Notice(message: message)
    }

    // Only a committed import/restore sets pending. Wait until the result sheet closes.
    mutating func presentPending() {
        guard let pending else { return }
        self.pending = nil
        show(pending)
    }

    mutating func clear(_ id: UUID) {
        if notice?.id == id { notice = nil }
    }
}

extension View {
    func transferFeedback(_ feedback: Binding<TransferFeedback>) -> some View {
        overlay(alignment: .top) {
            if let notice = feedback.wrappedValue.notice {
                let message = L10n.localized(notice.message)
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.ledgerIncome)
                        .accessibilityHidden(true)
                    Text(verbatim: message)
                        .font(.subheadline.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("transfer.completed")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                .padding()
                .allowsHitTesting(false)
                .id(notice.id)
                .task(id: notice.id) {
                    do {
                        try await Task.sleep(for: .milliseconds(400))
                        AccessibilityNotification.Announcement(message).post()
                        try await Task.sleep(for: .seconds(4))
                        feedback.wrappedValue.clear(notice.id)
                    } catch { return }
                }
            }
        }
    }
}
