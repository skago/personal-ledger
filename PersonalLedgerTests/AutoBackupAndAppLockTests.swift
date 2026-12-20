import XCTest
@testable import PersonalLedger

final class AutoBackupV14Tests: XCTestCase {
    private var manager: DatabaseManager!
    private var directory: URL!
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        directory = try TestSupport.makeTemporaryDirectory(prefix: "PLAutoBackupV14")
        manager = try DatabaseManager(url: directory.appendingPathComponent("ledger.sqlite"))
        suiteName = "AutoBackupV14Tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        try TestSupport.addTransaction(manager: manager, amount: 4200,
                                       date: "2026-12-17", note: "自动备份测试")
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suiteName)
        manager = nil
        defaults = nil
        if let directory { try? FileManager.default.removeItem(at: directory) }
    }

    func testCompressedBackupRoundTripsAndLegacyJSONStillWorks() throws {
        let backup = try BackupService.makeBackup(manager: manager)
        XCTAssertEqual(backup.counts.transactions, 1)

        let compressed = try BackupFileCodec.encodeCompressed(backup)
        XCTAssertTrue(BackupFileCodec.isCompressed(compressed))
        XCTAssertNotEqual(compressed, try BackupService.encode(backup))
        let decoded = try BackupFileCodec.decode(compressed)
        XCTAssertEqual(decoded.backup.counts, backup.counts)
        XCTAssertEqual(decoded.backup.transactions.map(\.id), backup.transactions.map(\.id))
        XCTAssertEqual(decoded.backup.currency, backup.currency)

        let legacy = try BackupService.encode(backup)
        XCTAssertFalse(BackupFileCodec.isCompressed(legacy))
        let decodedLegacy = try BackupFileCodec.decode(legacy)
        XCTAssertEqual(decodedLegacy.backup.counts, backup.counts)
        XCTAssertEqual(decodedLegacy.raw, legacy)
    }

    @MainActor
    func testLocalBackupWritesCompressedFileAndPersists() async throws {
        let local = directory.appendingPathComponent("local-auto", isDirectory: true)
        let controller = AutoBackupController(manager: manager, defaults: defaults,
                                               localDirectory: local)
        await controller.setEnabled(true)

        XCTAssertTrue(controller.isEnabled)
        XCTAssertNil(controller.lastErrorMessage)
        XCTAssertNotNil(controller.lastSuccessAt)
        let files = try FileManager.default.contentsOfDirectory(at: local,
                                                                 includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix(AutoBackupController.filePrefix) }
        XCTAssertEqual(files.count, 1)
        let data = try Data(contentsOf: files[0])
        XCTAssertTrue(BackupFileCodec.isCompressed(data))
        XCTAssertEqual(try BackupFileCodec.decode(data).backup.counts.transactions, 1)

        let reloaded = AutoBackupController(manager: manager, defaults: defaults,
                                             localDirectory: local)
        XCTAssertTrue(reloaded.isEnabled)
        XCTAssertNotNil(reloaded.lastSuccessAt)
    }

    @MainActor
    func testFolderBookmarkBacksUpIntoSelectedFolder() async throws {
        let root = directory.appendingPathComponent("cloud-root", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let controller = AutoBackupController(manager: manager, defaults: defaults)
        try controller.setFolder(root)
        XCTAssertEqual(controller.destination, .folder)
        XCTAssertEqual(controller.folderDisplayName, root.lastPathComponent)
        XCTAssertTrue(controller.hasFolderSelection)

        await controller.setEnabled(true)
        XCTAssertTrue(controller.isEnabled)
        XCTAssertNil(controller.lastErrorMessage)
        let folder = root.appendingPathComponent("PersonalLedger Backups", isDirectory: true)
        let files = try FileManager.default.contentsOfDirectory(at: folder,
                                                                 includingPropertiesForKeys: nil)
        XCTAssertEqual(files.count, 1)
        XCTAssertEqual(try BackupFileCodec.decode(try Data(contentsOf: files[0]))
                        .backup.counts.transactions, 1)
    }

    @MainActor
    func testBurstOfChangesIsCoalescedIntoOneSnapshot() async throws {
        let local = directory.appendingPathComponent("debounce", isDirectory: true)
        let controller = AutoBackupController(manager: manager, defaults: defaults,
                                               localDirectory: local, debounceSeconds: 0.05)
        await controller.setEnabled(true)
        let initial = try FileManager.default.contentsOfDirectory(at: local, includingPropertiesForKeys: nil)
        XCTAssertEqual(initial.count, 1)
        controller.noteDataChanged()
        controller.noteDataChanged()
        // Backup encoding can be much slower on a loaded CI runner. Poll for
        // completion rather than assuming a fixed 0.35 s is enough; once the
        // second snapshot lands, a short settle period catches a bad retry.
        let deadline = Date().addingTimeInterval(30)
        var after = try FileManager.default.contentsOfDirectory(at: local, includingPropertiesForKeys: nil)
        while after.count < 2 && Date() < deadline {
            try await Task.sleep(nanoseconds: 100_000_000)
            after = try FileManager.default.contentsOfDirectory(at: local, includingPropertiesForKeys: nil)
        }
        XCTAssertEqual(after.count, 2, "the burst should add one snapshot after the initial backup")
        try await Task.sleep(nanoseconds: 200_000_000)
        let settled = try FileManager.default.contentsOfDirectory(at: local, includingPropertiesForKeys: nil)
        XCTAssertEqual(settled.count, 2, "a burst must coalesce into exactly one extra snapshot")
    }

    @MainActor
    func testAutomaticBackupIsAvailableWithoutProEntitlement() async throws {
        let local = directory.appendingPathComponent("pro-free-auto", isDirectory: true)
        // P1: automatic backup is configured for everyone. Its access must not
        // depend on the StoreKit entitlement state.
        let controller = AutoBackupController(
            manager: manager, defaults: defaults, localDirectory: local,
            isFeatureAllowed: {
                FeatureAccessPolicy.current.allows(.automaticBackup, isPro: false)
            }
        )
        await controller.setEnabled(true)
        XCTAssertTrue(controller.isEnabled)
        XCTAssertTrue(FileManager.default.fileExists(atPath: local.path))
        let ran = await controller.backupNow(reason: .manual)
        XCTAssertTrue(ran)
        let files = try FileManager.default.contentsOfDirectory(
            at: local, includingPropertiesForKeys: nil
        ).filter { $0.lastPathComponent.hasPrefix(AutoBackupController.filePrefix) }
        XCTAssertEqual(files.count, 2)
    }

    @MainActor
    func testExternalFolderSuccessCallbackOnlyForFolderSnapshots() async throws {
        var callbackCount = 0
        let local = directory.appendingPathComponent("callback-local", isDirectory: true)
        let localController = AutoBackupController(
            manager: manager, defaults: defaults, localDirectory: local,
            onExternalBackupSucceeded: { callbackCount += 1 }
        )
        await localController.setEnabled(true)
        XCTAssertEqual(callbackCount, 0, "a sandbox-local automatic snapshot is not an independent backup")

        let secondSuite = "AutoBackupCallback-\(UUID().uuidString)"
        let secondDefaults = UserDefaults(suiteName: secondSuite)!
        defer { secondDefaults.removePersistentDomain(forName: secondSuite) }
        let root = directory.appendingPathComponent("callback-cloud", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let folderController = AutoBackupController(
            manager: manager, defaults: secondDefaults,
            onExternalBackupSucceeded: { callbackCount += 1 }
        )
        try folderController.setFolder(root)
        await folderController.setEnabled(true)
        XCTAssertEqual(callbackCount, 1)
    }

    @MainActor
    func testExternalFolderAccessFailureDoesNotRecordAnIndependentBackup() async throws {
        let suite = "AutoBackupFolderFailure-\(UUID().uuidString)"
        let failureDefaults = UserDefaults(suiteName: suite)!
        defer { failureDefaults.removePersistentDomain(forName: suite) }
        let root = directory.appendingPathComponent("broken-folder", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let selector = AutoBackupController(manager: manager, defaults: failureDefaults)
        try selector.setFolder(root)

        var preferences = AutoBackupPreferencesStore.load(from: failureDefaults)
        preferences.folderBookmark = Data([0x00, 0x01, 0x02])
        preferences.isEnabled = true
        AutoBackupPreferencesStore.save(preferences, to: failureDefaults)

        var callbackCount = 0
        let controller = AutoBackupController(
            manager: manager, defaults: failureDefaults,
            onExternalBackupSucceeded: { callbackCount += 1 }
        )
        let didWrite = await controller.backupNow()
        XCTAssertFalse(didWrite)
        XCTAssertNotNil(controller.lastErrorMessage)
        XCTAssertEqual(callbackCount, 0, "a failed folder write must never count as a backup")
    }

    func testRetentionRemovesOnlyOlderAppBackups() throws {
        let local = directory.appendingPathComponent("retention", isDirectory: true)
        try FileManager.default.createDirectory(at: local, withIntermediateDirectories: true)
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        for i in 0..<3 {
            _ = try AutoBackupFileStore.write(Data("backup-\(i)".utf8), to: local,
                                              prefix: AutoBackupController.filePrefix,
                                              extension: BackupFileCodec.compressedExtension,
                                              now: base.addingTimeInterval(Double(i)))
        }
        let unrelated = local.appendingPathComponent("notes.txt")
        try Data("keep me".utf8).write(to: unrelated)
        let removed = AutoBackupFileStore.prune(in: local, keeping: 2,
                                                prefix: AutoBackupController.filePrefix)
        XCTAssertEqual(removed, 1)
        let remaining = try FileManager.default.contentsOfDirectory(at: local, includingPropertiesForKeys: nil)
        XCTAssertEqual(remaining.filter { $0.lastPathComponent.hasPrefix(AutoBackupController.filePrefix) }.count, 2)
        XCTAssertTrue(FileManager.default.fileExists(atPath: unrelated.path))
    }
}

private final class FakeDeviceAuthenticator: DeviceAuthenticating {
    var canAuthenticateResult = true
    var results: [Bool] = []
    var errorToThrow: Error?
    private(set) var reasons: [String] = []

    func canAuthenticate() -> Bool { canAuthenticateResult }

    func authenticate(reason: String) async throws -> Bool {
        reasons.append(reason)
        if let errorToThrow { throw errorToThrow }
        return results.isEmpty ? true : results.removeFirst()
    }
}

@MainActor
final class AppLockV14Tests: XCTestCase {
    private func makeDefaults() -> (UserDefaults, String) {
        let suite = "AppLockV14Tests-\(UUID().uuidString)"
        return (UserDefaults(suiteName: suite)!, suite)
    }

    func testEnableThenBackgroundLocksAndSuccessfulUnlock() async {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let fake = FakeDeviceAuthenticator()
        let controller = AppLockController(defaults: defaults, authenticator: fake)
        XCTAssertFalse(controller.isEnabled)
        XCTAssertFalse(controller.isLocked)

        let enabled = await controller.enable()
        XCTAssertTrue(enabled)
        XCTAssertTrue(controller.isEnabled)
        XCTAssertFalse(controller.isLocked)
        XCTAssertFalse(fake.reasons.isEmpty)

        controller.appDidEnterBackground()
        XCTAssertTrue(controller.isLocked)
        fake.results = [false]
        let failedUnlock = await controller.authenticateForUnlock()
        XCTAssertFalse(failedUnlock)
        XCTAssertTrue(controller.isLocked)
        fake.results = [true]
        let unlocked = await controller.authenticateForUnlock()
        XCTAssertTrue(unlocked)
        XCTAssertFalse(controller.isLocked)

        fake.results = [true]
        let disabled = await controller.disable()
        XCTAssertTrue(disabled)
        XCTAssertFalse(controller.isEnabled)
        XCTAssertFalse(controller.isLocked)
    }

    func testCancelledEnableDoesNotEnableOrPersist() async {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let fake = FakeDeviceAuthenticator()
        fake.results = [false]
        let controller = AppLockController(defaults: defaults, authenticator: fake)
        let enabled = await controller.enable()
        XCTAssertFalse(enabled)
        XCTAssertFalse(controller.isEnabled)
        XCTAssertFalse(AppLockPreferencesStore.loadEnabled(from: defaults))
        XCTAssertFalse(AppLockController(defaults: defaults, authenticator: fake).isEnabled)
    }

    func testGracePeriodUsesElapsedBackgroundTime() async {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let fake = FakeDeviceAuthenticator()
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let controller = AppLockController(defaults: defaults, authenticator: fake,
                                           now: { now })
        let enabled = await controller.enable()
        XCTAssertTrue(enabled)
        controller.setGraceSeconds(60)
        controller.appDidEnterBackground()
        now.addTimeInterval(30)
        controller.appDidBecomeActive()
        XCTAssertFalse(controller.isLocked)
        now.addTimeInterval(61)
        controller.appDidEnterBackground()
        now.addTimeInterval(61)
        controller.appDidBecomeActive()
        XCTAssertTrue(controller.isLocked)
    }

    func testEnabledStateLocksOnReload() async {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let fake = FakeDeviceAuthenticator()
        let controller = AppLockController(defaults: defaults, authenticator: fake)
        controller.setGraceSeconds(300)
        let enabled = await controller.enable()
        XCTAssertTrue(enabled)

        let reloaded = AppLockController(defaults: defaults, authenticator: fake)
        XCTAssertTrue(reloaded.isEnabled)
        XCTAssertTrue(reloaded.isLocked)
        XCTAssertEqual(reloaded.graceSeconds, 300)
    }

    func testUnavailableDeviceAuthenticationCannotEnable() async {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let fake = FakeDeviceAuthenticator()
        fake.canAuthenticateResult = false
        let controller = AppLockController(defaults: defaults, authenticator: fake)
        let enabled = await controller.enable()
        XCTAssertFalse(enabled)
        XCTAssertFalse(controller.isEnabled)
        XCTAssertNotNil(controller.lastErrorMessage)
    }
}
