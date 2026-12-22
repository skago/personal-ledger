import Foundation

/// The calendar day used by the monthly review. Production reads the device's
/// local Calendar (including the current time zone). The clock is injectable
/// so date-rollover and timezone tests can supply their own `now` / `calendar`
/// without changing global system state.
///
/// DEBUG UI tests can pin a deterministic day with
/// `-uiTestReviewToday 2026-12-21` (a UserDefaults launch argument); the pin is
/// compiled out of Release so the shipped app can never carry test time.
struct FinancialReviewClock {
    private let provider: () -> DateOnly

    init(provider: @escaping () -> DateOnly) {
        self.provider = provider
    }

    /// Live clock, optionally with injectable `now` / `calendar` closures.
    /// The DEBUG launch pin takes precedence when present.
    init(now: @escaping () -> Date = Date.init,
         calendar: @escaping () -> Calendar = { .ledger }) {
        self.provider = {
#if DEBUG
            if let raw = UserDefaults.standard.string(forKey: "uiTestReviewToday"),
               let pinned = DateOnly(string: raw) {
                return pinned
            }
#endif
            return DateOnly(date: now(), calendar: calendar())
        }
    }

    func today() -> DateOnly { provider() }

    static let live = FinancialReviewClock()

    /// Deterministic clock for tests; ignores the DEBUG launch pin.
    static func fixed(_ date: DateOnly) -> FinancialReviewClock {
        FinancialReviewClock(provider: { date })
    }
}

/// The calendar state kept by the monthly review. A date rollover changes only
/// `asOf`; it never changes the user's selected month. This keeps a historical
/// month selected by the user from jumping back to the default month at
/// midnight, and lets the view react to a new day without polling.
struct FinancialReviewDateState: Equatable {
    var anchor: DateOnly
    var asOf: DateOnly

    /// Returns true when the visible cutoff actually changed.
    @discardableResult
    mutating func refresh(asOf now: DateOnly) -> Bool {
        guard asOf != now else { return false }
        asOf = now
        return true
    }

    var currentMonth: DateOnly { asOf.firstDayOfMonth }
    var isViewingCurrentMonth: Bool { anchor == currentMonth }
    var defaultAnchor: DateOnly { FinancialReviewPeriod.latestCompleteMonth(asOf: asOf) }
}
