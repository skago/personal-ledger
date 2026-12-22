#if DEBUG
import Foundation

/// DEBUG-only phase recorder for P4.1.3 performance evidence. It is active
/// only with the `-reviewPerfTrace YES` launch argument. Records are appended
/// to a JSON file in the app's temporary directory, which the host test
/// harness reads after the UI performance test to separate data-layer phases,
/// main-actor state update, content availability and pagination latency.
///
/// This is intentionally NOT a production cache or telemetry: no Release code,
/// no network, no user data — only phase names, millisecond values and a test
/// scenario name.
enum FinancialReviewTimingRecorder {
    private struct Event: Codable {
        let name: String
        let milliseconds: Double?
        let timestamp: Double
        let scenario: String
        let isMainThread: Bool
    }

    private static let lock = NSLock()
    private static var events: [Event] = []
    private static var loaded = false
    private static let fileName = "p413-review-timing.json"

    private static var storeURL: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
    }

    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: "reviewPerfTrace")
    }

    static func handleLaunchArguments() {
        guard UserDefaults.standard.bool(forKey: "reviewPerfReset") else { return }
        UserDefaults.standard.removeObject(forKey: "reviewPerfReset")
        reset()
    }

    static func reset() {
        lock.lock()
        events = []
        loaded = true
        lock.unlock()
        try? FileManager.default.removeItem(at: storeURL)
    }

    /// Names of recorded times are stable strings consumed by the test report.
    /// The `milliseconds` of a span is supplied by the caller; its `timestamp`
    /// is the wall-clock time at recording so the report can correlate phases.
    static func record(_ name: String, milliseconds: Double? = nil) {
        guard isEnabled else { return }
        let scenario = UserDefaults.standard.string(forKey: "reviewScenario") ?? "production"
        let event = Event(name: name, milliseconds: milliseconds,
                          timestamp: CFAbsoluteTimeGetCurrent(),
                          scenario: scenario, isMainThread: Thread.isMainThread)
        lock.lock()
        if !loaded {
            events = loadFromDisk()
            loaded = true
        }
        events.append(event)
        let data = try? JSONEncoder().encode(events)
        lock.unlock()
        if let data { try? data.write(to: storeURL, options: .atomic) }
    }

    static func snapshot() -> [[String: Any]] {
        lock.lock()
        defer { lock.unlock() }
        if !loaded {
            events = loadFromDisk()
            loaded = true
        }
        return events.map { event in
            ["name": event.name, "milliseconds": event.milliseconds ?? 0,
             "timestamp": event.timestamp, "scenario": event.scenario,
             "isMainThread": event.isMainThread]
        }
    }

    private static func loadFromDisk() -> [Event] {
        guard let data = try? Data(contentsOf: storeURL),
              let decoded = try? JSONDecoder().decode([Event].self, from: data) else { return [] }
        return decoded
    }
}
#endif
