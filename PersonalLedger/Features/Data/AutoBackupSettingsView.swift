import SwiftUI
import UniformTypeIdentifiers

struct AutoBackupSettingsView: View {
    @Environment(AppModel.self) private var app

    @State private var feedback = TransferFeedback()
    @State private var showFolderPicker = false
    @State private var pickerError: String?

    private var controller: AutoBackupController { app.autoBackup }

    var body: some View {
        Form {
            Section {
                Toggle("自动备份", isOn: Binding(
                    get: { controller.isEnabled },
                    set: { newValue in Task { await controller.setEnabled(newValue) } }
                ))
                .accessibilityIdentifier("autoBackup.enabled")
            } footer: {
                Text("自动备份会在数据变化后合并写入一份完整快照，并在 App 回到前台时补加检查。备份不是云同步；恢复仍需手动选择备份文件并覆盖当前账本。")
            }

            Section {
                destinationRow(.local)
                destinationRow(.folder)
                if controller.destination == .folder {
                    if let name = controller.folderDisplayName {
                        LabeledContent("当前文件夹", value: name)
                            .accessibilityIdentifier("autoBackup.folderName")
                    } else {
                        Text("尚未选择文件夹")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }
            } header: {
                Text("备份位置")
            } footer: {
                Text("“选择的文件夹”通过系统“文件”选择器选择，可选择 iCloud Drive、Google Drive、OneDrive 等支持文件夹的云盘。首次授权后自动记住书签；书签失效时需要重新选择。")
            }

            Section {
                Picker("保留最近", selection: Binding(
                    get: { controller.retainedCount },
                    set: { controller.setRetainedCount($0) }
                )) {
                    ForEach(AutoBackupController.retentionOptions, id: \.self) { count in
                        Text(L10n.localized("\(count) 份")).tag(count)
                    }
                }
                .accessibilityIdentifier("autoBackup.retention")
            } header: {
                Text("保留策略")
            } footer: {
                Text("只清理本 App 创建的旧自动备份，不会删除同一文件夹中的其他文件。")
            }

            Section("状态") {
                if controller.isBackingUp {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("正在备份…")
                    }
                    .accessibilityIdentifier("autoBackup.running")
                }
                if let last = controller.lastSuccessAt {
                    LabeledContent("上次成功备份") {
                        Text(last.formatted(.dateTime.year().month().day().hour().minute()))
                            .monospacedDigit()
                    }
                    .accessibilityIdentifier("autoBackup.lastSuccess")
                } else {
                    Text("尚未完成过自动备份")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if let bytes = controller.lastBackupBytes {
                    LabeledContent("上次备份大小", value: ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))
                }
                if let message = controller.lastErrorMessage {
                    Text(L10n.localized(message))
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .accessibilityIdentifier("autoBackup.error")
                }
                if let localStatus = localStatusText {
                    Text(L10n.localized(localStatus))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Button {
                    Task {
                        let success = await controller.backupNow(reason: .manual)
                        if success {
                            feedback.show("自动备份已完成")
                        } else {
                            app.showToast("自动备份失败", style: .failure)
                        }
                    }
                } label: {
                    Label(controller.isEnabled ? "立即备份" : "请先启用自动备份", systemImage: "arrow.clockwise")
                }
                .disabled(!controller.isEnabled || controller.isBackingUp)
                .accessibilityIdentifier("autoBackup.now")
            } footer: {
                Text("本机备份保存在 App 的文稿目录，可在“文件 → 我的 iPhone → 社区记账 → AutoBackups”查看。删除 App 会同时删除本机备份；重要数据仍建议另存到 iCloud Drive 或其他云盘。")
                    .accessibilityIdentifier("autoBackup.localHint")
            }
        }
        .ledgerGroupedList()
        .transferFeedback($feedback)
        .navigationTitle("自动备份")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $showFolderPicker, allowedContentTypes: [.folder]) { result in
            switch result {
            case .success(let url):
                do {
                    try controller.setFolder(url)
                    pickerError = nil
                } catch {
                    pickerError = error.localizedDescription
                }
            case .failure(let error):
                pickerError = error.localizedDescription
            }
        }
        .alert("无法选择备份文件夹", isPresented: Binding(
            get: { pickerError != nil },
            set: { if !$0 { pickerError = nil } }
        )) {
            Button("知道了", role: .cancel) { pickerError = nil }
        } message: {
            Text(pickerError ?? "")
        }
    }

    private var localStatusText: String? {
        guard controller.isEnabled else { return nil }
        if controller.destination == .local { return "位置：本机" }
        if let name = controller.folderDisplayName { return "位置：\(name)" }
        return nil
    }

    private func destinationRow(_ destination: AutoBackupDestination) -> some View {
        Button {
            switch destination {
            case .local:
                Task { await controller.setDestinationToLocal() }
            case .folder:
                showFolderPicker = true
            }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: destination == .local ? "iphone" : "folder")
                    .foregroundStyle(.secondary)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(destination == .local ? "本机" : "选择的文件夹（iCloud Drive / 其他云盘）")
                        .foregroundStyle(.primary)
                    Text(destination == .local
                         ? "保存在 App 的文稿目录，可由 Files 访问"
                         : "通过系统文件选择器选择已授权的文件夹")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                if controller.destination == destination && (destination == .local || controller.hasFolderSelection) {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(destination == .local ? "autoBackup.destination.local" : "autoBackup.destination.folder")
    }
}
