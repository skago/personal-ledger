#if DEBUG
import Foundation

/// DEBUG-only fault switches used by P4.1.3 failure-path UI tests. Every
/// switch is read from the process launch arguments and is compiled out of
/// Release. A value of N causes the next N matching operations to fail.
enum FinancialReviewFaultInjection {
    private static let reportFailuresKey = "reviewFailReportCount"
    private static let relatedBillsFailuresKey = "reviewFailRelatedBillsCount"
    private static let reportDelayKey = "reviewReportDelayMs"
    private static let relatedBillsDelayKey = "reviewRelatedBillsDelayMs"

    static func consumeReportFailure() -> Bool {
        consume(.report)
    }

    /// Only pagination requests (offset > 0) are failed, so the first page and
    /// the retry path can be exercised independently.
    static func consumeRelatedBillsFailure(offset: Int) -> Bool {
        guard offset > 0 else { return false }
        return consume(.relatedBills)
    }

    static func delayReportIfNeeded() async throws {
        try await delay(forKey: reportDelayKey)
    }

    static func delayRelatedBillsIfNeeded() async throws {
        try await delay(forKey: relatedBillsDelayKey)
    }

    private static let lock = NSLock()
    private static var reportFailuresRemaining: Int?
    private static var relatedBillsFailuresRemaining: Int?

    /// Launch arguments live in the read-only NSArgumentDomain, so writing back
    /// to UserDefaults cannot decrement them. Keep an in-process counter that
    /// is initialised from the launch argument once per app launch instead.
    private static func consume(_ kind: FaultKind) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        switch kind {
        case .report:
            if reportFailuresRemaining == nil {
                reportFailuresRemaining = launchArgumentInt(reportFailuresKey)
            }
            guard (reportFailuresRemaining ?? 0) > 0 else { return false }
            reportFailuresRemaining! -= 1
            return true
        case .relatedBills:
            if relatedBillsFailuresRemaining == nil {
                relatedBillsFailuresRemaining = launchArgumentInt(relatedBillsFailuresKey)
            }
            guard (relatedBillsFailuresRemaining ?? 0) > 0 else { return false }
            relatedBillsFailuresRemaining! -= 1
            return true
        }
    }

    private enum FaultKind {
        case report
        case relatedBills
    }

    private static func delay(forKey key: String) async throws {
        let milliseconds = launchArgumentInt(key)
        guard milliseconds > 0 else { return }
        try await Task.sleep(nanoseconds: UInt64(milliseconds) * 1_000_000)
    }

    /// Fault switches are read directly from the process launch arguments.
    /// UserDefaults is not used for these values because an earlier build
    /// could leave a persistent `reviewFail…` value behind, and launch
    /// arguments live in a read-only domain that cannot be decremented.
    private static func launchArgumentInt(_ key: String) -> Int {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-" + key),
              index + 1 < arguments.count else { return 0 }
        return Int(arguments[index + 1]) ?? 0
    }
}
#endif
