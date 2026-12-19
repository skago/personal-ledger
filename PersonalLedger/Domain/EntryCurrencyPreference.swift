import Foundation

/// Presentation preference for the entry currency field. Off by default:
/// ordinary bookkeeping uses the base currency only. UserDefaults is enough
/// because this is a display preference, not ledger data or a backup field.
enum EntryCurrencyPreference {
    static let key = "ledger.entry.showCurrencyField"

    static func load(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: key)
    }

    static func save(_ isVisible: Bool, defaults: UserDefaults = .standard) {
        defaults.set(isVisible, forKey: key)
    }

    static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
    }
}
