import Foundation

/// Integer-minor-unit money helpers. The currency decimal count is supplied by
/// CurrencyCatalog / CurrencyDisplay instead of assuming every currency has
/// two decimals. No binary floating point is used for financial arithmetic.
enum Money {
    /// ¥9,999,999,999.99 in two-decimal minor units. This is also an upper
    /// guard for other currencies and remains far beyond personal usage.
    static let maxMinor: Int64 = 999_999_999_999

    private static func pow10(_ digits: Int) -> Int64 {
        var result: Int64 = 1
        for _ in 0..<max(0, min(6, digits)) { result *= 10 }
        return result
    }

    static func parse(_ raw: String, allowFormatting: Bool = false,
                      fractionDigits: Int = 2) -> Int64? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }

        if value.hasPrefix("-") {
            value.removeFirst()
        } else if value.hasPrefix("+") {
            value.removeFirst()
        }
        if allowFormatting {
            value = value.replacingOccurrences(of: ",", with: "")
                .replacingOccurrences(of: "，", with: "")
                .replacingOccurrences(of: " ", with: "")
            value = String(value.filter { $0.isNumber || $0 == "." })
        }
        guard !value.isEmpty else { return nil }
        let digits = max(0, min(6, fractionDigits))
        let pieces = value.split(separator: ".", omittingEmptySubsequences: false)
        guard pieces.count <= 2 else { return nil }
        let wholeText = String(pieces[0])
        let fractionText: String
        if pieces.count == 2 {
            fractionText = String(pieces[1])
            guard fractionText.count <= digits else { return nil }
        } else {
            fractionText = ""
        }
        guard !wholeText.isEmpty, wholeText.allSatisfy(\.isNumber) else { return nil }
        guard fractionText.allSatisfy(\.isNumber) else { return nil }
        guard let whole = Int64(wholeText) else { return nil }
        let factor = pow10(digits)
        guard whole <= maxMinor / factor else { return nil }
        let padded = digits == 0 ? "" : fractionText.padding(toLength: digits, withPad: "0", startingAt: 0)
        let fraction = digits == 0 ? 0 : (Int64(padded) ?? 0)
        let (multiplied, overflow) = whole.multipliedReportingOverflow(by: factor)
        guard !overflow else { return nil }
        let (total, addOverflow) = multiplied.addingReportingOverflow(fraction)
        guard !addOverflow, total > 0, total <= maxMinor else { return nil }
        return total
    }

    /// Exact decimal input string with the currency's fraction digits and no
    /// grouping separators. Used to prefill amount fields when editing.
    static func decimalString(_ minor: Int64, fractionDigits: Int = 2) -> String {
        let digits = max(0, min(6, fractionDigits))
        let factor = pow10(digits)
        let absolute = abs(minor)
        if digits == 0 { return "\(absolute / factor)" }
        let fraction = absolute % factor
        let text = String(fraction)
        return "\(absolute / factor).\(String(repeating: "0", count: max(0, digits - text.count)) + text)"
    }

    static func exceedsMaximum(_ raw: String, fractionDigits: Int = 2) -> Bool {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = max(0, min(6, fractionDigits))
        let pieces = value.split(separator: ".", omittingEmptySubsequences: false)
        guard pieces.count <= 2, let whole = Int64(pieces[0]),
              pieces[0].allSatisfy(\.isNumber) else { return false }
        let factor = pow10(digits)
        let maximumWhole = maxMinor / factor
        if whole > maximumWhole { return true }
        guard whole == maximumWhole, pieces.count == 2 else { return false }
        let fractionText = String(pieces[1])
        guard fractionText.count <= digits, fractionText.allSatisfy(\.isNumber) else { return false }
        let padded = digits == 0 ? "" : fractionText.padding(toLength: digits, withPad: "0", startingAt: 0)
        let fraction = digits == 0 ? 0 : (Int64(padded) ?? 0)
        return fraction > maxMinor % factor
    }

    static func twoDigits(_ value: Int64) -> String {
        String(format: "%02lld", value)
    }

    /// Grouped amount, no currency symbol, using the active base currency's
    /// decimal digits (or an explicit ISO code).
    static func grouped(_ minor: Int64, currencyCode: String? = nil) -> String {
        CurrencyDisplay.number(minor: minor, currencyCode: currencyCode, locale: L10n.locale)
    }

    /// Localized currency string using the active base currency. Pass an
    /// explicit ISO code for a transaction's original currency.
    static func currency(_ minor: Int64, currencyCode: String? = nil) -> String {
        CurrencyDisplay.money(minor: minor, currencyCode: currencyCode, locale: L10n.locale)
    }

    static func signedCurrency(_ minor: Int64, type: TransactionType,
                               currencyCode: String? = nil) -> String {
        "\(type.sign)\(currency(minor, currencyCode: currencyCode))"
    }

    static func signedCompact(_ minor: Int64, type: TransactionType,
                              currencyCode: String? = nil) -> String {
        "\(type.sign)\(grouped(minor, currencyCode: currencyCode))"
    }

    /// Presentation used in the ledger and analytics surfaces: no currency
    /// symbol and no leading plus. Expense (or a negative net) gets a plain
    /// leading minus as the only sign; income stays unsigned. A foreign
    /// transaction keeps its ISO code as a quiet suffix so multi-currency
    /// records stay unambiguous without putting a symbol in front.
    static func plain(_ minor: Int64, type: TransactionType? = nil,
                      currencyCode: String? = nil) -> String {
        let code = CurrencyCatalog.normalizedCode(currencyCode ?? CurrencyDisplay.baseCurrency)
        let magnitude = grouped(abs(minor), currencyCode: code)
        let isNegative: Bool
        if let type {
            isNegative = type == .expense && minor != 0
        } else {
            isNegative = minor < 0
        }
        let sign = isNegative ? "-" : ""
        let suffix = code == CurrencyDisplay.baseCurrency ? "" : " \(code)"
        return "\(sign)\(magnitude)\(suffix)"
    }

    static func percentage(_ value: Double) -> String {
        if value == 0 { return "0%" }
        if value < 0.001 { return "<0.1%" }
        return String(format: "%.1f%%", value * 100)
    }
}
