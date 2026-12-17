import SwiftUI

struct RestoreConfirmSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let backup: LedgerBackup
    let data: Data

    @State private var isRestoring = false
    @State private var errorMessage: String?
    @State private var result: RestoreResult?

    var body: some View {
        Group {
            if let result {
                successView(result)
            } else {
                confirmationView
            }
        }
        .navigationTitle(result == nil ? "恢复完整备份" : "恢复完成")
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
    }

    private var confirmationView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("用这个备份替换当前本地数据？", systemImage: "exclamationmark.triangle.fill")
                        .font(.title3.bold())
                        .foregroundStyle(.orange)
                    Text("恢复是完整替换，不是合并。当前账本里的账单、分类、标签、常用配置、设置与导入批次都会被备份中的内容取代。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("备份摘要")
                        .font(.headline)
                    HStack(spacing: 0) {
                        restoreMetric("账单", backup.counts.transactions)
                        Divider().frame(height: 30)
                        restoreMetric("分类", backup.counts.categories)
                        Divider().frame(height: 30)
                        restoreMetric("标签", backup.counts.tags)
                        Divider().frame(height: 30)
                        restoreMetric("常用分类", backup.counts.favoriteCategories ?? backup.favoriteCategories?.count ?? 0)
                        Divider().frame(height: 30)
                        restoreMetric("常用商户", backup.counts.merchantPresets ?? backup.merchantPresets?.count ?? 0)
                    }
                    Divider()
                    restoreInfoRow("备份时间", DateDisplay.timestamp(backup.backupCreatedAt))
                    restoreInfoRow("App 版本", backup.appVersion)
                    restoreInfoRow("备份格式 / 数据库版本", "v\(backup.formatVersion) / v\(backup.schemaVersion)")
                    restoreInfoRow("货币", backup.currency)
                    restoreInfoRow("导入批次", "\(backup.counts.importBatches) 个")
                }
                .padding(14)
                .background(Color(uiColor: .secondarySystemBackground),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                VStack(alignment: .leading, spacing: 10) {
                    Label("恢复前会自动生成当前数据的安全副本", systemImage: "checkmark.shield")
                    Label("备份会先在临时数据库中构建并校验，失败不会改动当前数据", systemImage: "checkmark.shield")
                    Label("校验通过后原子替换数据库，并立即刷新账单、搜索和统计", systemImage: "checkmark.shield")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)

                if let errorMessage {
                    InlineNotice(icon: "exclamationmark.triangle.fill", text: errorMessage, tint: .red)
                        .accessibilityIdentifier("restore.error")
                }
            }
            .padding(20)
        }
        .background(Color(uiColor: .systemBackground))
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Button {
                    restore()
                } label: {
                    HStack(spacing: 8) {
                        if isRestoring { ProgressView().tint(.white) }
                        Text(isRestoring ? "正在恢复…" : "确认恢复并替换当前数据")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(isRestoring)
                .accessibilityIdentifier("restore.confirm")
                Text("此操作不能撤销；恢复前的数据仅保存在本机安全副本中。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.bar)
        }
    }

    private func restoreMetric(_ title: String, _ count: Int) -> some View {
        VStack(spacing: 3) {
            Text("\(count)")
                .font(.headline)
                .monospacedDigit()
            Text(L10n.localized(title)).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func restoreInfoRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(L10n.localized(title)).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(L10n.localized(value)).multilineTextAlignment(.trailing)
                .monospacedDigit()
        }
        .font(.footnote)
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

    private func restore() {
        guard !isRestoring else { return }
        isRestoring = true
        errorMessage = nil
        Task { @MainActor in
            await Task.yield()
            do {
                let restored = try BackupService.restore(data: data, manager: app.manager)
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
}
