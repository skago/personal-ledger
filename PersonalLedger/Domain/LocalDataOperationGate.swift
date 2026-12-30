import Foundation

/// Serializes operations that replace or insert a batch into the local ledger.
/// The UI already prevents double taps; this gate protects the service layer
/// from overlapping restore / merge / import work entering from other screens.
enum LocalDataOperationGate {
    private static let lock = NSLock()

    static func run<T>(_ operation: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try operation()
    }
}
