import Foundation
import Observation

/// Visual tone of the transient bottom confirmation. The view maps this to a
/// symbol and tint; the model only records intent.
enum ToastStyle: Equatable {
    case success
    case info
    case warning
    case failure
}

/// Stable keys for success confirmations that should only be shown once.
///
/// These are deliberately separate from error, warning and clipboard feedback,
/// which must remain visible every time. Persisting the key by action type
/// (rather than by localized message) keeps the behaviour stable across
/// languages and dynamic amounts such as “已记录 25.50”.
enum ToastOnceKey: String, CaseIterable {
    case savedTransaction
    case updatedTransaction
    case deletedTransaction
    case createdCategory
    case updatedCategory
    case deletedCategory
    case enabledCategory
    case disabledCategory
    case createdTag
    case updatedTag
    case deletedTag
    case updatedFavorites
    case enabledAppLock
    case disabledAppLock
    case resetDisplayPreferences
    case exportedFullBackup
    case exportedScopedBackup
    case exportedCSV
    case exportedSafetyCopy
    case restoredBackup
    case mergedBackup
    case deletedSafetyCopy
    case autoBackupCompleted
}

@MainActor
@Observable
final class AppModel {
    let manager: DatabaseManager
    let transactions: TransactionRepository
    let categories: CategoryRepository
    let tags: TagRepository
    let merchants: MerchantPresetRepository
    let categoryIcons: CategoryIconStore
    let settings: SettingsRepository
    let analytics: AnalyticsRepository
    let exchangeRates: ExchangeRateRepository
    let currencyMigration: CurrencyMigrationService
    let importer: ImportService
    let autoBackup: AutoBackupController
    let backupReminder: BackupReminderController
    let appLock: AppLockController
    let pro: ProStore
    /// The calendar clock for the monthly review. Injectable for date boundary
    /// tests; production uses the live device calendar.
    let reviewClock: FinancialReviewClock
    /// DEBUG UI-test only: when non-nil, Data Management opens this table in
    /// the import review sheet once so duplicate per-row controls can be tested
    /// without automating the system Files picker. Production builds pass nil.
    let uiTestImportReviewTable: TabularFile?

    /// Any mutation increments this value. Views observe it in `.task(id:)` and
    /// re-query the single SQLite source of truth.
    private(set) var dataVersion = 0
    private(set) var appSettings: AppSettingsRecord
    var bootError: String?
    var toastMessage: String?
    var toastStyle: ToastStyle = .info
    var toastToken = UUID()
    /// Set after a successful entry save so 明细 can explain when its current
    /// filter/range intentionally hides the new bill. Never changes filters.
    var pendingCreatedTransactionId: String?
    /// Incremented only by explicit display-preference reset. Tells 明细 to
    /// reload its otherwise-independent grouping/range presentation state.
    private(set) var preferencesResetVersion = 0

    /// One-time toast bookkeeping is device-local UI state, like the time
    /// range preference. It is intentionally absent from backups.
    @ObservationIgnored private static let toastOnceStorageKey = "ledger.toast.once.v1"
    @ObservationIgnored private let preferencesDefaults: UserDefaults
    @ObservationIgnored private var shownToastKeys: Set<String>

    init(manager: DatabaseManager, preferencesDefaults: UserDefaults = .standard,
         autoBackupLocalDirectory: URL? = nil,
         appLockAuthenticator: DeviceAuthenticating = LocalDeviceAuthenticator(),
         proStore: ProStore? = nil,
         uiTestImportReviewTable: TabularFile? = nil,
         reviewClock: FinancialReviewClock = .live) {
        self.manager = manager
        self.uiTestImportReviewTable = uiTestImportReviewTable
        self.reviewClock = reviewClock
        self.preferencesDefaults = preferencesDefaults
        self.shownToastKeys = Set(preferencesDefaults.stringArray(forKey: Self.toastOnceStorageKey) ?? [])
#if DEBUG
        FinancialReviewTimingRecorder.handleLaunchArguments()
#endif
        let proStore = proStore ?? ProStore()
        self.pro = proStore
        let reminder = BackupReminderController(defaults: preferencesDefaults)
        self.backupReminder = reminder
        let settingsRepository = SettingsRepository(manager: manager)
        self.transactions = TransactionRepository(manager: manager)
        self.categories = CategoryRepository(manager: manager)
        self.tags = TagRepository(manager: manager)
        self.merchants = MerchantPresetRepository(manager: manager)
        self.categoryIcons = CategoryIconStore(manager: manager)
        self.settings = settingsRepository
        self.analytics = AnalyticsRepository(manager: manager)
        self.exchangeRates = ExchangeRateRepository(manager: manager)
        self.currencyMigration = CurrencyMigrationService(manager: manager)
        self.importer = ImportService(manager: manager)
        self.autoBackup = AutoBackupController(
            manager: manager, defaults: preferencesDefaults,
            localDirectory: autoBackupLocalDirectory,
            isFeatureAllowed: {
                FeatureAccessPolicy.current.allows(.automaticBackup, isPro: proStore.isPro)
            },
            onExternalBackupSucceeded: {
                reminder.recordIndependentBackup(.externalFolderSnapshot)
            }
        )
        self.appLock = AppLockController(defaults: preferencesDefaults,
                                         authenticator: appLockAuthenticator)
        self.appSettings = (try? settingsRepository.fetch())
            ?? AppSettingsRecord(id: 1, currency: "CNY", appearance: "system",
                                 defaultType: .expense, backupReminderDays: 30,
                                 createdAt: LedgerDateFormat.now(), updatedAt: LedgerDateFormat.now())
        L10n.locale = AppLanguage.resolvedLocale(stored: self.appSettings.language, regionIdentifier: Locale.current.region?.identifier)
        CurrencyDisplay.baseCurrency = CurrencyCatalog.normalizedCode(self.appSettings.currency)
    }

    var appearance: AppearanceMode {
        AppearanceMode(rawValue: appSettings.appearance) ?? .system
    }

    var language: AppLanguage {
        AppLanguage.normalize(appSettings.language)
    }

    /// SwiftUI consumes this through the environment; it drives localized Text
    /// and locale-aware format styles. Stored separately from the currency and
    /// the device region.
    var locale: Locale {
        AppLanguage.resolvedLocale(stored: appSettings.language,
                                   regionIdentifier: Locale.current.region?.identifier)
    }

    /// Updates only the backup-reminder period. Unlike dataDidChange this does
    /// not count as a ledger data change and does not trigger a new auto backup.
    func updateBackupReminderDays(_ days: Int) throws {
        guard BackupReminderController.intervalOptions.contains(days) else { return }
        var updated = try settings.fetch()
        updated.backupReminderDays = days
        let saved = try settings.update(updated)
        appSettings = saved
        backupReminder.clearSnooze()
    }

    func dataDidChange() {
        dataVersion &+= 1
        if let updated = try? settings.fetch() {
            appSettings = updated
            L10n.locale = AppLanguage.resolvedLocale(stored: updated.language, regionIdentifier: Locale.current.region?.identifier)
            CurrencyDisplay.baseCurrency = CurrencyCatalog.normalizedCode(updated.currency)
        }
        autoBackup.noteDataChanged()
    }

    /// Resets ONLY ordinary presentation preferences. Ledger data, custom
    /// categories/icons/tags/merchants/favorites, base currency, rates and all
    /// currency snapshots are deliberately untouched.
    func resetDisplayPreferences() throws {
        var updated = try settings.fetch()
        updated.appearance = AppearanceMode.system.rawValue
        updated.defaultType = .expense
        updated.backupReminderDays = 30
        updated.language = AppLanguage.system.rawValue
        updated.metricsConfig = nil
        // updated.currency is intentionally preserved.
        _ = try settings.update(updated)
        HomeTimeRangePreference.reset()
        EntryCurrencyPreference.reset()
        preferencesResetVersion &+= 1
        dataDidChange()
    }

    /// Shows a transient message. Errors, warnings, filter explanations and
    /// clipboard confirmations use this entry point so they stay repeatable.
    func showToast(_ message: String, style: ToastStyle = .info) {
        toastMessage = L10n.localized(message)
        toastStyle = style
        toastToken = UUID()
    }

    /// Shows a success confirmation only the first time this action type
    /// completes on this device. Later successes still update the ledger and
    /// all visible state, just without a toast.
    func showSuccessToast(_ message: String, once key: ToastOnceKey) {
        guard shownToastKeys.insert(key.rawValue).inserted else { return }
        preferencesDefaults.set(shownToastKeys.sorted(), forKey: Self.toastOnceStorageKey)
        showToast(message, style: .success)
    }

    enum LaunchMode {
        case production
        case uiTest(reset: Bool, seedDemo: Bool, seedEmpty: Bool, seedPerformance: Bool)
    }

    static func makeForLaunch() -> AppModel {
#if DEBUG
        let defaults = UserDefaults.standard
        let uiTesting = defaults.bool(forKey: "uiTesting")
        let reset = defaults.bool(forKey: "resetStore")
        let seedDemo = defaults.bool(forKey: "seedDemo")
        let seedEmpty = defaults.bool(forKey: "seedEmpty")
        let seedPerformance = defaults.bool(forKey: "seedPerformance")
        let seedSafetyBackup = defaults.bool(forKey: "seedSafetyBackup")
        let seedImportReview = defaults.bool(forKey: "seedImportReview")
        let proUnlocked = defaults.bool(forKey: "proUnlocked")
        if uiTesting {
            return makeUITestModel(reset: reset, seedDemo: seedDemo, seedEmpty: seedEmpty,
                                   seedPerformance: seedPerformance, proUnlocked: proUnlocked,
                                   seedSafetyBackup: seedSafetyBackup,
                                   seedImportReview: seedImportReview)
        }
#endif
        do {
            let url = try DatabaseManager.defaultDatabaseURL()
            let manager = try DatabaseManager(url: url)
            return AppModel(manager: manager)
        } catch {
            let memory = try! DatabaseManager(inMemory: true)
            let model = AppModel(manager: memory)
            model.bootError = "无法打开账本数据。原始数据文件未被修改。请关闭并重新打开 App；如仍失败，请先保留设备数据并联络开发者。\n\n\(error.localizedDescription)"
            return model
        }
    }

#if DEBUG
    /// UI tests cannot interact with the system biometric sheet. This test
    /// authenticator reports success after a short delay so the lock screen is
    /// observable before the view transitions away.
    private final class UITestingDeviceAuthenticator: DeviceAuthenticating {
        func canAuthenticate() -> Bool { true }
        func authenticate(reason: String) async throws -> Bool {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            return true
        }
    }

    private static func makeUITestModel(reset: Bool, seedDemo: Bool, seedEmpty: Bool,
                                        seedPerformance: Bool, proUnlocked: Bool,
                                        seedSafetyBackup: Bool = false,
                                        seedImportReview: Bool = false) -> AppModel {
        do {
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("PersonalLedgerUITest", isDirectory: true)
            if reset {
                try? FileManager.default.removeItem(at: directory)
            }
            if reset {
                HomeTimeRangePreference.reset()
                EntryCurrencyPreference.reset()
            }
            // Keep automatic-backup settings and app-lock state out of the
            // real app preferences when running UI tests. A relaunch with
            // reset=false still sees the same test suite (useful for state).
            let suiteName = "com.personalledger.ios.uitestPreferences"
            let testDefaults = UserDefaults(suiteName: suiteName) ?? .standard
            if reset { testDefaults.removePersistentDomain(forName: suiteName) }
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent("ledger.sqlite")
            let manager = try DatabaseManager(url: url)
            if seedDemo { try DemoDataSeeder.seedIfEmpty(manager: manager) }
            if seedPerformance { try PerformanceFixtureSeeder.seedIfNeeded(manager: manager) }
            if seedEmpty {
                try manager.write { db in
                    try db.execute(sql: "DELETE FROM transaction_tags")
                    try db.execute(sql: "DELETE FROM transactions")
                }
            }
            // P4.1.2 deterministic review scenarios are DEBUG-only and are
            // applied after all generic seed flags so they fully own the
            // fixture contents for a review UI test launch.
            try FinancialReviewUISeed.seedIfRequested(manager: manager)
            if seedSafetyBackup {
                // Test-only fixture for the safety-copy browser UI. Still goes
                // through the same writer used by restore/import.
                _ = try BackupService.writeSafetyBackup(manager: manager)
            }
            var importReviewTable: TabularFile?
            if seedImportReview {
                importReviewTable = try P26ImportReviewFixture.install(manager: manager)
            }
            return AppModel(manager: manager, preferencesDefaults: testDefaults,
                            autoBackupLocalDirectory: directory.appendingPathComponent("AutoBackups", isDirectory: true),
                            appLockAuthenticator: UITestingDeviceAuthenticator(),
                            proStore: ProStore(entitlementOverride: proUnlocked),
                            uiTestImportReviewTable: importReviewTable)
        } catch {
            let memory = try! DatabaseManager(inMemory: true)
            let model = AppModel(manager: memory)
            model.bootError = "UI 测试数据库初始化失败：\(error.localizedDescription)"
            return model
        }
    }
#endif
}
