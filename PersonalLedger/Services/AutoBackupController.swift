import Foundation
import Observation
import BackgroundTasks
import UIKit

enum AutoBackupDestination: String, Codable, CaseIterable, Identifiable {
    case local
    case folder

    var id: String { rawValue }

    var title: String {
        switch self {
        case .local: L10n.localized("本机")
        case .folder: L10n.localized("选择的文件夹")
        }
    }
}

struct AutoBackupPreferences: Codable, Equatable {
    var isEnabled = false
    var destination: AutoBackupDestination = .local
    var retainedCount = 10
    var folderBookmark: Data?
    var folderDisplayName: String?
    var lastSuccessAt: Date?
    var lastAttemptAt: Date?
    var lastErrorMessage: String?
    var lastBackupBytes: Int?
}

enum AutoBackupPreferencesStore {
    static let key = "ledger.autoBackup.preferences"

    static func load(from defaults: UserDefaults = .standard) -> AutoBackupPreferences {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode(AutoBackupPreferences.self, from: data) else {
            return AutoBackupPreferences()
        }
        return decoded
    }

    static func save(_ preferences: AutoBackupPreferences, to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(preferences) {
            defaults.set(data, forKey: key)
        }
    }

    static func reset(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
    }
}

enum AutoBackupError: LocalizedError {
    case folderNotSelected
    case destinationNotFolder
    case bookmarkUnavailable
    case localDirectoryUnavailable

    var errorDescription: String? {
        switch self {
        case .folderNotSelected: "请先选择自动备份文件夹。"
        case .destinationNotFolder: "所选位置不是文件夹。"
        case .bookmarkUnavailable: "无法访问之前选择的备份文件夹，请重新选择。"
        case .localDirectoryUnavailable: "无法访问本机备份目录。"
        }
    }
}

enum AutoBackupReason {
    case enabled, dataChanged, foreground, background, backgroundRefresh, destinationChanged, manual
}

enum AutoBackupFileStore {
    static func filename(prefix: String, extension ext: String, now: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd-HHmmss-SSS"
        let suffix = String(UUID().uuidString.prefix(6))
        return "\(prefix)\(formatter.string(from: now))-\(suffix).\(ext)"
    }

    static func write(_ data: Data, to directory: URL, prefix: String, extension ext: String,
                      now: Date = Date(), fileManager: FileManager = .default) throws -> URL {
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(filename(prefix: prefix, extension: ext, now: now))
        var coordinatorError: NSError?
        var writeError: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(
            writingItemAt: url, options: .forReplacing, error: &coordinatorError
        ) { coordinatedURL in
            do {
                try data.write(to: coordinatedURL, options: .atomic)
            } catch {
                writeError = error
            }
        }
        if let coordinatorError { throw coordinatorError }
        if let writeError { throw writeError }
        return url
    }

    /// Removes only files created by this app's automatic backup prefix.
    @discardableResult
    static func prune(in directory: URL, keeping count: Int, prefix: String,
                      fileManager: FileManager = .default) -> Int {
        let keep = max(1, count)
        guard let urls = try? fileManager.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        ) else { return 0 }
        let matching = urls
            .filter { $0.lastPathComponent.hasPrefix(prefix) }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        var removed = 0
        for url in matching.dropFirst(keep) {
            if (try? fileManager.removeItem(at: url)) != nil { removed += 1 }
        }
        return removed
    }
}

/// Owns automatic backup scheduling and destination-specific file access.
/// Settings, bookmarks and status live in UserDefaults on this device only;
/// they are intentionally not part of `LedgerBackup`.
@MainActor
@Observable
final class AutoBackupController {
    static let backgroundTaskIdentifier = "com.personalledger.ios.autobackup.refresh"
    static let filePrefix = "PersonalLedger-Auto-"
    static let fileExtension = BackupFileCodec.compressedExtension
    static let retentionOptions = [5, 10, 20]

    @ObservationIgnored private let manager: DatabaseManager
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let fileManager: FileManager
    @ObservationIgnored private let localDirectoryURL: URL?
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let debounceNanoseconds: UInt64
    @ObservationIgnored private let isFeatureAllowed: () -> Bool
    @ObservationIgnored private let onExternalBackupSucceeded: (() -> Void)?
    @ObservationIgnored private var pendingBackupTask: Task<Void, Never>?
    @ObservationIgnored private var didRegisterBackgroundTask = false

    private(set) var preferences: AutoBackupPreferences
    private(set) var isBackingUp = false

    init(manager: DatabaseManager, defaults: UserDefaults = .standard,
         fileManager: FileManager = .default, localDirectory: URL? = nil,
         debounceSeconds: TimeInterval = 30, now: @escaping () -> Date = Date.init,
         isFeatureAllowed: @escaping () -> Bool = { true },
         onExternalBackupSucceeded: (() -> Void)? = nil) {
        self.manager = manager
        self.defaults = defaults
        self.fileManager = fileManager
        self.localDirectoryURL = localDirectory
        self.now = now
        self.debounceNanoseconds = UInt64(max(0, debounceSeconds) * 1_000_000_000)
        self.isFeatureAllowed = isFeatureAllowed
        self.onExternalBackupSucceeded = onExternalBackupSucceeded
        self.preferences = AutoBackupPreferencesStore.load(from: defaults)
        if !Self.retentionOptions.contains(self.preferences.retainedCount) {
            self.preferences.retainedCount = 10
        }
    }

    var isEnabled: Bool { preferences.isEnabled }
    var destination: AutoBackupDestination { preferences.destination }
    var retainedCount: Int { preferences.retainedCount }
    var folderDisplayName: String? { preferences.folderDisplayName }
    var hasFolderSelection: Bool { preferences.folderBookmark != nil }
    var lastSuccessAt: Date? { preferences.lastSuccessAt }
    var lastAttemptAt: Date? { preferences.lastAttemptAt }
    var lastErrorMessage: String? { preferences.lastErrorMessage }
    var lastBackupBytes: Int? { preferences.lastBackupBytes }

    private func persist() {
        AutoBackupPreferencesStore.save(preferences, to: defaults)
    }

    private func cancelPending() {
        pendingBackupTask?.cancel()
        pendingBackupTask = nil
    }

    var localDirectory: URL {
        if let localDirectoryURL { return localDirectoryURL }
        let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return documents.appendingPathComponent("AutoBackups", isDirectory: true)
    }

    // MARK: - Settings

    func setEnabled(_ enabled: Bool) async {
        if enabled, !isFeatureAllowed() { return }
        if enabled, preferences.destination == .folder, !hasFolderSelection {
            preferences.lastErrorMessage = L10n.localized("请先选择自动备份文件夹。")
            persist()
            return
        }
        guard preferences.isEnabled != enabled else { return }
        preferences.isEnabled = enabled
        if !enabled {
            preferences.lastErrorMessage = nil
            cancelPending()
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.backgroundTaskIdentifier)
        } else {
            preferences.lastErrorMessage = nil
        }
        persist()
        if enabled {
            _ = await backupNow(reason: .enabled)
        }
    }

    func setDestinationToLocal() async {
        guard isFeatureAllowed() else { return }
        guard preferences.destination != .local else { return }
        preferences.destination = .local
        preferences.lastErrorMessage = nil
        persist()
        if preferences.isEnabled { _ = await backupNow(reason: .destinationChanged) }
    }

    /// Called after a document-picker selection. The bookmark is device-local
    /// state and must never be included in the exported ledger backup.
    func setFolder(_ url: URL) throws {
        guard isFeatureAllowed() else { return }
        let started = url.startAccessingSecurityScopedResource()
        defer { if started { url.stopAccessingSecurityScopedResource() } }
        let values = try url.resourceValues(forKeys: [.isDirectoryKey])
        guard values.isDirectory == true else { throw AutoBackupError.destinationNotFolder }
        let bookmark = try url.bookmarkData(options: [.minimalBookmark],
                                             includingResourceValuesForKeys: nil, relativeTo: nil)
        let name = url.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        preferences.folderBookmark = bookmark
        preferences.folderDisplayName = name.isEmpty ? url.path : name
        preferences.destination = .folder
        preferences.lastErrorMessage = nil
        persist()
        if preferences.isEnabled {
            Task { [weak self] in _ = await self?.backupNow(reason: .destinationChanged) }
        }
    }

    func setRetainedCount(_ count: Int) {
        guard isFeatureAllowed() else { return }
        guard Self.retentionOptions.contains(count), preferences.retainedCount != count else { return }
        preferences.retainedCount = count
        persist()
    }

    // MARK: - Triggers

    /// Coalesce bursts of saves into one snapshot after a short idle period.
    func noteDataChanged() {
        guard isFeatureAllowed() else { return }
        guard preferences.isEnabled else { return }
        cancelPending()
        pendingBackupTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: self.debounceNanoseconds)
            guard !Task.isCancelled else { return }
            _ = await self.backupNow(reason: .dataChanged)
        }
    }

    func appDidBecomeActive() {
        guard isFeatureAllowed() else { return }
        guard preferences.isEnabled, !isBackingUp else { return }
        let isDue: Bool
        if let last = preferences.lastSuccessAt {
            isDue = preferences.lastErrorMessage != nil || now().timeIntervalSince(last) >= 24 * 3600
        } else {
            isDue = true
        }
        guard isDue else { return }
        pendingBackupTask?.cancel()
        pendingBackupTask = Task { [weak self] in
            guard !Task.isCancelled else { return }
            _ = await self?.backupNow(reason: .foreground)
        }
    }

    func appDidEnterBackground() {
        guard isFeatureAllowed() else { return }
        guard preferences.isEnabled else { return }
        scheduleBackgroundRefreshIfNeeded()
        if pendingBackupTask != nil, !isBackingUp {
            cancelPending()
            Task { [weak self] in _ = await self?.backupNow(reason: .background) }
        }
    }

    // MARK: - BGAppRefreshTask

    /// Register once, from the App initializer before launch finishes.
    func registerBackgroundTask() {
        guard !didRegisterBackgroundTask else { return }
        didRegisterBackgroundTask = true
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.backgroundTaskIdentifier,
                                        using: nil) { [weak self] task in
            guard let refresh = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            Task { @MainActor [weak self] in
                guard let self else {
                    refresh.setTaskCompleted(success: false)
                    return
                }
                self.scheduleBackgroundRefreshIfNeeded()
                let ok = await self.backupNow(reason: .backgroundRefresh)
                refresh.setTaskCompleted(success: ok)
            }
        }
    }

    private func scheduleBackgroundRefreshIfNeeded() {
        guard isFeatureAllowed() else { return }
        guard preferences.isEnabled else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.backgroundTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 12 * 3600)
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.backgroundTaskIdentifier)
        try? BGTaskScheduler.shared.submit(request)
    }

    // MARK: - Backup

    private struct ResolvedTarget {
        let directory: URL
        let scopedRoot: URL?
        let startedScope: Bool

        func stop() {
            if startedScope { scopedRoot?.stopAccessingSecurityScopedResource() }
        }
    }

    private func resolveTarget() throws -> ResolvedTarget {
        switch preferences.destination {
        case .local:
            return ResolvedTarget(directory: localDirectory, scopedRoot: nil, startedScope: false)
        case .folder:
            guard let bookmark = preferences.folderBookmark else { throw AutoBackupError.folderNotSelected }
            var stale = false
            let root: URL
            do {
                root = try URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil,
                               bookmarkDataIsStale: &stale)
            } catch {
                throw AutoBackupError.bookmarkUnavailable
            }
            let started = root.startAccessingSecurityScopedResource()
            if stale {
                if let refreshed = try? root.bookmarkData(options: [.minimalBookmark],
                                                           includingResourceValuesForKeys: nil,
                                                           relativeTo: nil) {
                    preferences.folderBookmark = refreshed
                    persist()
                }
            }
            let directory = root.appendingPathComponent("PersonalLedger Backups", isDirectory: true)
            do {
                try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            } catch {
                if started { root.stopAccessingSecurityScopedResource() }
                throw error
            }
            return ResolvedTarget(directory: directory, scopedRoot: root, startedScope: started)
        }
    }

    /// Runs the backup off the main thread and updates observable state on the
    /// main actor. Returns true only after a validated snapshot was written.
    @discardableResult
    func backupNow(reason: AutoBackupReason = .manual) async -> Bool {
        guard isFeatureAllowed() else { return false }
        guard !isBackingUp else { return false }
        guard preferences.isEnabled else { return false }
        cancelPending()
        isBackingUp = true
        let startedAt = now()
        let destination = preferences.destination
        let retention = preferences.retainedCount
        defer { isBackingUp = false }

        let target: ResolvedTarget
        do {
            target = try resolveTarget()
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            preferences.lastAttemptAt = startedAt
            preferences.lastErrorMessage = message
            persist()
            return false
        }
        defer { target.stop() }

        let manager = self.manager
        let localFileManager = self.fileManager
        let prefix = Self.filePrefix
        let ext = Self.fileExtension
        do {
            let written = try await Task.detached(priority: .utility) { () -> (URL, Int) in
                let backup = try BackupService.makeBackup(manager: manager)
                let data = try BackupFileCodec.encodeCompressed(backup)
                let url = try AutoBackupFileStore.write(data, to: target.directory,
                                                         prefix: prefix, extension: ext,
                                                         now: startedAt, fileManager: localFileManager)
                _ = AutoBackupFileStore.prune(in: target.directory, keeping: retention,
                                              prefix: prefix, fileManager: localFileManager)
                return (url, data.count)
            }.value
            preferences.lastAttemptAt = startedAt
            preferences.lastSuccessAt = now()
            preferences.lastErrorMessage = nil
            preferences.lastBackupBytes = written.1
            preferences.destination = destination
            persist()
            if destination == .folder {
                // A file written in the user-selected folder is an independent
                // full backup. "Folder chosen" may be iCloud Drive / another
                // provider; this does not claim that the provider finished
                // syncing the file.
                onExternalBackupSucceeded?()
            }
            return true
        } catch {
            preferences.lastAttemptAt = startedAt
            preferences.lastErrorMessage = error.localizedDescription
            persist()
            return false
        }
    }
}
