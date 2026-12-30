import XCTest
@testable import PersonalLedger

@MainActor
final class BackupReminderTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        suiteName = "BackupReminderTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
    }

    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    func testFirstReminderUsesOldestTransactionAndRespectsAllIntervals() {
        let controller = BackupReminderController(defaults: defaults, now: { self.base })
        let old = base.addingTimeInterval(-100 * 86_400)
        XCTAssertFalse(controller.isReminderDue(intervalDays: 30, hasTransactions: false,
                                                earliestTransactionDate: old))
        XCTAssertFalse(controller.isReminderDue(intervalDays: 30, hasTransactions: true,
                                                earliestTransactionDate: base.addingTimeInterval(-29 * 86_400)))
        XCTAssertTrue(controller.isReminderDue(intervalDays: 30, hasTransactions: true,
                                               earliestTransactionDate: base.addingTimeInterval(-30 * 86_400)))
        XCTAssertFalse(controller.isReminderDue(intervalDays: 0, hasTransactions: true,
                                                earliestTransactionDate: old))
        XCTAssertTrue(controller.isReminderDue(intervalDays: 7, hasTransactions: true,
                                               earliestTransactionDate: base.addingTimeInterval(-7 * 86_400)))
        XCTAssertFalse(controller.isReminderDue(intervalDays: 90, hasTransactions: true,
                                                earliestTransactionDate: base.addingTimeInterval(-89 * 86_400)))
        XCTAssertTrue(controller.isReminderDue(intervalDays: 90, hasTransactions: true,
                                               earliestTransactionDate: base.addingTimeInterval(-90 * 86_400)))
        XCTAssertNil(controller.lastIndependentBackupAt)
    }

    func testSnoozeTemporarilySuppressesWithoutInventingAnIndependentBackup() {
        let controller = BackupReminderController(defaults: defaults, now: { self.base })
        let old = base.addingTimeInterval(-100 * 86_400)
        XCTAssertTrue(controller.isReminderDue(intervalDays: 30, hasTransactions: true,
                                               earliestTransactionDate: old))
        controller.snooze(days: 7, at: base)
        XCTAssertFalse(controller.isReminderDue(intervalDays: 30, hasTransactions: true,
                                                earliestTransactionDate: old, at: base))
        XCTAssertFalse(controller.isReminderDue(intervalDays: 30, hasTransactions: true,
                                                earliestTransactionDate: old,
                                                at: base.addingTimeInterval(6 * 86_400)))
        XCTAssertNil(controller.lastIndependentBackupAt,
                     "snoozing must never be shown as an independent full backup")
        XCTAssertTrue(controller.isReminderDue(intervalDays: 30, hasTransactions: true,
                                               earliestTransactionDate: old,
                                               at: base.addingTimeInterval(8 * 86_400)))

        let reloaded = BackupReminderController(defaults: defaults, now: { self.base })
        XCTAssertNotNil(reloaded.snoozedUntil)
    }

    func testOnlyRecordedIndependentBackupMovesTheReminderAnchor() {
        let controller = BackupReminderController(defaults: defaults, now: { self.base })
        let old = base.addingTimeInterval(-100 * 86_400)
        controller.recordIndependentBackup(.externalFolderSnapshot, at: base)
        XCTAssertEqual(controller.lastIndependentBackupAt, base)
        XCTAssertEqual(controller.lastBackupKind, .externalFolderSnapshot)
        XCTAssertFalse(controller.isReminderDue(intervalDays: 30, hasTransactions: true,
                                                earliestTransactionDate: old,
                                                at: base.addingTimeInterval(29 * 86_400)))
        XCTAssertTrue(controller.isReminderDue(intervalDays: 30, hasTransactions: true,
                                               earliestTransactionDate: old,
                                               at: base.addingTimeInterval(30 * 86_400)))

        controller.snooze(days: 7, at: base)
        controller.recordIndependentBackup(.manualFullJSONExport, at: base.addingTimeInterval(86_400))
        XCTAssertEqual(controller.lastBackupKind, .manualFullJSONExport)
        XCTAssertNil(controller.snoozedUntil, "a real completed backup clears the old snooze")
        XCTAssertFalse(controller.isReminderDue(intervalDays: 7, hasTransactions: true,
                                                earliestTransactionDate: old,
                                                at: base.addingTimeInterval(4 * 86_400)))
    }

    func testRecordPersistsAndResetAfterRestoreClearsIt() {
        var controller = BackupReminderController(defaults: defaults, now: { self.base })
        controller.recordIndependentBackup(.manualFullJSONExport, at: base)
        controller = BackupReminderController(defaults: defaults, now: { self.base })
        XCTAssertEqual(controller.lastIndependentBackupAt, base)
        XCTAssertEqual(controller.lastBackupKind, .manualFullJSONExport)

        controller.resetAfterDataRestore()
        XCTAssertNil(controller.lastIndependentBackupAt)
        XCTAssertNil(controller.lastBackupKind)
        XCTAssertNil(controller.snoozedUntil)
        XCTAssertTrue(controller.isReminderDue(intervalDays: 30, hasTransactions: true,
                                               earliestTransactionDate: base.addingTimeInterval(-100 * 86_400)))
    }

    func testFourIntervalOptionsArePresentAndDefaultIsThirty() {
        XCTAssertEqual(BackupReminderController.intervalOptions, [0, 7, 30, 90])
        XCTAssertEqual(BackupReminderController.defaultIntervalDays, 30)
    }
}
