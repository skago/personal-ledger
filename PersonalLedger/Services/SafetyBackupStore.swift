import Foundation

struct SafetyBackupSummary: Equatable, Sendable {
    let transactionCount: Int
    let categoryCount: Int
    let tagCount: Int
    let firstTransactionDate: String?
    let lastTransactionDate: String?
    let schemaVersion: Int
    let appVersion: String
    let baseCurrency: String
    let backupCreatedAt: String
}

enum SafetyBackupState: Equatable, Sendable {
    case readable(SafetyBackupSummary)
    case unreadable(String)
}

struct SafetyBackupItem: Identifiable, Equatable, Sendable {
    var id: String { fileName }
    let fileName: String
    let fileURL: URL
    let fileSize: Int64
    let createdAt: Date?
    let state: SafetyBackupState
}

/// Read-only catalogue plus explicit deletion for the pre-restore safety copies
/// written by `BackupService.writeSafetyBackup`. This store never removes old
/// copies automatically and never touches files outside its own prefixed set.
enum SafetyBackupStore {
    static let filePrefix = "PersonalLedger_PreRestore_"
    static let fileSuffix = ".json"

    static func directoryURL(for manager: DatabaseManager) -> URL? {
        manager.url?.deletingLastPathComponent()
            .appendingPathComponent("SafetyBackups", isDirectory: true)
    }

    /// Each file is decoded independently. One damaged or incompatible file is
    /// returned as `.unreadable` and cannot hide the other entries.
    static func list(manager: DatabaseManager) throws -> [SafetyBackupItem] {
        guard let directory = directoryURL(for: manager) else {
            throw LedgerError.file("当前账本没有文件数据库，无法访问安全副本。")
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory) else {
            return []
        }
        guard isDirectory.boolValue else {
            throw LedgerError.file("安全副本目录不可用。")
        }
        let urls = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.fileSizeKey, .creationDateKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )
        var items: [SafetyBackupItem] = []
        for url in urls {
            let name = url.lastPathComponent
            guard name.hasPrefix(filePrefix), name.hasSuffix(fileSuffix) else { continue }
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .creationDateKey, .contentModificationDateKey])
            let fallbackDate = values?.creationDate ?? values?.contentModificationDate
            do {
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                let backup = try BackupService.validate(data: data)
                let dates = backup.transactions.map(\.transactionDate).sorted()
                let summary = SafetyBackupSummary(
                    transactionCount: backup.counts.transactions,
                    categoryCount: backup.counts.categories,
                    tagCount: backup.counts.tags,
                    firstTransactionDate: dates.first,
                    lastTransactionDate: dates.last,
                    schemaVersion: backup.schemaVersion,
                    appVersion: backup.appVersion,
                    baseCurrency: backup.currency,
                    backupCreatedAt: backup.backupCreatedAt
                )
                items.append(SafetyBackupItem(
                    fileName: name, fileURL: url,
                    fileSize: Int64(values?.fileSize ?? data.count),
                    createdAt: parseBackupDate(backup.backupCreatedAt) ?? fallbackDate,
                    state: .readable(summary)
                ))
            } catch {
                items.append(SafetyBackupItem(
                    fileName: name, fileURL: url,
                    fileSize: Int64(values?.fileSize ?? 0),
                    createdAt: fallbackDate,
                    state: .unreadable(error.localizedDescription)
                ))
            }
        }
        return items.sorted {
            let left = $0.createdAt ?? .distantPast
            let right = $1.createdAt ?? .distantPast
            if left != right { return left > right }
            return $0.fileName > $1.fileName
        }
    }

    static func readData(for item: SafetyBackupItem) throws -> Data {
        try Data(contentsOf: item.fileURL)
    }

    /// Only files enumerated by `list` should be passed here. This check keeps
    /// arbitrary files outside the safety-backup set out of reach of deletion.
    static func delete(_ item: SafetyBackupItem, manager: DatabaseManager) throws {
        guard let directory = directoryURL(for: manager)?.standardizedFileURL,
              item.fileURL.deletingLastPathComponent().standardizedFileURL == directory,
              item.fileName.hasPrefix(filePrefix), item.fileName.hasSuffix(fileSuffix) else {
            throw LedgerError.blocked("只能删除本 App 的安全副本。")
        }
        try FileManager.default.removeItem(at: item.fileURL)
    }

    private static func parseBackupDate(_ raw: String) -> Date? {
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = parser.date(from: raw) { return date }
        parser.formatOptions = [.withInternetDateTime]
        return parser.date(from: raw)
    }
}
