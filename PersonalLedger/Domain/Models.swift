import Foundation
import GRDB

enum TransactionType: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case expense
    case income

    var id: String { rawValue }
    var title: String { self == .expense ? L10n.localized("支出") : L10n.localized("收入") }
    var sign: String { self == .expense ? "-" : "+" }
    var opposite: TransactionType { self == .expense ? .income : .expense }
}

struct LedgerTransaction: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable, Sendable {
    static let databaseTableName = "transactions"

    var id: String
    var type: TransactionType
    var amountMinor: Int64
    var transactionDate: String
    var categoryId: String
    var merchant: String?
    var note: String?
    var createdAt: String
    var updatedAt: String
    var importBatchId: String?
    var sourceRecordId: String?
    /// Schema v7 multi-currency snapshot. amount_minor is always the original
    /// amount in original_currency's minor units. base_amount_minor is the
    /// deliberately converted amount in base_currency; nil + conversionStatus
    /// "unconverted" means saved but intentionally excluded from aggregates.
    var originalCurrency: String? = nil
    var baseCurrency: String? = nil
    var baseAmountMinor: Int64? = nil
    var exchangeRate: String? = nil
    var rateSource: String? = nil
    var rateRecordedAt: String? = nil
    var conversionStatus: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, type, merchant, note
        case amountMinor = "amount_minor"
        case transactionDate = "transaction_date"
        case categoryId = "category_id"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case importBatchId = "import_batch_id"
        case sourceRecordId = "source_record_id"
        case originalCurrency = "original_currency"
        case baseCurrency = "base_currency"
        case baseAmountMinor = "base_amount_minor"
        case exchangeRate = "exchange_rate"
        case rateSource = "rate_source"
        case rateRecordedAt = "rate_recorded_at"
        case conversionStatus = "conversion_status"
    }
}

struct CategoryRecord: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable, Sendable {
    static let databaseTableName = "categories"

    var id: String
    var name: String
    var type: TransactionType
    var parentId: String?
    var icon: String
    var color: String
    var sortOrder: Int
    var isActive: Bool
    var isSystem: Bool
    var createdAt: String
    var updatedAt: String
    /// File name inside the local CategoryIcons directory. nil means the SF
    /// Symbol in `icon` is shown. Only a relative filename is ever stored.
    var customIcon: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, name, type, icon, color
        case parentId = "parent_id"
        case sortOrder = "sort_order"
        case isActive = "is_active"
        case isSystem = "is_system"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case customIcon = "custom_icon"
    }
}

extension CategoryRecord {
    /// Categories shipped by the initial seed use stable `cat-` identifiers;
    /// user-created categories use UUIDs. This is presentation metadata only,
    /// so it does not need a database migration or a backup field.
    var isBuiltInCategory: Bool {
        id.hasPrefix("cat-expense-") || id.hasPrefix("cat-income-") || isSystem
    }
}

struct TagRecord: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable, Sendable {
    static let databaseTableName = "tags"

    var id: String
    var name: String
    var color: String
    var sortOrder: Int
    var createdAt: String
    var updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, name, color
        case sortOrder = "sort_order"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

struct TransactionTagRecord: Codable, FetchableRecord, PersistableRecord, Hashable {
    static let databaseTableName = "transaction_tags"

    var transactionId: String
    var tagId: String

    enum CodingKeys: String, CodingKey {
        case transactionId = "transaction_id"
        case tagId = "tag_id"
    }
}

/// User-ordered quick-pick categories shown at the top of the entry category
/// chooser. The number of persisted rows is kept between 3 and 5 by the editor.
struct FavoriteCategoryRecord: Codable, FetchableRecord, PersistableRecord, Hashable {
    static let databaseTableName = "favorite_categories"

    var categoryId: String
    var sortOrder: Int
    var createdAt: String

    enum CodingKeys: String, CodingKey {
        case categoryId = "category_id"
        case sortOrder = "sort_order"
        case createdAt = "created_at"
    }
}

struct MerchantPresetRecord: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable {
    static let databaseTableName = "merchant_presets"

    var id: String
    var name: String
    var sortOrder: Int
    var createdAt: String
    var updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, name
        case sortOrder = "sort_order"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

/// Optional user-saved quick-entry templates. A template only pre-fills the
/// form; applying one never inserts a transaction by itself.
struct TemplateRecord: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable {
    static let databaseTableName = "templates"

    var id: String
    var name: String
    var type: TransactionType
    var amountMinor: Int64?
    var categoryId: String?
    var defaultNote: String?
    var sortOrder: Int
    var isActive: Bool
    var createdAt: String
    var updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, name, type
        case amountMinor = "amount_minor"
        case categoryId = "category_id"
        case defaultNote = "default_note"
        case sortOrder = "sort_order"
        case isActive = "is_active"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

struct TemplateTagRecord: Codable, FetchableRecord, PersistableRecord, Hashable {
    static let databaseTableName = "template_tags"

    var templateId: String
    var tagId: String

    enum CodingKeys: String, CodingKey {
        case templateId = "template_id"
        case tagId = "tag_id"
    }
}

struct TemplateDetails: Identifiable, Hashable {
    var template: TemplateRecord
    var category: CategoryRecord?
    var tags: [TagRecord]

    var id: String { template.id }
}

struct TemplateDraft: Equatable {
    var name: String = ""
    var type: TransactionType = .expense
    var amountMinor: Int64?
    var categoryId: String?
    var defaultNote: String = ""
    var tagIds: Set<String> = []
    var isActive: Bool = true
}

struct AppSettingsRecord: Codable, FetchableRecord, PersistableRecord, Hashable {
    static let databaseTableName = "app_settings"

    var id: Int
    var currency: String
    var appearance: String
    var defaultType: TransactionType
    var backupReminderDays: Int
    var createdAt: String
    var updatedAt: String
    /// JSON array of ManageMetric raw values in presentation order (schema v5).
    /// nil means an older settings row and falls back to the first four legacy
    /// metrics; "[]" is a deliberate empty selection.
    var metricsConfig: String? = nil
    /// AppLanguage raw value (schema v6). nil is "follow system" for old rows
    /// and backups. It is intentionally independent of the currency.
    var language: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, currency, appearance
        case defaultType = "default_type"
        case backupReminderDays = "backup_reminder_days"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case metricsConfig = "metrics_config"
        case language
    }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: L10n.localized("跟随系统")
        case .light: L10n.localized("浅色")
        case .dark: L10n.localized("深色")
        }
    }
}

struct ImportBatchRecord: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable {
    static let databaseTableName = "import_batches"

    var id: String
    var source: String
    var fileName: String
    var importedAt: String
    var totalCount: Int
    var importedCount: Int
    var skippedDuplicateCount: Int
    var errorCount: Int
    var resultSummary: String?

    enum CodingKeys: String, CodingKey {
        case id, source
        case fileName = "file_name"
        case importedAt = "imported_at"
        case totalCount = "total_count"
        case importedCount = "imported_count"
        case skippedDuplicateCount = "skipped_duplicate_count"
        case errorCount = "error_count"
        case resultSummary = "result_summary"
    }
}

/// A validated transaction waiting to be inserted or updated. Keeping draft values
/// separate from the persistence record prevents callers from accidentally changing
/// immutable provenance fields.
struct TransactionDraft: Equatable {
    var type: TransactionType = .expense
    var amountMinor: Int64 = 0
    var transactionDate: String = DateOnly.today().string
    var categoryId: String?
    var tagIds: Set<String> = []
    var merchant: String = ""
    var note: String = ""
    /// Empty means "use current base currency" (existing callers).
    var originalCurrency: String = ""
    /// User-entered Decimal string: 1 original currency = exchangeRate base.
    var exchangeRate: String? = nil

    init() {}

    init(type: TransactionType, amountMinor: Int64, transactionDate: String,
         categoryId: String?, tagIds: Set<String>, merchant: String, note: String,
         originalCurrency: String = "", exchangeRate: String? = nil) {
        self.type = type
        self.amountMinor = amountMinor
        self.transactionDate = transactionDate
        self.categoryId = categoryId
        self.tagIds = tagIds
        self.merchant = merchant
        self.note = note
        self.originalCurrency = originalCurrency
        self.exchangeRate = exchangeRate
    }

    init(transaction: LedgerTransaction, tagIds: Set<String>) {
        self.type = transaction.type
        self.amountMinor = transaction.amountMinor
        self.transactionDate = transaction.transactionDate
        self.categoryId = transaction.categoryId
        self.tagIds = tagIds
        self.merchant = transaction.merchant ?? ""
        self.note = transaction.note ?? ""
        self.originalCurrency = transaction.effectiveOriginalCurrency
        self.exchangeRate = transaction.exchangeRate
    }

    var hasMeaningfulContent: Bool {
        amountMinor > 0 || categoryId != nil || !tagIds.isEmpty ||
        !merchant.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

struct TransactionDetails: Identifiable, Hashable, Sendable {
    var transaction: LedgerTransaction
    var category: CategoryRecord
    var parentCategoryName: String?
    var tags: [TagRecord]

    var id: String { transaction.id }
}

struct CategoryDraft: Equatable {
    var name: String = ""
    var type: TransactionType = .expense
    var parentId: String?
    var icon: String = "tag.fill"
    var color: String = "#5D8AA8"
    var isActive: Bool = true
    var customIcon: String? = nil
}

struct CategoryBreakdown: Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var icon: String
    var color: String
    var customIcon: String? = nil
    var amountMinor: Int64
    var count: Int
    var share: Double
    var children: [CategoryBreakdown]
}

struct TrendBucket: Identifiable, Hashable, Sendable {
    var id: String
    var label: String
    var startDate: String
    var endDate: String
    var incomeMinor: Int64
    var expenseMinor: Int64
}

struct AnalyticsSnapshot: Equatable, Sendable {
    var incomeMinor: Int64
    var expenseMinor: Int64
    var transactionCount: Int
    var trend: [TrendBucket]
    var expenseCategories: [CategoryBreakdown]
    var incomeCategories: [CategoryBreakdown]
    /// Amounts that have no configured conversion; never included in the
    /// base-currency income/expense totals above.
    var unconverted: [UnconvertedCurrencyBucket] = []

    var netMinor: Int64 { incomeMinor - expenseMinor }
    static let empty = AnalyticsSnapshot(
        incomeMinor: 0, expenseMinor: 0, transactionCount: 0,
        trend: [], expenseCategories: [], incomeCategories: [], unconverted: []
    )
}

struct TagUsage: Identifiable, Hashable, Sendable {
    var tag: TagRecord
    var transactionCount: Int
    var id: String { tag.id }
}

enum LedgerDateFormat {
    private struct LocalFormatterKey: Hashable {
        let timeZoneIdentifier: String
        let format: String
    }

    private static let lock = NSLock()
    private static let fractionalISO: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    private static let standardISO: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()
    private static var localFormatters: [LocalFormatterKey: DateFormatter] = [:]

    static func now() -> String {
        lock.lock()
        defer { lock.unlock() }
        return fractionalISO.string(from: Date())
    }

    static func parseISO8601(_ raw: String) -> Date? {
        let trimmed = raw.trimmed
        guard !trimmed.isEmpty else { return nil }
        lock.lock()
        defer { lock.unlock() }
        if let date = fractionalISO.date(from: trimmed) {
            return date
        }
        return standardISO.date(from: trimmed)
    }

    private static func formatLocal(_ date: Date, format: String, timeZone: TimeZone) -> String {
        let key = LocalFormatterKey(timeZoneIdentifier: timeZone.identifier, format: format)
        lock.lock()
        defer { lock.unlock() }
        let formatter: DateFormatter
        if let existing = localFormatters[key] {
            formatter = existing
        } else {
            if localFormatters.count >= 32 {
                localFormatters.removeAll(keepingCapacity: true)
            }
            let created = DateFormatter()
            created.calendar = Calendar(identifier: .gregorian)
            created.locale = Locale(identifier: "en_US_POSIX")
            created.timeZone = timeZone
            created.dateFormat = format
            localFormatters[key] = created
            formatter = created
        }
        return formatter.string(from: date)
    }

    /// Formats a stored ISO-8601 timestamp as a local `yyyy-MM-dd` date string,
    /// falling back to a leading `yyyy-MM-dd` prefix for legacy/manual values.
    static func localDateString(from raw: String, timeZone: TimeZone = .current) -> String? {
        let trimmed = raw.trimmed
        guard !trimmed.isEmpty else { return nil }
        if let date = parseISO8601(trimmed) {
            return formatLocal(date, format: "yyyy-MM-dd", timeZone: timeZone)
        }
        if trimmed.count >= 10, DateOnly(string: String(trimmed.prefix(10))) != nil {
            return String(trimmed.prefix(10))
        }
        return nil
    }

    /// Formats a stored ISO-8601 timestamp as a local `yyyy-MM-dd HH:mm` string
    /// for detail/editor screens.
    static func localDateTimeString(from raw: String, timeZone: TimeZone = .current) -> String? {
        let trimmed = raw.trimmed
        guard !trimmed.isEmpty else { return nil }
        if let date = parseISO8601(trimmed) {
            return formatLocal(date, format: "yyyy-MM-dd HH:mm", timeZone: timeZone)
        }
        return localDateString(from: trimmed, timeZone: timeZone)
    }
}

extension CategoryRecord {
    func createdDateText(timeZone: TimeZone = .current) -> String? {
        LedgerDateFormat.localDateString(from: createdAt, timeZone: timeZone)
    }

    func createdDateTimeText(timeZone: TimeZone = .current) -> String? {
        LedgerDateFormat.localDateTimeString(from: createdAt, timeZone: timeZone)
    }
}
