import SwiftUI

/// Inline reminder UI (no modal, no notification permission, no remote push).
/// It is shown inside the data-management list only.
struct BackupReminderSection: View {
    @Environment(AppModel.self) private var app
    let transactionCount: Int
    let earliestTransactionDate: Date?
    let onExportFullBackup: () -> Void

    @State private var errorMessage: String?

    private var intervalDays: Int { app.appSettings.backupReminderDays }
    private var isDue: Bool {
        app.backupReminder.isReminderDue(intervalDays: intervalDays,
                                         hasTransactions: transactionCount > 0,
                                         earliestTransactionDate: earliestTransactionDate)
    }
    private var intervalBinding: Binding<Int> {
        Binding(get: { intervalDays }, set: { setInterval($0) })
    }

    var body: some View {
        Section {
            if isDue {
                VStack(alignment: .leading, spacing: 4) {
                    Label("该做一次独立完整备份了", systemImage: "bell.badge.fill")
                        .font(.headline)
                        .foregroundStyle(.orange)
                        .accessibilityIdentifier("backupReminder.due")
                    Text(L10n.localized("当前账本有 \(transactionCount) 笔账单。上次独立完整备份：\(lastBackupText)。"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button {
                    onExportFullBackup()
                } label: {
                    Label("导出完整备份…", systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("backupReminder.export")
                Button {
                    app.backupReminder.snooze(days: BackupReminderController.defaultSnoozeDays)
                } label: {
                    Label("稍后提醒（7 天后）", systemImage: "clock")
                }
                .accessibilityIdentifier("backupReminder.snooze")
            } else {
                Label(reminderStatusText, systemImage: intervalDays == 0 ? "bell.slash" : "checkmark.circle")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("backupReminder.status")
            }

            LabeledContent("上次独立完整备份") {
                Text(lastBackupSummary)
                    .multilineTextAlignment(.trailing)
                    .font(.subheadline)
            }
            .accessibilityIdentifier("backupReminder.last")

            Picker("提醒周期", selection: intervalBinding) {
                ForEach(BackupReminderController.intervalOptions, id: \.self) { days in
                    Text(intervalTitle(days)).tag(days)
                }
            }
            .accessibilityIdentifier("backupReminder.interval")
        } header: {
            Text("备份提醒")
        } footer: {
            Text("仅当你确实有一个保存到其他位置的独立完整备份后，才算已完成备份。安全副本、CSV、范围备份和仅保存在 App 沙盒里的本机自动快照都不算；写入所选文件夹也不代表已验证云同步成功。提醒只在数据管理页内出现，不会遮挡记账或保存。")
        }
        .alert("操作未完成", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { errorMessage = nil }
        } message: {
            Text(L10n.localized(errorMessage ?? ""))
        }
    }

    private var lastBackupSummary: String {
        guard let date = app.backupReminder.lastIndependentBackupAt else {
            return L10n.localized("尚未独立完整备份")
        }
        let kind = app.backupReminder.lastBackupKind?.label ?? L10n.localized("完整备份")
        return "\(DateDisplay.dateTime(date)) · \(kind)"
    }

    private var lastBackupText: String {
        guard let date = app.backupReminder.lastIndependentBackupAt else {
            return L10n.localized("尚未进行")
        }
        return DateDisplay.dateTime(date)
    }

    private var reminderStatusText: String {
        if intervalDays == 0 { return L10n.localized("提醒已关闭") }
        if transactionCount == 0 { return L10n.localized("还没有账单") }
        if let snoozed = app.backupReminder.snoozedUntil, snoozed > Date() {
            return L10n.localized("已推迟到 \(DateDisplay.dateTime(snoozed))")
        }
        return L10n.localized("当前无需提醒")
    }

    private func setInterval(_ days: Int) {
        guard BackupReminderController.intervalOptions.contains(days) else { return }
        do {
            try app.updateBackupReminderDays(days)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func intervalTitle(_ days: Int) -> String {
        switch days {
        case 0: L10n.localized("关闭")
        case 7: L10n.localized("7 天")
        case 30: L10n.localized("30 天")
        case 90: L10n.localized("90 天")
        default: "\(days)"
        }
    }
}
