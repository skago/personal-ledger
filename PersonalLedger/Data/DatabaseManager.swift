import Foundation
import GRDB

enum DatabaseManagerError: LocalizedError {
    case fileDatabaseRequired

    var errorDescription: String? {
        switch self {
        case .fileDatabaseRequired: "当前数据库不是文件数据库，无法执行此操作。"
        }
    }
}

/// Owns the single GRDB queue. UI and services never open SQLite directly.
final class DatabaseManager {
    let url: URL?
    private let queueLock = NSLock()
    private var queueStorage: DatabaseQueue
    private let configuration: Configuration

    /// Reads and queue replacement can happen on different threads (for
    /// example an automatic backup vs. a full restore). Reference replacement
    /// is guarded; DatabaseQueue itself serializes the database operations.
    private var queue: DatabaseQueue {
        get {
            queueLock.lock()
            defer { queueLock.unlock() }
            return queueStorage
        }
        set {
            queueLock.lock()
            queueStorage = newValue
            queueLock.unlock()
        }
    }

    init(url: URL) throws {
        self.url = url
        var configuration = Configuration()
        configuration.prepareDatabase { db in
            try db.execute(sql: "PRAGMA foreign_keys = ON")
        }
        self.configuration = configuration
        let queue = try DatabaseQueue(path: url.path, configuration: configuration)
        self.queueStorage = queue
        try Self.prepare(queue)
    }

    /// In-memory queue used by tests and as a safe placeholder during a file
    /// database swap.
    init(inMemory: Bool = true) throws {
        self.url = nil
        var configuration = Configuration()
        configuration.prepareDatabase { db in
            try db.execute(sql: "PRAGMA foreign_keys = ON")
        }
        self.configuration = configuration
        let queue = try DatabaseQueue(configuration: configuration)
        self.queueStorage = queue
        try Self.prepare(queue)
    }

    private static func prepare(_ queue: DatabaseQueue) throws {
        try Migrations.migrator.migrate(queue)
        try queue.write { db in
            try SeedData.seedIfNeeded(db)
        }
    }

    func read<T>(_ block: @escaping (Database) throws -> T) throws -> T {
        try queue.read(block)
    }

    /// Cancellation-aware read that executes on GRDB's serial database queue,
    /// never on the caller's actor. Use this from SwiftUI tasks so SQLite and
    /// model decoding do not block the main thread.
    func read<T: Sendable>(_ block: @escaping @Sendable (Database) throws -> T) async throws -> T {
        try await queue.read(block)
    }

    func write<T>(_ block: @escaping (Database) throws -> T) throws -> T {
        try queue.write(block)
    }

    /// Closes the current connection by replacing it with an in-memory queue.
    /// The caller is responsible for reopening the file or moving a validated
    /// replacement into place. Used only inside BackupService's restore path.
    func suspendFileConnection() throws {
        guard url != nil else { throw DatabaseManagerError.fileDatabaseRequired }
        let replacement = try DatabaseQueue(configuration: configuration)
        queue = replacement
    }

    func reopenFileConnection() throws {
        guard let url else { throw DatabaseManagerError.fileDatabaseRequired }
        let replacement = try DatabaseQueue(path: url.path, configuration: configuration)
        try Migrations.migrator.migrate(replacement)
        queue = replacement
    }

    /// Used after a successfully validated replacement has been moved onto `url`.
    func reopenAfterReplacement() throws {
        try reopenFileConnection()
    }

    func withQueue<T>(_ body: (DatabaseQueue) throws -> T) throws -> T {
        try body(queue)
    }
}

extension DatabaseManager {
    static func defaultDatabaseURL() throws -> URL {
        let fileManager = FileManager.default
        let support = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directory = support.appendingPathComponent("PersonalLedger", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("ledger.sqlite")
    }
}
