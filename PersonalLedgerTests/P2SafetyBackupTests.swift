import XCTest
@testable import PersonalLedger

final class P2SafetyBackupTests: XCTestCase {
    private var directory: URL!
    private var manager: DatabaseManager!

    override func setUpWithError() throws {
        directory = try TestSupport.makeTemporaryDirectory(prefix: "PLSafetBackups")
        manager = try DatabaseManager(url: directory.appendingPathComponent("ledger.sqlite"))
    }

    override func tearDownWithError() throws {
        manager = nil
        if let directory { try? FileManager.default.removeItem(at: directory) }
    }

    private var safetyDirectory: URL {
        get throws {
            try XCTUnwrap(SafetyBackupStore.directoryURL(for: manager))
        }
    }

    private func count() throws -> Int {
        try TransactionRepository(manager: manager).totalCount()
    }

    func testListSummarizesReadableCopiesAndIsolatesCorruptFiles() throws {
        _ = try TestSupport.addTransaction(manager: manager, amount: 1000, date: "2026-03-01")
        _ = try TestSupport.addTransaction(manager: manager, amount: 2000, date: "2026-03-03")
        let validURL = try BackupService.writeSafetyBackup(manager: manager)
        let dir = try safetyDirectory
        try Data("not a json backup".utf8).write(
            to: dir.appendingPathComponent("PersonalLedger_PreRestore_20200101-000000_ABCDEF12.json")
        )
        try Data("not a safety file".utf8).write(
            to: dir.appendingPathComponent("Unrelated.json")
        )

        let items = try SafetyBackupStore.list(manager: manager)
        XCTAssertEqual(items.count, 2)
        let valid = try XCTUnwrap(items.first(where: { $0.fileName == validURL.lastPathComponent }))
        guard case .readable(let summary) = valid.state else {
            return XCTFail("valid safety copy should be readable")
        }
        XCTAssertEqual(summary.transactionCount, 2)
        XCTAssertEqual(summary.firstTransactionDate, "2026-03-01")
        XCTAssertEqual(summary.lastTransactionDate, "2026-03-03")
        XCTAssertEqual(summary.baseCurrency, "CNY")
        XCTAssertGreaterThan(valid.fileSize, 0)
        XCTAssertNotNil(valid.createdAt)

        let corrupt = try XCTUnwrap(items.first(where: { $0.fileName.contains("ABCDEF12") }))
        guard case .unreadable(let message) = corrupt.state else {
            return XCTFail("corrupt safety copy should be isolated as unreadable")
        }
        XCTAssertFalse(message.isEmpty)
        XCTAssertFalse(items.contains(where: { $0.fileName == "Unrelated.json" }))
    }

    func testDeleteOnlyRemovesTheChosenSafetyCopy() throws {
        let first = try BackupService.writeSafetyBackup(manager: manager)
        let second = try BackupService.writeSafetyBackup(manager: manager)
        XCTAssertNotEqual(first, second)
        let dir = try safetyDirectory
        let unrelated = dir.appendingPathComponent("Unrelated.json")
        try Data("keep me".utf8).write(to: unrelated)

        let items = try SafetyBackupStore.list(manager: manager)
        let victim = try XCTUnwrap(items.first(where: { $0.fileName == first.lastPathComponent }))
        try SafetyBackupStore.delete(victim, manager: manager)

        XCTAssertFalse(FileManager.default.fileExists(atPath: first.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: second.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: unrelated.path))
        XCTAssertEqual(try SafetyBackupStore.list(manager: manager).count, 1)
    }

    func testRestoringSafetyCopyCreatesOneNewSafetyCopyAndDoesNotRecurse() throws {
        _ = try TestSupport.addTransaction(manager: manager, amount: 1000, date: "2026-03-01")
        let olderSafety = try BackupService.writeSafetyBackup(manager: manager)
        _ = try TestSupport.addTransaction(manager: manager, amount: 2000, date: "2026-03-02")
        XCTAssertEqual(try count(), 2)
        let decoded = try BackupFileCodec.decode(Data(contentsOf: olderSafety))

        let result = try BackupService.restore(data: decoded.raw, manager: manager)
        XCTAssertEqual(try count(), 1, "the selected pre-restore copy must roll the ledger back")
        XCTAssertNotEqual(result.safetyBackupURL, olderSafety)
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.safetyBackupURL.path))

        let newSafety = try BackupFileCodec.decode(Data(contentsOf: result.safetyBackupURL)).backup
        XCTAssertEqual(newSafety.counts.transactions, 2,
                       "the new safety copy must contain the ledger as it was before this rollback")
        let items = try SafetyBackupStore.list(manager: manager)
        XCTAssertEqual(items.count, 2, "one rollback creates exactly one new safety copy, with no loop")
    }

    func testCorruptSafetyDataCannotDamageTheLedger() throws {
        _ = try TestSupport.addTransaction(manager: manager, amount: 1000, date: "2026-03-01")
        let before = try count()
        let beforeItems = try BackupService.writeSafetyBackup(manager: manager)
        XCTAssertTrue(FileManager.default.fileExists(atPath: beforeItems.path))

        XCTAssertThrowsError(try BackupService.restore(data: Data("not json".utf8), manager: manager))
        XCTAssertEqual(try count(), before)
    }

    func testConcurrentImportOfTheSameCSVCannotDoubleWrite() throws {
        _ = try TestSupport.addTransaction(manager: manager, amount: 1000, date: "2026-03-01")
        let csv = CSVExportService.makeCSV(details: try TransactionRepository(manager: manager)
            .allDetails(matching: SearchFilter(sort: .dateAsc)))
        let table = try TabularFile.make(fileName: "concurrent.csv", format: .csv,
                                         rawRows: try CSVCodec.parse(text: try CSVCodec.decodeText(csv)))
        let targetDirectory = directory.appendingPathComponent("concurrent-import", isDirectory: true)
        try FileManager.default.createDirectory(at: targetDirectory, withIntermediateDirectories: true)
        let target = try DatabaseManager(url: targetDirectory.appendingPathComponent("ledger.sqlite"))
        let service = ImportService(manager: target)
        let analysis = try service.analyze(table: table,
                                           mapping: .guessed(headers: table.headers))
        XCTAssertEqual(analysis.validCount, 1)

        let group = DispatchGroup()
        let resultLock = NSLock()
        var successes = 0
        var failures = 0
        for _ in 0..<2 {
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                defer { group.leave() }
                do {
                    _ = try service.execute(analysis, skippingPossibleDuplicates: true,
                                            excludingInvalid: true)
                    resultLock.lock(); successes += 1; resultLock.unlock()
                } catch {
                    resultLock.lock(); failures += 1; resultLock.unlock()
                }
            }
        }
        group.wait()
        XCTAssertEqual(successes, 1)
        XCTAssertEqual(failures, 1)
        XCTAssertEqual(try TransactionRepository(manager: target).totalCount(), 1)
        XCTAssertEqual(try service.recentBatches().count, 1)
    }

    func testConcurrentFullRestoresAreSerializedAndLeaveOneValidLedger() throws {
        _ = try TestSupport.addTransaction(manager: manager, amount: 1000, date: "2026-03-01")
        let backupData = try BackupService.encode(try BackupService.makeBackup(manager: manager))
        _ = try TestSupport.addTransaction(manager: manager, amount: 2000, date: "2026-03-02")
        let restoreManager: DatabaseManager = try XCTUnwrap(manager)
        XCTAssertEqual(try count(), 2)

        let group = DispatchGroup()
        let resultLock = NSLock()
        var successes = 0
        var failures = 0
        for _ in 0..<2 {
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                defer { group.leave() }
                do {
                    _ = try BackupService.restore(data: backupData, manager: restoreManager)
                    resultLock.lock(); successes += 1; resultLock.unlock()
                } catch {
                    resultLock.lock(); failures += 1; resultLock.unlock()
                }
            }
        }
        group.wait()
        XCTAssertEqual(successes, 2)
        XCTAssertEqual(failures, 0)
        XCTAssertEqual(try count(), 1)
        XCTAssertNoThrow(try BackupService.makeBackup(manager: manager))
    }

    func testSafetyCopyFailureStopsRestoreBeforeAnyDestructiveWrite() throws {
        _ = try TestSupport.addTransaction(manager: manager, amount: 1000, date: "2026-03-01")
        let olderData = try BackupService.encode(try BackupService.makeBackup(manager: manager))
        _ = try TestSupport.addTransaction(manager: manager, amount: 2000, date: "2026-03-02")
        XCTAssertEqual(try count(), 2)

        // Replace the safety-copy directory with a regular file so writing the
        // required pre-restore safety copy fails. The current ledger must survive.
        let dir = try safetyDirectory
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try FileManager.default.removeItem(at: dir)
        try Data("blocker".utf8).write(to: dir)
        XCTAssertThrowsError(try BackupService.restore(data: olderData, manager: manager))
        XCTAssertEqual(try count(), 2)
    }
}
