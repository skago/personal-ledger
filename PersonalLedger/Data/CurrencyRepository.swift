import Foundation
import GRDB

struct ExchangeRateRepository {
    let manager: DatabaseManager

    func fetchAll(baseCurrency: String) throws -> [ExchangeRateRecord] {
        try manager.read { db in
            try ExchangeRateRecord.fetchAll(
                db,
                sql: "SELECT * FROM exchange_rates WHERE base_currency = ? ORDER BY currency",
                arguments: [baseCurrency]
            )
        }
    }

    func fetch(baseCurrency: String, currency: String) throws -> ExchangeRateRecord? {
        try manager.read { db in
            try ExchangeRateRecord.fetchOne(
                db,
                sql: "SELECT * FROM exchange_rates WHERE base_currency = ? AND currency = ?",
                arguments: [baseCurrency, currency]
            )
        }
    }

    @discardableResult
    func upsert(baseCurrency: String, currency: String, rateText: String,
                source: String = "manual") throws -> ExchangeRateRecord {
        let base = CurrencyCatalog.normalizedCode(baseCurrency)
        let foreign = CurrencyCatalog.normalizedCode(currency)
        guard CurrencyCatalog.isValidCode(base), CurrencyCatalog.isValidCode(foreign) else {
            throw LedgerError.validation("货币代码无效，请使用 ISO 4217 三位代码。")
        }
        guard base != foreign else {
            throw LedgerError.validation("基准货币与汇率币种不能相同。")
        }
        guard let rate = CurrencyMath.canonicalRate(rateText) else {
            throw LedgerError.validation("请输入大于零的有效汇率。")
        }
        return try manager.write { db in
            let now = LedgerDateFormat.now()
            if var existing = try ExchangeRateRecord.fetchOne(
                db, sql: "SELECT * FROM exchange_rates WHERE base_currency = ? AND currency = ?",
                arguments: [base, foreign]) {
                existing.rate = rate
                existing.source = source
                existing.updatedAt = now
                try existing.update(db)
                return existing
            }
            let record = ExchangeRateRecord(id: UUID().uuidString.lowercased(), baseCurrency: base,
                                            currency: foreign, rate: rate, source: source, updatedAt: now)
            try record.insert(db)
            return record
        }
    }

    func delete(id: String) throws {
        try manager.write { db in
            guard let existing = try ExchangeRateRecord.fetchOne(db, key: id) else { return }
            try existing.delete(db)
        }
    }
}

enum CurrencyMigrationError: LocalizedError {
    case invalidCurrency
    case sameCurrency
    case missingRates([String])
    case invalidRate(String)

    var errorDescription: String? {
        switch self {
        case .invalidCurrency: "货币代码无效，请使用 ISO 4217 三位代码。"
        case .sameCurrency: "新基准货币与当前基准货币相同。"
        case .missingRates(let codes):
            "缺少以下币种到新基准货币的有效汇率：\(codes.joined(separator: "、"))。请补充后再确认。"
        case .invalidRate(let code):
            "币种 \(code) 的汇率无效，请输入大于零的十进制数。"
        }
    }
}

/// Explicit, transactional base-currency migration. Originals never change;
/// the derived base amount and rate are replaced only after the caller supplies
/// every required rate. Every replaced snapshot is archived first.
struct CurrencyMigrationService {
    let manager: DatabaseManager

    func requiredCurrencies(to newBase: String) throws -> [String] {
        guard CurrencyCatalog.isValidCode(newBase) else {
            throw CurrencyMigrationError.invalidCurrency
        }
        let settings = try SettingsRepository(manager: manager).fetch()
        return try manager.read { db in
            let codes = try String.fetchAll(db, sql: """
                SELECT DISTINCT COALESCE(original_currency, base_currency, ?)
                FROM transactions
                """, arguments: [settings.currency])
            return codes.filter { $0 != newBase }.sorted()
        }
    }

    /// Returns the number of transactions re-expressed in the new base.
    @discardableResult
    func changeBase(to newBase: String, rates: [String: String]) throws -> Int {
        guard CurrencyCatalog.isValidCode(newBase) else {
            throw CurrencyMigrationError.invalidCurrency
        }
        let oldSettings = try SettingsRepository(manager: manager).fetch()
        let oldBase = CurrencyCatalog.normalizedCode(oldSettings.currency)
        guard oldBase != newBase else { throw CurrencyMigrationError.sameCurrency }
        let required = try requiredCurrencies(to: newBase)
        var canonical: [String: String] = [:]
        for code in required {
            guard let raw = rates[code], CurrencyMath.parseRate(raw) != nil else {
                throw CurrencyMigrationError.missingRates(required.filter { rates[$0] == nil || CurrencyMath.parseRate(rates[$0] ?? "") == nil })
            }
            guard let value = CurrencyMath.canonicalRate(raw) else {
                throw CurrencyMigrationError.invalidRate(code)
            }
            canonical[code] = value
        }

        return try manager.write { db in
            let now = LedgerDateFormat.now()
            let transactions = try LedgerTransaction.fetchAll(db, sql: "SELECT * FROM transactions")
            for transaction in transactions {
                let original = CurrencyCatalog.normalizedCode(transaction.originalCurrency ?? transaction.baseCurrency ?? oldBase)
                let newRate = original == newBase ? "1" : (canonical[original] ?? "1")
                guard original == newBase || canonical[original] != nil,
                      let newAmount = CurrencyMath.convert(amountMinor: transaction.amountMinor,
                                                           originalCurrency: original,
                                                           baseCurrency: newBase,
                                                           rateText: newRate) else {
                    throw CurrencyMigrationError.invalidRate(original)
                }
                let history = TransactionRateHistoryRecord(
                    id: UUID().uuidString.lowercased(), transactionId: transaction.id,
                    baseCurrency: transaction.baseCurrency ?? oldBase,
                    baseAmountMinor: transaction.statisticalBaseMinor,
                    exchangeRate: transaction.exchangeRate,
                    rateSource: transaction.rateSource,
                    rateRecordedAt: transaction.rateRecordedAt,
                    archivedAt: now
                )
                try history.insert(db)
                try db.execute(sql: """
                    UPDATE transactions SET
                        original_currency = ?, base_currency = ?, base_amount_minor = ?,
                        exchange_rate = ?, rate_source = 'base_change',
                        rate_recorded_at = ?, conversion_status = 'converted'
                    WHERE id = ?
                    """, arguments: [original, newBase, newAmount, newRate, now, transaction.id])
            }

            for code in canonical.keys.sorted() {
                let rate = canonical[code]!
                if var existing = try ExchangeRateRecord.fetchOne(
                    db, sql: "SELECT * FROM exchange_rates WHERE base_currency = ? AND currency = ?",
                    arguments: [newBase, code]) {
                    existing.rate = rate
                    existing.source = "base_change"
                    existing.updatedAt = now
                    try existing.update(db)
                } else {
                    try ExchangeRateRecord(id: UUID().uuidString.lowercased(), baseCurrency: newBase,
                                           currency: code, rate: rate, source: "base_change",
                                           updatedAt: now).insert(db)
                }
            }
            try db.execute(sql: "UPDATE app_settings SET currency = ?, updated_at = ? WHERE id = 1",
                           arguments: [newBase, now])
            return transactions.count
        }
    }
}
