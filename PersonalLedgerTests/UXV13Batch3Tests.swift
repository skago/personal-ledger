import XCTest
import GRDB
@testable import PersonalLedger

final class CurrencyMathV13Tests: XCTestCase {
    func testCurrencyFractionDigitsAndDecimalParsing() {
        XCTAssertEqual(CurrencyCatalog.fractionDigits(for: "JPY"), 0)
        XCTAssertEqual(CurrencyCatalog.fractionDigits(for: "CNY"), 2)
        XCTAssertEqual(CurrencyCatalog.fractionDigits(for: "KWD"), 3)
        XCTAssertEqual(Money.parse("1500", fractionDigits: 0), 1500)
        XCTAssertNil(Money.parse("1500.5", fractionDigits: 0))
        XCTAssertEqual(Money.parse("1.234", fractionDigits: 3), 1234)
        XCTAssertNil(Money.parse("1.234", fractionDigits: 2))
        XCTAssertEqual(Money.decimalString(1234, fractionDigits: 3), "1.234")
        XCTAssertEqual(Money.decimalString(1500, fractionDigits: 0), "1500")
        XCTAssertEqual(CurrencyDisplay.number(minor: 1500, currencyCode: "JPY",
                                              locale: Locale(identifier: "en")), "1,500")
        XCTAssertEqual(CurrencyDisplay.number(minor: 1234, currencyCode: "KWD",
                                              locale: Locale(identifier: "en")), "1.234")
    }

    func testDecimalConversionAndInvalidRates() throws {
        XCTAssertEqual(CurrencyMath.convert(amountMinor: 5000, originalCurrency: "USD",
                                            baseCurrency: "CNY", rateText: "7.2"), 36000)
        XCTAssertEqual(CurrencyMath.convert(amountMinor: 10000, originalCurrency: "JPY",
                                            baseCurrency: "CNY", rateText: "0.048"), 48000)
        XCTAssertEqual(CurrencyMath.convert(amountMinor: 1234, originalCurrency: "KWD",
                                            baseCurrency: "CNY", rateText: "23.45"), 2894)
        XCTAssertNil(CurrencyMath.convert(amountMinor: 100, originalCurrency: "USD",
                                          baseCurrency: "CNY", rateText: "0"))
        XCTAssertNil(CurrencyMath.convert(amountMinor: 100, originalCurrency: "USD",
                                          baseCurrency: "CNY", rateText: "abc"))
    }
}

final class MultiCurrencyRepositoryV13Tests: XCTestCase {
    private var manager: DatabaseManager!
    private var directory: URL!

    override func setUpWithError() throws {
        directory = try TestSupport.makeTemporaryDirectory(prefix: "PLV13Currency")
        manager = try DatabaseManager(url: directory.appendingPathComponent("ledger.sqlite"))
    }

    override func tearDownWithError() throws {
        manager = nil
        CurrencyDisplay.baseCurrency = "CNY"
        if let directory { try? FileManager.default.removeItem(at: directory) }
    }

    private func draft(_ amount: Int64, currency: String, rate: String?,
                       date: String = "2026-03-01", category: String = "cat-expense-snack") -> TransactionDraft {
        TransactionDraft(type: .expense, amountMinor: amount, transactionDate: date,
                         categoryId: category, tagIds: [], merchant: "", note: "",
                         originalCurrency: currency, exchangeRate: rate)
    }

    func testConvertedAndUnconvertedAggregateConsistencyAndSearchSorting() throws {
        let repository = TransactionRepository(manager: manager)
        let cny = try repository.save(draft: draft(1000, currency: "CNY", rate: nil))
        let usd = try repository.save(draft: draft(5000, currency: "USD", rate: "7.2"))
        let jpy = try repository.save(draft: draft(10000, currency: "JPY", rate: nil))

        XCTAssertEqual(cny.baseAmountMinor, 1000)
        XCTAssertEqual(cny.exchangeRate, "1")
        XCTAssertEqual(cny.conversionStatus, "converted")
        XCTAssertEqual(usd.baseAmountMinor, 36000)
        XCTAssertEqual(usd.exchangeRate, "7.2")
        XCTAssertEqual(usd.originalCurrency, "USD")
        XCTAssertEqual(usd.amountMinor, 5000)
        XCTAssertEqual(jpy.originalCurrency, "JPY")
        XCTAssertEqual(jpy.amountMinor, 10000)
        XCTAssertNil(jpy.baseAmountMinor)
        XCTAssertEqual(jpy.conversionStatus, "unconverted")

        let period = AnalyticsPeriod.make(kind: .month, anchor: DateOnly(string: "2026-03-15")!)
        let snapshot = try AnalyticsRepository(manager: manager).snapshot(for: period)
        XCTAssertEqual(snapshot.expenseMinor, 37000)
        XCTAssertEqual(snapshot.incomeMinor, 0)
        XCTAssertEqual(snapshot.transactionCount, 3)
        XCTAssertEqual(snapshot.unconverted.count, 1)
        XCTAssertEqual(snapshot.unconverted.first?.currencyCode, "JPY")
        XCTAssertEqual(snapshot.unconverted.first?.amountMinor, 10000)
        XCTAssertEqual(snapshot.trend.reduce(Int64(0)) { $0 + $1.expenseMinor }, 37000)
        XCTAssertEqual(snapshot.expenseCategories.reduce(Int64(0)) { $0 + $1.amountMinor }, 37000)

        var filter = SearchFilter()
        filter.sort = .amountDesc
        let page = try repository.search(filter: filter)
        XCTAssertEqual(page.totalCount, 3)
        XCTAssertEqual(page.expenseMinor, 37000)
        XCTAssertEqual(page.unconverted.first?.currencyCode, "JPY")
        XCTAssertEqual(page.items.map(\.transaction.originalCurrency), ["USD", "CNY", "JPY"])

        // A change made to the common-rate table does not touch the saved snapshot.
        let rates = ExchangeRateRepository(manager: manager)
        _ = try rates.upsert(baseCurrency: "CNY", currency: "USD", rateText: "7.2")
        _ = try rates.upsert(baseCurrency: "CNY", currency: "USD", rateText: "8.0")
        let later = try repository.fetch(id: usd.id)?.transaction
        XCTAssertEqual(later?.baseAmountMinor, 36000)
        XCTAssertEqual(later?.exchangeRate, "7.2")
        XCTAssertEqual(try AnalyticsRepository(manager: manager).snapshot(for: period).expenseMinor, 37000)
    }

    func testEditingKeepsOriginalAndArchivesPreviousRateSnapshot() throws {
        let repository = TransactionRepository(manager: manager)
        let usd = try repository.save(draft: draft(5000, currency: "USD", rate: "7.2"))
        var edit = TransactionDraft(transaction: usd, tagIds: [])
        edit.amountMinor = 6000
        let updated = try repository.save(draft: edit, editing: usd.id)
        XCTAssertEqual(updated.amountMinor, 6000)
        XCTAssertEqual(updated.baseAmountMinor, 43200)
        XCTAssertEqual(updated.originalCurrency, "USD")
        XCTAssertEqual(updated.exchangeRate, "7.2")

        let history = try manager.read { db in
            try TransactionRateHistoryRecord.fetchAll(
                db, sql: "SELECT * FROM transaction_rate_history WHERE transaction_id = ?",
                arguments: [usd.id])
        }
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(history.first?.baseAmountMinor, 36000)
        XCTAssertEqual(history.first?.exchangeRate, "7.2")
        XCTAssertEqual(history.first?.baseCurrency, "CNY")
    }

    func testBaseCurrencyChangeBlocksMissingRatesThenRebasesWithHistoryAndBackup() throws {
        let repository = TransactionRepository(manager: manager)
        let cny = try repository.save(draft: draft(10000, currency: "CNY", rate: nil))
        let usd = try repository.save(draft: draft(5000, currency: "USD", rate: "7.2"))
        let jpy = try repository.save(draft: draft(10000, currency: "JPY", rate: nil))
        let service = CurrencyMigrationService(manager: manager)
        XCTAssertEqual(try service.requiredCurrencies(to: "USD"), ["CNY", "JPY"])

        XCTAssertThrowsError(try service.changeBase(to: "USD", rates: ["CNY": "0.1389"]))
        XCTAssertEqual(try SettingsRepository(manager: manager).fetch().currency, "CNY")
        XCTAssertEqual(try repository.fetch(id: cny.id)?.transaction.baseCurrency, "CNY")
        XCTAssertEqual(try repository.fetch(id: usd.id)?.transaction.baseAmountMinor, 36000)

        let changed = try service.changeBase(to: "USD", rates: ["CNY": "0.1389", "JPY": "0.0068"])
        XCTAssertEqual(changed, 3)
        XCTAssertEqual(try SettingsRepository(manager: manager).fetch().currency, "USD")
        let newCNY = try XCTUnwrap(try repository.fetch(id: cny.id)?.transaction)
        let newUSD = try XCTUnwrap(try repository.fetch(id: usd.id)?.transaction)
        let newJPY = try XCTUnwrap(try repository.fetch(id: jpy.id)?.transaction)
        XCTAssertEqual(newCNY.amountMinor, 10000)
        XCTAssertEqual(newCNY.originalCurrency, "CNY")
        XCTAssertEqual(newCNY.baseCurrency, "USD")
        XCTAssertEqual(newCNY.baseAmountMinor, 1389)
        XCTAssertEqual(newUSD.baseAmountMinor, 5000)
        XCTAssertEqual(newUSD.exchangeRate, "1")
        XCTAssertEqual(newJPY.baseAmountMinor, 6800)
        XCTAssertEqual(newJPY.exchangeRate, "0.0068")
        XCTAssertTrue([newCNY, newUSD, newJPY].allSatisfy { $0.conversionStatus == "converted" })
        XCTAssertEqual(try ExchangeRateRepository(manager: manager).fetchAll(baseCurrency: "USD").count, 2)

        let period = AnalyticsPeriod.make(kind: .month, anchor: DateOnly(string: "2026-03-15")!)
        let snapshot = try AnalyticsRepository(manager: manager).snapshot(for: period)
        XCTAssertEqual(snapshot.expenseMinor, 13189)
        XCTAssertTrue(snapshot.unconverted.isEmpty)

        let history = try manager.read { db in
            try TransactionRateHistoryRecord.fetchAll(db, sql: "SELECT * FROM transaction_rate_history ORDER BY transaction_id")
        }
        XCTAssertEqual(history.count, 3)
        XCTAssertTrue(history.allSatisfy { $0.baseCurrency == "CNY" })
        XCTAssertTrue(history.contains { $0.baseAmountMinor == 36000 && $0.exchangeRate == "7.2" })

        let backup = try BackupService.makeBackup(manager: manager)
        XCTAssertEqual(backup.schemaVersion, 7)
        XCTAssertEqual(backup.exchangeRates?.count, 2)
        XCTAssertEqual(backup.transactionRateHistory?.count, 3)
        let data = try BackupService.encode(backup)
        _ = try BackupService.validate(data: data)
        _ = try TestSupport.addTransaction(manager: manager, amount: 500, date: "2026-03-02",
                                           categoryId: "cat-expense-metro")
        _ = try BackupService.restore(data: data, manager: manager)
        let restored = try TransactionRepository(manager: manager)
        XCTAssertEqual(try restored.fetch(id: newUSD.id)?.transaction.baseAmountMinor, 5000)
        XCTAssertEqual(try restored.fetch(id: newJPY.id)?.transaction.exchangeRate, "0.0068")
        XCTAssertEqual(try SettingsRepository(manager: manager).fetch().currency, "USD")
        XCTAssertEqual(try ExchangeRateRepository(manager: manager).fetchAll(baseCurrency: "USD").count, 2)
        let restoredHistory = try manager.read { db in
            try TransactionRateHistoryRecord.fetchCount(db)
        }
        XCTAssertEqual(restoredHistory, 3)
    }

    func testSchema6To7MigrationBackfillsOriginalCurrencyAndBaseSnapshot() throws {
        let directory = try TestSupport.makeTemporaryDirectory(prefix: "PLV13CurrencyMigration")
        let url = directory.appendingPathComponent("ledger.sqlite")
        let queue = try DatabaseQueue(path: url.path)
        try Migrations.migrator.migrate(queue, upTo: "v6_app_language")
        try queue.write { db in
            try SeedData.seedIfNeeded(db)
            try db.execute(sql: """
                INSERT INTO transactions
                    (id, type, amount_minor, transaction_date, category_id, merchant, note,
                     created_at, updated_at, import_batch_id, source_record_id)
                VALUES ('legacy-tx', 'expense', 1234, '2026-03-01', 'cat-expense-snack',
                        NULL, NULL, '2026-03-01T00:00:00.000Z', '2026-03-01T00:00:00.000Z', NULL, NULL)
                """)
        }
        try queue.close()

        let manager = try DatabaseManager(url: url)
        let tx = try XCTUnwrap(try TransactionRepository(manager: manager).fetch(id: "legacy-tx")?.transaction)
        XCTAssertEqual(tx.amountMinor, 1234)
        XCTAssertEqual(tx.originalCurrency, "CNY")
        XCTAssertEqual(tx.baseCurrency, "CNY")
        XCTAssertEqual(tx.baseAmountMinor, 1234)
        XCTAssertEqual(tx.exchangeRate, "1")
        XCTAssertEqual(tx.rateSource, "legacy")
        XCTAssertEqual(tx.conversionStatus, "converted")
    }
}

@MainActor
final class ResetDisplayPreferencesV13Tests: XCTestCase {
    func testResetOnlyDisplayPreferencesPreservesBusinessDataAndCurrency() throws {
        let directory = try TestSupport.makeTemporaryDirectory(prefix: "PLV13Reset")
        let manager = try DatabaseManager(url: directory.appendingPathComponent("ledger.sqlite"))
        let model = AppModel(manager: manager)
        var settings = try model.settings.fetch()
        settings.appearance = AppearanceMode.dark.rawValue
        settings.language = AppLanguage.english.rawValue
        settings.defaultType = .income
        settings.metricsConfig = ManageMetric.encode([.income, .tags])
        settings.currency = "USD"
        _ = try model.settings.update(settings)
        model.dataDidChange()
        let transaction = try TestSupport.addTransaction(manager: manager, amount: 500,
                                                         date: "2026-03-01",
                                                         categoryId: "cat-expense-metro")
        let favoritesBefore = try model.categories.fetchFavoriteCategories()
        let categoriesBefore = try model.categories.fetchAll()
        let iconsBefore = model.categoryIcons.directory

        HomeTimeRangePreference.save(TimeRangeSelection(kind: .year, anchor: .today()))
        try model.resetDisplayPreferences()

        let reset = try model.settings.fetch()
        XCTAssertEqual(reset.currency, "USD", "Base currency is a business setting, not a display default")
        XCTAssertEqual(reset.appearance, AppearanceMode.system.rawValue)
        XCTAssertEqual(reset.defaultType, .expense)
        XCTAssertEqual(reset.metricsConfig, settings.metricsConfig, "Preserve legacy settings without a community editor")
        XCTAssertEqual(AppLanguage.normalize(reset.language), .system)
        XCTAssertEqual(reset.backupReminderDays, 30)
        XCTAssertEqual(HomeTimeRangePreference.load().kind, .month)
        XCTAssertEqual(CurrencyDisplay.baseCurrency, "USD")
        XCTAssertEqual(try model.transactions.totalCount(), 1)
        XCTAssertEqual(try model.transactions.fetch(id: transaction.id)?.transaction.id, transaction.id)
        XCTAssertEqual(try model.categories.fetchFavoriteCategories(), favoritesBefore)
        XCTAssertEqual(try model.categories.fetchAll(), categoriesBefore)
        XCTAssertEqual(model.categoryIcons.directory, iconsBefore)
        XCTAssertEqual(model.preferencesResetVersion, 1)
    }
}
