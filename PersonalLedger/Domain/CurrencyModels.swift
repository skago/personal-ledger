import Foundation
import GRDB

/// ISO 4217 metadata. Fraction digits come from Foundation's currency
/// formatter, so JPY=0, CNY=2, KWD=3 and future currencies do not rely on a
/// hand-maintained decimal table. Financial math remains Decimal / integer.
struct CurrencyDefinition: Identifiable, Hashable {
    let code: String
    let fractionDigits: Int
    let name: String
    var id: String { code }
}

enum CurrencyCatalog {
    static let fallbackCode = "CNY"
    static let preferredCodes = [
        "CNY", "USD", "EUR", "JPY", "KWD", "GBP", "HKD", "TWD", "SGD",
        "AUD", "CAD", "CHF", "KRW", "THB", "MYR", "INR"
    ]

    static let allCodes: [String] = {
        let iso = Locale.Currency.isoCurrencies.map(\.identifier)
        return Array(Set(iso).union(preferredCodes)).sorted()
    }()

    private static let fractionLock = NSLock()
    private static var fractionCache: [String: Int] = [:]

    static func isValidCode(_ raw: String?) -> Bool {
        guard let raw else { return false }
        let code = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return code.count == 3 && code == code.uppercased() && allCodes.contains(code)
    }

    static func normalizedCode(_ raw: String?, fallback: String = fallbackCode) -> String {
        guard let raw else { return fallback }
        let code = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return isValidCode(code) ? code : fallback
    }

    static func fractionDigits(for raw: String) -> Int {
        let code = normalizedCode(raw)
        fractionLock.lock()
        if let cached = fractionCache[code] {
            fractionLock.unlock()
            return cached
        }
        fractionLock.unlock()
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: "en_US")
        formatter.currencyCode = code
        let digits = max(0, min(4, formatter.maximumFractionDigits))
        fractionLock.lock()
        fractionCache[code] = digits
        fractionLock.unlock()
        return digits
    }

    static func name(for raw: String) -> String {
        let code = normalizedCode(raw)
        let locale = Locale(identifier: L10n.locale.identifier)
        return locale.localizedString(forCurrencyCode: code) ?? code
    }

    static func definition(for raw: String) -> CurrencyDefinition {
        let code = normalizedCode(raw)
        return CurrencyDefinition(code: code, fractionDigits: fractionDigits(for: code),
                                  name: name(for: code))
    }

    /// Only used when no settings row exists yet. Existing ledgers never change
    /// their base currency automatically.
    static func recommendedBaseCurrency(locale: Locale = .current) -> String {
        if let code = locale.currency?.identifier, isValidCode(code) { return code }
        let region = locale.region?.identifier ?? ""
        switch region {
        case "CN": return "CNY"
        case "US": return "USD"
        case "JP": return "JPY"
        case "GB": return "GBP"
        case "KR", "KRX": return "KRW"
        case "AU": return "AUD"
        case "CA": return "CAD"
        case "SG": return "SGD"
        case "HK": return "HKD"
        case "TW": return "TWD"
        case "CH": return "CHF"
        case "IN": return "INR"
        default:
            // Euro-area regions and other supported markets normally resolve
            // through `locale.currency` above; this deterministic fallback is
            // only for locales without a currency.
            return "USD"
        }
    }
}

enum CurrencyMath {
    private static let posix = Locale(identifier: "en_US_POSIX")

    static func fractionalScale(_ digits: Int) -> Decimal {
        var result = Decimal(1)
        for _ in 0..<max(0, digits) { result *= Decimal(10) }
        return result
    }

    static func decimal(_ minor: Int64, fractionDigits: Int) -> Decimal {
        Decimal(minor) / fractionalScale(fractionDigits)
    }

    static func parseRate(_ raw: String) -> Decimal? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let value = Decimal(string: text, locale: posix),
              !value.isNaN, value > 0 else { return nil }
        return value
    }

    static func canonicalRate(_ raw: String) -> String? {
        guard let value = parseRate(raw) else { return nil }
        return NSDecimalNumber(decimal: value).stringValue
    }

    /// Convert an original-currency minor amount into base-currency minor
    /// units. Exchange rate means: 1 unit of original currency = rate units of
    /// base currency. All arithmetic is Decimal; no binary floating point.
    static func convert(amountMinor: Int64, originalCurrency: String, baseCurrency: String,
                        rateText: String) -> Int64? {
        guard amountMinor > 0,
              let rate = parseRate(rateText),
              CurrencyCatalog.isValidCode(originalCurrency),
              CurrencyCatalog.isValidCode(baseCurrency) else { return nil }
        let originalDigits = CurrencyCatalog.fractionDigits(for: originalCurrency)
        let baseDigits = CurrencyCatalog.fractionDigits(for: baseCurrency)
        var value = decimal(amountMinor, fractionDigits: originalDigits) * rate
        value *= fractionalScale(baseDigits)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .plain)
        let number = NSDecimalNumber(decimal: rounded)
        guard number != .notANumber else { return nil }
        let converted = number.int64Value
        guard converted >= 0, converted <= Money.maxMinor,
              number.compare(NSDecimalNumber(value: converted)) == .orderedSame else { return nil }
        return converted
    }
}

/// The runtime presentation currency for aggregates. AppModel keeps this in
/// sync with app_settings.currency on launch and after any settings update.
enum CurrencyDisplay {
    private static let baseCurrencyLock = NSLock()
    private static var storedBaseCurrency = CurrencyCatalog.fallbackCode

    static var baseCurrency: String {
        get {
            baseCurrencyLock.lock()
            defer { baseCurrencyLock.unlock() }
            return storedBaseCurrency
        }
        set {
            baseCurrencyLock.lock()
            storedBaseCurrency = newValue
            baseCurrencyLock.unlock()
        }
    }

    private struct FormatterKey: Hashable {
        let localeIdentifier: String
        let currencyCode: String
        let digits: Int
        let isCurrency: Bool
    }

    private static let formatterLock = NSLock()
    private static var formatterCache: [FormatterKey: NumberFormatter] = [:]

    private static func formatDecimal(
        _ amount: Decimal,
        locale: Locale,
        currencyCode: String,
        digits: Int,
        isCurrency: Bool
    ) -> String? {
        let key = FormatterKey(
            localeIdentifier: locale.identifier,
            currencyCode: isCurrency ? currencyCode : "",
            digits: digits,
            isCurrency: isCurrency
        )
        let number = NSDecimalNumber(decimal: amount)
        formatterLock.lock()
        defer { formatterLock.unlock() }
        let formatter: NumberFormatter
        if let existing = formatterCache[key] {
            formatter = existing
        } else {
            if formatterCache.count >= 64 {
                formatterCache.removeAll(keepingCapacity: true)
            }
            let created = NumberFormatter()
            created.numberStyle = isCurrency ? .currency : .decimal
            created.locale = locale
            if isCurrency {
                created.currencyCode = currencyCode
            }
            created.minimumFractionDigits = digits
            created.maximumFractionDigits = digits
            created.usesGroupingSeparator = true
            formatterCache[key] = created
            formatter = created
        }
        return formatter.string(from: number)
    }

    static func money(minor: Int64, currencyCode: String? = nil, locale: Locale? = nil) -> String {
        let code = CurrencyCatalog.normalizedCode(currencyCode ?? baseCurrency)
        let digits = CurrencyCatalog.fractionDigits(for: code)
        let amount = CurrencyMath.decimal(abs(minor), fractionDigits: digits)
        return formatDecimal(amount, locale: locale ?? L10n.locale,
                             currencyCode: code, digits: digits, isCurrency: true)
            ?? CurrencyMath.currencyString(minor: abs(minor), code: code, digits: digits)
    }

    static func number(minor: Int64, currencyCode: String? = nil, locale: Locale? = nil) -> String {
        let code = CurrencyCatalog.normalizedCode(currencyCode ?? baseCurrency)
        let digits = CurrencyCatalog.fractionDigits(for: code)
        let amount = CurrencyMath.decimal(abs(minor), fractionDigits: digits)
        return formatDecimal(amount, locale: locale ?? L10n.locale,
                             currencyCode: code, digits: digits, isCurrency: false)
            ?? CurrencyMath.currencyString(minor: abs(minor), code: code, digits: digits, symbol: "")
    }
}

private extension CurrencyMath {
    static func currencyString(minor: Int64, code: String, digits: Int, symbol: String? = nil) -> String {
        let scale = fractionalScale(digits)
        let whole = minor / Int64(NSDecimalNumber(decimal: scale).int64Value)
        let fraction = minor % Int64(NSDecimalNumber(decimal: scale).int64Value)
        var fractionText = ""
        if digits > 0 {
            let raw = String(fraction)
            fractionText = "." + String(repeating: "0", count: max(0, digits - raw.count)) + raw
        }
        let prefix = symbol ?? code
        let number = "\(whole)\(fractionText)"
        return prefix.isEmpty ? number : prefix + " " + number
    }
}

struct UnconvertedCurrencyBucket: Identifiable, Hashable, Sendable {
    let currencyCode: String
    let type: TransactionType
    let count: Int
    let amountMinor: Int64
    var id: String { "\(currencyCode)-\(type.rawValue)" }
}

enum UnconvertedCurrencyAggregation {
    static func buckets(from transactions: [LedgerTransaction]) -> [UnconvertedCurrencyBucket] {
        var grouped: [String: (code: String, type: TransactionType, count: Int, amount: Int64)] = [:]
        for tx in transactions where tx.statisticalBaseMinor == nil {
            let code = tx.effectiveOriginalCurrency
            let key = "\(code)-\(tx.type.rawValue)"
            var value = grouped[key] ?? (code, tx.type, 0, 0)
            value.count += 1
            value.amount += tx.amountMinor
            grouped[key] = value
        }
        return grouped.values.map {
            UnconvertedCurrencyBucket(currencyCode: $0.code, type: $0.type,
                                      count: $0.count, amountMinor: $0.amount)
        }.sorted { ($0.currencyCode, $0.type.rawValue) < ($1.currencyCode, $1.type.rawValue) }
    }
}

extension LedgerTransaction {
    var effectiveOriginalCurrency: String {
        CurrencyCatalog.normalizedCode(originalCurrency ?? baseCurrency ?? CurrencyDisplay.baseCurrency)
    }

    var effectiveBaseCurrency: String {
        CurrencyCatalog.normalizedCode(baseCurrency ?? CurrencyDisplay.baseCurrency)
    }

    /// nil explicitly means "saved but not converted". Legacy rows before the
    /// migration (or test fixtures inserted directly) fall back to amountMinor.
    var statisticalBaseMinor: Int64? {
        if conversionStatus == "unconverted" { return nil }
        return baseAmountMinor ?? amountMinor
    }

    var isConvertedToBase: Bool { statisticalBaseMinor != nil }
}

struct ExchangeRateRecord: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable {
    static let databaseTableName = "exchange_rates"
    var id: String
    var baseCurrency: String
    var currency: String
    /// 1 unit of `currency` equals this many units of `baseCurrency`.
    var rate: String
    var source: String
    var updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, currency, rate, source
        case baseCurrency = "base_currency"
        case updatedAt = "updated_at"
    }
}

struct TransactionRateHistoryRecord: Codable, FetchableRecord, PersistableRecord,
                                       Identifiable, Hashable {
    static let databaseTableName = "transaction_rate_history"
    var id: String
    var transactionId: String
    var baseCurrency: String
    var baseAmountMinor: Int64?
    var exchangeRate: String?
    var rateSource: String?
    var rateRecordedAt: String?
    var archivedAt: String

    enum CodingKeys: String, CodingKey {
        case id, exchangeRate = "exchange_rate"
        case transactionId = "transaction_id"
        case baseCurrency = "base_currency"
        case baseAmountMinor = "base_amount_minor"
        case rateSource = "rate_source"
        case rateRecordedAt = "rate_recorded_at"
        case archivedAt = "archived_at"
    }
}

extension LedgerTransaction {
    /// Localized provenance label for the immutable-ish rate snapshot on a row.
    var rateSourceLabel: String {
        switch rateSource {
        case "base": L10n.localized("基准货币（1:1）")
        case "legacy": L10n.localized("历史账单回填（1:1）")
        case "base_change": L10n.localized("基准货币切换时设置")
        case "import": L10n.localized("导入时使用基准货币")
        case "manual": L10n.localized("手动设置")
        default: L10n.localized("未设置")
        }
    }
}

/// Reserved boundary for a future optional automatic-rate feature. V1.3 ships
/// only manual rates and makes no network call. A future provider can return
/// decimal strings for `1 sourceCurrency = ? baseCurrency` without changing
/// transaction snapshots; network failure must never block basic bookkeeping.
protocol ExchangeRateProvider: Sendable {
    func latestRates(baseCurrency: String, currencies: [String]) async throws -> [String: String]
}
