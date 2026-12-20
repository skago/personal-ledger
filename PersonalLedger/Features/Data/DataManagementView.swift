import SwiftUI
import UniformTypeIdentifiers

/// User-facing data lifecycle is intentionally one format only: a full JSON
/// backup. Legacy CSV/XLSX import code remains internal for existing regression
/// coverage but has no entry point in this page.
struct DataManagementView: View {
    @Environment(AppModel.self) private var app

    @State private var transactionCount = 0
    @State private var categoryCount = 0
    @State private var tagCount = 0
    @State private var merchantCount = 0
    @State private var dateRangeText = "还没有账单"
    @State private var showRestorePicker = false
    @State private var restoreSource: RestoreBackupSource?
    @State private var backupDocument: JSONBackupDocument?
    @State private var backupFileName = ""
    @State private var showBackupExporter = false
    @State private var errorMessage: String?
    @State private var loading = true
    @State private var isExportingBackup = false
    @State private var isReadingBackup = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("\(transactionCount) 笔账单", systemImage: "list.bullet.rectangle")
                            .font(.headline)
                        Spacer()
                        Text(L10n.localized(dateRangeText))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text("\(categoryCount) 个分类 · \(tagCount) 个标签 · \(merchantCount) 个常用商户")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            } header: {
                Text("账本概况")
            } footer: {
                Text("全部数据保存在这台设备的 App 沙盒中。删除 App 可能丢失本地数据，请定期主动备份。")
            }

            Section {
                NavigationLink {
                    if app.pro.isPro {
                        AutoBackupSettingsView()
                    } else {
                        ProUpgradeView(featureTitle: "自动备份")
                    }
                } label: {
                    dataActionRow(icon: "clock.arrow.circlepath", color: .teal,
                                  title: "自动备份",
                                  subtitle: autoBackupSubtitle)
                }
                .accessibilityIdentifier("data.autoBackup")
            } header: {
                Text("自动备份")
            } footer: {
                Text("可定时保存完整快照到本机、iCloud Drive 或其他云盘文件夹；仅在你启用后才会写入。自动备份为账页 Pro 功能。")
            }

            Section {
                NavigationLink {
                    if app.pro.isPro {
                        CustomBackupExportView()
                    } else {
                        ProUpgradeView(featureTitle: "范围备份与合并")
                    }
                } label: {
                    dataActionRow(icon: "line.3.horizontal.decrease.circle", color: .purple,
                                  title: "导出自定义备份…",
                                  subtitle: "按日期、收支类型和分类选择；自动带上必要的分类、标签、图标与导入批次")
                }
                .accessibilityIdentifier("data.customBackup")
            } header: {
                Text("自定义备份")
            } footer: {
                Text("自定义备份是范围备份（format_version 2），只含所选交易与引用数据；不含应用设置。范围导出与选择性合并为账页 Pro 功能。")
            }

            Section {
                Button {
                    createBackup()
                } label: {
                    dataActionRow(icon: "archivebox", color: .indigo,
                                  title: "导出完整 JSON 备份",
                                  subtitle: "包含全部账单、分类、标签、常用配置、设置、货币与汇率、分类图标和版本信息")
                }
                .accessibilityIdentifier("data.backupJSON")
                Button {
                    showRestorePicker = true
                } label: {
                    dataActionRow(icon: "arrow.counterclockwise", color: .orange,
                                  title: "从备份文件恢复…",
                                  subtitle: app.pro.isPro
                                      ? "完整备份可完整替换；也可以按日期、类型、分类选择性合并恢复"
                                      : "完整备份可完整替换；选择性合并为账页 Pro 功能")
                }
                .accessibilityIdentifier("data.restoreJSON")
            } header: {
                Text("JSON 完整备份")
            } footer: {
                Text("手动导出为可读 JSON；自动备份是压缩格式，两者都可用于完整恢复。包含敏感财务信息，请妥善保管；只有启用自动备份后才会写入你选择的位置。")
            }

            Section("备份内容") {
                Label("全部账单及原始金额、交易货币、基准货币和汇率快照", systemImage: "list.bullet")
                Label("分类、标签、常用分类、常用商户与自定义分类图标", systemImage: "square.grid.2x2")
                Label("应用设置、展示偏好、货币和汇率配置", systemImage: "gearshape")
                Label("schema_version、应用版本、导出时间和数量校验", systemImage: "checkmark.seal")
            }
            .font(.subheadline)
        }
        .listStyle(.insetGrouped)
        .navigationTitle("数据管理")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: app.dataVersion) { await load() }
        .fileImporter(isPresented: $showRestorePicker, allowedContentTypes: [.json, BackupFileCodec.compressedContentType]) { result in
            switch result {
            case .success(let url): loadRestoreFile(url)
            case .failure(let error): errorMessage = "无法选择备份文件：\(error.localizedDescription)"
            }
        }
        .fileExporter(isPresented: $showBackupExporter, document: backupDocument,
                      contentType: .json, defaultFilename: backupFileName) { result in
            switch result {
            case .success:
                app.showToast("完整备份已导出")
            case .failure(let error):
                app.showToast("备份导出失败：\(error.localizedDescription)")
            }
            backupDocument = nil
        }
        .sheet(item: $restoreSource) { source in
            NavigationStack {
                RestoreConfirmSheet(backup: source.backup, data: source.data)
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
                    .background(Color(uiColor: .systemBackground))
            }
        }
    }

    private var busyOverlayLabel: String? {
        if isExportingBackup { return "正在生成备份…" }
        if isReadingBackup { return "正在读取备份…" }
        if loading && transactionCount == 0 { return "正在读取数据概况…" }
        return nil
    }

    private func dataActionRow(icon: String, color: Color, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 31, height: 31)
                .background(color, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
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
        guard app.pro.isPro else {
            return L10n.localized("账页 Pro：自动保存快照到本机或 iCloud Drive")
        }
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
            } else {
                dateRangeText = "还没有账单"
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

    private func loadRestoreFile(_ url: URL) {
        guard !isReadingBackup else { return }
        isReadingBackup = true
        Task { @MainActor in
            await Task.yield()
            do {
                let decoded = try await Task.detached(priority: .userInitiated) {
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    let data = try Data(contentsOf: url)
                    return try BackupFileCodec.decode(data)
                }.value
                restoreSource = RestoreBackupSource(backup: decoded.backup, data: decoded.raw)
            } catch {
                errorMessage = error.localizedDescription
            }
            isReadingBackup = false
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
                backupDocument = JSONBackupDocument(data: data)
                backupFileName = CSVExportService.backupFileName()
                showBackupExporter = true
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
