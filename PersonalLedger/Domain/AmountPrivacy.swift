import Foundation

/// Privacy-aware presentation helpers for the monthly review flow. When the
/// user hides amounts, every visible string and every accessibility label is
/// generated from these helpers: raw values are replaced before they reach a
/// `Text`, never hidden with opacity, blur or colour.
enum AmountPrivacy {
    static let masked = "••••"

    static func currency(_ minor: Int64, hidden: Bool, currencyCode: String? = nil) -> String {
        guard !hidden else { return masked }
        if minor < 0 {
            return "-" + Money.currency(-minor, currencyCode: currencyCode)
        }
        return Money.currency(minor, currencyCode: currencyCode)
    }

    /// An expense shown as a negative ledger amount (`−¥8,400.00`).
    static func expense(_ minor: Int64, hidden: Bool, currencyCode: String? = nil) -> String {
        guard !hidden else { return masked }
        guard minor != 0 else { return Money.currency(0, currencyCode: currencyCode) }
        return "−" + Money.currency(abs(minor), currencyCode: currencyCode)
    }

    /// A signed delta: `+¥540.00` / `−¥320.00` / `¥0.00`.
    static func delta(_ minor: Int64, hidden: Bool, currencyCode: String? = nil) -> String {
        guard !hidden else {
            if minor == 0 { return masked }
            return (minor < 0 ? "−" : "+") + masked
        }
        if minor == 0 { return Money.currency(0, currencyCode: currencyCode) }
        return (minor < 0 ? "−" : "+") + Money.currency(abs(minor), currencyCode: currencyCode)
    }

    static func percent(_ value: Decimal?, hidden: Bool) -> String? {
        guard let value else { return nil }
        guard !hidden else { return masked }
        let number = NSDecimalNumber(decimal: value).stringValue
        return value > 0 ? "+\(number)%" : "\(number)%"
    }

    static func originalAmount(_ minor: Int64, currencyCode: String, hidden: Bool) -> String {
        guard !hidden else { return masked }
        return CurrencyDisplay.money(minor: minor, currencyCode: currencyCode, locale: L10n.locale)
    }

    /// Accessibility labels must never contain the real value while hidden.
    static func accessibilityValue(_ text: String, hidden: Bool,
                                   label: String? = nil) -> String {
        guard hidden else { return text }
        if let label { return "\(label)，\(masked)" }
        return masked
    }
}
