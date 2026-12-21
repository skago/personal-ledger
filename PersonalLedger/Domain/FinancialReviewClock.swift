import Foundation

/// The calendar day used by the monthly review. Production always uses the
/// device's local day. DEBUG UI tests can pin a deterministic day with
/// `-uiTestReviewToday 2026-12-21` (a UserDefaults launch argument); the pin is
/// compiled out of Release so the shipped app can never carry test time.
enum FinancialReviewClock {
    static var today: DateOnly {
#if DEBUG
        if let raw = UserDefaults.standard.string(forKey: "uiTestReviewToday"),
           let pinned = DateOnly(string: raw) {
            return pinned
        }
#endif
        return DateOnly.today()
    }
}
