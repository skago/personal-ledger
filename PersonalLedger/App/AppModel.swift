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
    case deletedSafetyCopy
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

    /// `dataVersion`-stamped warm snapshot cache. `cachedManageOverviewEntry`
    /// stays observable so `ManageHomeView` renders real headline counts on
    /// Frame 0 as soon as pre-warming finishes without waiting for `.onAppear`.
    private var cachedManageOverviewEntry: (version: Int, snapshot: ManageCounts)?
    @ObservationIgnored private var cachedCategoryListEntry: (version: Int, snapshot: CategoryListSnapshot)?
    @ObservationIgnored private var cachedAnalyticsBootstrapEntry: (version: Int, range: TimeRangeSelection, granularity: TrendBucketGranularity, snapshot: AnalyticsBootstrapResult)?
    @ObservationIgnored private var didPrewarmSecondaryTabs = false

    init(manager: DatabaseManager, initialSettings: AppSettingsRecord? = nil, preferencesDefaults: UserDefaults = .standard,
         autoBackupLocalDirectory: URL? = nil,
         appLockAuthenticator: DeviceAuthenticating = LocalDeviceAuthenticator(),
         uiTestImportReviewTable: TabularFile? = nil) {
        self.manager = manager
        self.uiTestImportReviewTable = uiTestImportReviewTable
        self.preferencesDefaults = preferencesDefaults
        self.shownToastKeys = Set(preferencesDefaults.stringArray(forKey: Self.toastOnceStorageKey) ?? [])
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
            onExternalBackupSucceeded: {
                reminder.recordIndependentBackup(.externalFolderSnapshot)
            }
        )
        self.appLock = AppLockController(defaults: preferencesDefaults,
                                         authenticator: appLockAuthenticator)
        self.appSettings = initialSettings ?? (try? settingsRepository.fetch())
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

    func categoryDataDidChange() {
        CategoryDisplay.updateDisambiguation((try? categories.fetchAll()) ?? [])
        dataDidChange()
    }

    func dataDidChange() {
        let previousLocale = L10n.locale
        dataVersion &+= 1
        invalidateReadCache()
        if let updated = try? settings.fetch() {
            appSettings = updated
            L10n.locale = AppLanguage.resolvedLocale(stored: updated.language, regionIdentifier: Locale.current.region?.identifier)
            CurrencyDisplay.baseCurrency = CurrencyCatalog.normalizedCode(updated.currency)
        }
        if previousLocale != L10n.locale {
            CategoryDisplay.updateDisambiguation((try? categories.fetchAll()) ?? [])
        }
        autoBackup.noteDataChanged()
    }

    private func invalidateReadCache() {
        entryReferencesTask?.cancel()
        entryReferencesTask = nil
        cachedManageOverviewEntry = nil
        cachedCategoryListEntry = nil
        cachedAnalyticsBootstrapEntry = nil
    }

    // A warm-up and a tap share a single read. Invalidation removes the task
    // (including its completed value) and failed reads remain retryable.
    @ObservationIgnored private var entryReferencesTask: Task<EntryReferencesSnapshot, Error>?

    @ObservationIgnored private var entryReferencesDay: DateOnly?

    func entryReferences() async throws -> EntryReferencesSnapshot {
        let today = DateOnly.today()
        if entryReferencesDay == today, let existing = entryReferencesTask { return try await existing.value }
        let version = dataVersion
        entryReferencesDay = today
        let task = Task { [categories] in try await categories.fetchEntryReferencesAsync(asOf: today) }
        entryReferencesTask = task
        do {
            return try await task.value
        } catch {
            if dataVersion == version, entryReferencesDay == today { entryReferencesTask = nil }
            throw error
        }
    }

    func cachedManageOverview() -> ManageCounts? {
        guard let entry = cachedManageOverviewEntry, entry.version == dataVersion else { return nil }
        return entry.snapshot
    }

    func storeManageOverview(_ snapshot: ManageCounts, forVersion version: Int) {
        guard version == dataVersion else { return }
        cachedManageOverviewEntry = (version, snapshot)
    }

    func cachedCategoryListSnapshot() -> CategoryListSnapshot? {
        guard let entry = cachedCategoryListEntry, entry.version == dataVersion else { return nil }
        return entry.snapshot
    }

    func storeCategoryListSnapshot(_ snapshot: CategoryListSnapshot, forVersion version: Int) {
        guard version == dataVersion else { return }
        cachedCategoryListEntry = (version, snapshot)
    }

    func cachedAnalyticsBootstrap(range: TimeRangeSelection,
                                  granularity: TrendBucketGranularity) -> AnalyticsBootstrapResult? {
        guard let entry = cachedAnalyticsBootstrapEntry,
              entry.version == dataVersion,
              entry.range == range,
              entry.granularity == granularity else { return nil }
        return entry.snapshot
    }

    func storeAnalyticsBootstrap(_ snapshot: AnalyticsBootstrapResult,
                                 range: TimeRangeSelection,
                                 granularity: TrendBucketGranularity,
                                 forVersion version: Int) {
        guard version == dataVersion else { return }
        cachedAnalyticsBootstrapEntry = (version, range, granularity, snapshot)
    }

    /// Quietly pre-warms secondary tab and category snapshots off the main
    /// thread so first-time taps on Me, Charts, and Category Management paint
    /// real data on Frame 1. The tiny Me overview (<2 ms SQLite aggregate) runs
    /// immediately; heavier Category / Analytics snapshots wait 280 ms so they
    /// never compete with Ledger Home's initial frame.
    func prewarmSecondaryTabsIfNeeded() async {
        guard !didPrewarmSecondaryTabs, bootError == nil else { return }
        didPrewarmSecondaryTabs = true
        // Let the first ledger query enter the serial database queue first.
        try? await Task.sleep(for: .milliseconds(100))
        guard !Task.isCancelled, bootError == nil else { return }
        _ = try? await entryReferences()
        let initialVersion = dataVersion
        if cachedManageOverview() == nil,
           let overview = try? await analytics.fetchManageCountsAsync() {
            storeManageOverview(overview, forVersion: initialVersion)
        }
        try? await Task.sleep(nanoseconds: 280_000_000)
        guard !Task.isCancelled else { return }
        let version = dataVersion
        if cachedManageOverview() == nil,
           let overview = try? await analytics.fetchManageCountsAsync() {
            storeManageOverview(overview, forVersion: version)
        }
        guard !Task.isCancelled, dataVersion == version else { return }
        if cachedCategoryListSnapshot() == nil,
           let categoriesSnapshot = try? await categories.fetchCategoryListSnapshotAsync() {
            storeCategoryListSnapshot(categoriesSnapshot, forVersion: version)
        }
        guard !Task.isCancelled, dataVersion == version else { return }
        let defaultRange = TimeRangeSelection(kind: .month, anchor: .today())
        let defaultGranularity: TrendBucketGranularity = .week
        if cachedAnalyticsBootstrap(range: defaultRange, granularity: defaultGranularity) == nil,
           let bootstrap = try? await analytics.bootstrapAsync(
               range: defaultRange,
               granularity: defaultGranularity,
               detailSort: .dateDesc,
               includeOverviewDetails: false
           ) {
            storeAnalyticsBootstrap(
                bootstrap,
                range: defaultRange,
                granularity: defaultGranularity,
                forVersion: version
            )
        }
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

    // Transfer the freshly opened connection to the UI only after migration,
    // seed checks and the first settings read have completed.
    @concurrent
    private static func openLedger() async throws -> sending (DatabaseManager, AppSettingsRecord) {
        let manager = try DatabaseManager(url: DatabaseManager.defaultDatabaseURL())
        return (manager, try SettingsRepository(manager: manager).fetch())
    }

    static func makeForLaunch() async -> AppModel {
#if DEBUG
        let defaults = UserDefaults.standard
        let uiTesting = defaults.bool(forKey: "uiTesting")
        let reset = defaults.bool(forKey: "resetStore")
        let seedDemo = defaults.bool(forKey: "seedDemo")
        let seedEmpty = defaults.bool(forKey: "seedEmpty")
        let seedPerformance = defaults.bool(forKey: "seedPerformance")
        let seedSafetyBackup = defaults.bool(forKey: "seedSafetyBackup")
        let seedImportReview = defaults.bool(forKey: "seedImportReview")
        if uiTesting {
            let model = makeUITestModel(reset: reset, seedDemo: seedDemo, seedEmpty: seedEmpty,
                                   seedPerformance: seedPerformance,
                                   seedSafetyBackup: seedSafetyBackup,
                                   seedImportReview: seedImportReview)
            CategoryDisplay.updateDisambiguation((try? await model.categories.fetchAllAsync()) ?? [])
            return model
        }
#endif
        do {
            let (manager, settings) = try await openLedger()
            let model = AppModel(manager: manager, initialSettings: settings)
            CategoryDisplay.updateDisambiguation((try? await model.categories.fetchAllAsync()) ?? [])
            return model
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
                                        seedPerformance: Bool,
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
            let suiteName = "org.example.ledger.community.uitestPreferences"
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
