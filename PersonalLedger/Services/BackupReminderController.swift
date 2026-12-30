import Foundation
import Observation

/// What independently produced a full backup. Local automatic snapshots,
/// safety copies kept inside the app, CSV exports and scoped backups are
/// deliberately absent: none of them is an independent full backup.
enum IndependentBackupKind: String, Codable, Sendable {
    case manualFullJSONExport
    case externalFolderSnapshot
    case safetyBackupExport

    var label: String {
        switch self {
        case .manualFullJSONExport: L10n.localized("完整 JSON 导出")
        case .externalFolderSnapshot: L10n.localized("写入所选文件夹的完整快照")
        case .safetyBackupExport: L10n.localized("导出的安全副本")
        }
    }
}

struct BackupReminderRecord: Codable, Equatable, Sendable {
    var completedAt: Date
    var kind: IndependentBackupKind
}

/// Lightweight local reminder state. It only stores the last successful
/// independent full backup and a snooze deadline in this device's UserDefaults;
/// it is not a backup, not a purchase state and is never uploaded.
@MainActor
@Observable
final class BackupReminderController {
    static let intervalOptions = [0, 7, 30, 90]
    static let defaultIntervalDays = 30
    nonisolated static let defaultSnoozeDays = 7
    static let storageKey = "ledger.backupReminder.record.v1"
    static let snoozeKey = "ledger.backupReminder.snooze.v1"

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date
    private(set) var record: BackupReminderRecord?
    private(set) var snoozedUntil: Date?

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.now = now
        if let data = defaults.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode(BackupReminderRecord.self, from: data) {
            record = decoded
        }
        snoozedUntil = defaults.object(forKey: Self.snoozeKey) as? Date
    }

    var lastIndependentBackupAt: Date? { record?.completedAt }
    var lastBackupKind: IndependentBackupKind? { record?.kind }

    /// Only a confirmed successful write of an independent full backup calls
    /// this. Scope / CSV / in-app safety copies must not call it.
    func recordIndependentBackup(_ kind: IndependentBackupKind, at date: Date? = nil) {
        record = BackupReminderRecord(completedAt: date ?? now(), kind: kind)
        snoozedUntil = nil
        persist()
        defaults.removeObject(forKey: Self.snoozeKey)
    }

    func snooze(days: Int = BackupReminderController.defaultSnoozeDays, at date: Date? = nil) {
        guard days > 0 else { return }
        snoozedUntil = (date ?? now()).addingTimeInterval(Double(days) * 86_400)
        defaults.set(snoozedUntil, forKey: Self.snoozeKey)
    }

    func clearSnooze() {
        guard snoozedUntil != nil else { return }
        snoozedUntil = nil
        defaults.removeObject(forKey: Self.snoozeKey)
    }

    /// The reminder is based on the last confirmed independent full backup.
    /// If there has never been one, the oldest real transaction is the anchor,
    /// so a brand-new ledger does not get a reminder on its first day.
    func isReminderDue(intervalDays: Int,
                       hasTransactions: Bool,
                       earliestTransactionDate: Date?,
                       at date: Date? = nil) -> Bool {
        guard hasTransactions, intervalDays > 0 else { return false }
        let current = date ?? now()
        if let snoozedUntil, snoozedUntil > current { return false }
        guard let anchor = record?.completedAt ?? earliestTransactionDate else { return false }
        return current.timeIntervalSince(anchor) >= Double(intervalDays) * 86_400
    }

    func resetAfterDataRestore() {
        record = nil
        snoozedUntil = nil
        defaults.removeObject(forKey: Self.storageKey)
        defaults.removeObject(forKey: Self.snoozeKey)
    }

    private func persist() {
        guard let record, let data = try? JSONEncoder().encode(record) else {
            defaults.removeObject(forKey: Self.storageKey)
            return
        }
        defaults.set(data, forKey: Self.storageKey)
    }
}
