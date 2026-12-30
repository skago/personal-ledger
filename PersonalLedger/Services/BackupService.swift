import Foundation
import GRDB

struct BackupCounts: Codable, Equatable {
    var transactions: Int
    var categories: Int
    var tags: Int
    var importBatches: Int
    /// v1.0/v3 backups include this count. v2 backups omitted it while the
    /// template feature was temporarily removed, so it remains optional.
    var templates: Int? = nil
    /// Present in schema v2 backups. Optional so backups written by v1.0
    /// (which had a templates count instead) still decode.
    var favoriteCategories: Int? = nil
    var merchantPresets: Int? = nil
}

/// Versioned, self-contained JSON backup. Amounts remain integer minor units and
/// dates remain YYYY-MM-DD strings; no timezone or floating-point conversion is
/// applied when writing or reading this DTO.
struct LedgerBackup: Codable {
    var formatVersion: Int
    var appVersion: String
    var schemaVersion: Int
    var backupCreatedAt: String
    var currency: String
    var counts: BackupCounts
    var appSettings: AppSettingsRecord
    var categories: [CategoryRecord]
    var tags: [TagRecord]
    var transactions: [LedgerTransaction]
    var transactionTags: [TransactionTagRecord]
    var importBatches: [ImportBatchRecord]
    /// Omitted by v1.0 backups; optional for forward-only decoding.
    var favoriteCategories: [FavoriteCategoryRecord]? = []
    var merchantPresets: [MerchantPresetRecord]? = []
    /// v1.0 legacy templates remain decodable; schema v2 backups have none.
    var templates: [TemplateRecord]? = nil
    var templateTags: [TemplateTagRecord]? = nil
    /// schema v4: base64-encoded local JPEG data keyed by the filename stored
    /// in categories.custom_icon. Optional for v1–v3 compatibility.
    var categoryIcons: [String: Data]? = nil
    /// schema v4: types whose favorite list (including explicit empty) has been
    /// customized. Older backups infer customization from non-empty favorites.
    var favoriteCustomizedTypes: [String]? = nil
    /// schema v7: all saved manual exchange-rate presets and immutable-ish
    /// snapshots replaced during base-currency migration/editing.
    var exchangeRates: [ExchangeRateRecord]? = nil
    var transactionRateHistory: [TransactionRateHistoryRecord]? = nil
    /// Present only on scoped backups (format_version 2). A nil value on a
    /// format_version 1 backup means the historical full-backup format.
    var exportScope: BackupExportScope? = nil

    enum CodingKeys: String, CodingKey {
        case formatVersion = "format_version"
        case appVersion = "app_version"
        case schemaVersion = "schema_version"
        case backupCreatedAt = "backup_created_at"
        case currency, counts
        case appSettings = "app_settings"
        case categories, tags, transactions
        case transactionTags = "transaction_tags"
        case importBatches = "import_batches"
        case favoriteCategories = "favorite_categories"
        case merchantPresets = "merchant_presets"
        case templates
        case templateTags = "template_tags"
        case categoryIcons = "category_icons"
        case favoriteCustomizedTypes = "favorite_customized_types"
        case exchangeRates = "exchange_rates"
        case transactionRateHistory = "transaction_rate_history"
        case exportScope = "export_scope"
    }

    var summaryText: String {
        let favorites = counts.favoriteCategories ?? favoriteCategories?.count ?? 0
        let merchants = counts.merchantPresets ?? merchantPresets?.count ?? 0
        return "\(counts.transactions) 笔账单、\(counts.categories) 个分类、\(counts.tags) 个标签、\(favorites) 个常用分类、\(merchants) 个常用商户"
    }
}

struct ImportValidationSummary: Equatable {
    var backup: LedgerBackup? // Equatable not synthesized for optional if LedgerBackup Equatable; we only compare basic
    var ok: Bool
    var message: String

    static func == (lhs: ImportValidationSummary, rhs: ImportValidationSummary) -> Bool {
        lhs.ok == rhs.ok && lhs.message == rhs.message
    }
}

struct RestoreResult: Equatable {
    var summary: String
    var safetyBackupURL: URL
}

enum BackupService {
    static let formatVersion = 1
    /// Scoped (filtered) exports use format 2 so older app versions refuse
    /// them instead of treating a subset as a complete replacement backup.
    static let scopedFormatVersion = 2

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }

    static func makeBackup(manager: DatabaseManager) throws -> LedgerBackup {
        var backup = try manager.read { db in
            let settings = try AppSettingsRecord.fetchOne(db, key: 1)
                ?? AppSettingsRecord(id: 1, currency: "CNY", appearance: "system",
                                     defaultType: .expense, backupReminderDays: 30,
                                     createdAt: LedgerDateFormat.now(), updatedAt: LedgerDateFormat.now())
            let categories = try CategoryRecord.fetchAll(
                db, sql: "SELECT * FROM categories ORDER BY type, parent_id IS NOT NULL, sort_order, name"
            )
            let tags = try TagRecord.fetchAll(db, sql: "SELECT * FROM tags ORDER BY sort_order, name")
            let transactions = try LedgerTransaction.fetchAll(
                db, sql: "SELECT * FROM transactions ORDER BY transaction_date, created_at, id"
            )
            let transactionTags = try TransactionTagRecord.fetchAll(
                db, sql: "SELECT * FROM transaction_tags ORDER BY transaction_id, tag_id"
            )
            let importBatches = try ImportBatchRecord.fetchAll(
                db, sql: "SELECT * FROM import_batches ORDER BY imported_at, id"
            )
            let favoriteCategories = try FavoriteCategoryRecord.fetchAll(
                db, sql: "SELECT * FROM favorite_categories ORDER BY sort_order, created_at"
            )
            let merchantPresets = try MerchantPresetRecord.fetchAll(
                db, sql: "SELECT * FROM merchant_presets ORDER BY sort_order, name"
            )
            let templates = try TemplateRecord.fetchAll(
                db, sql: "SELECT * FROM templates ORDER BY sort_order, name"
            )
            let templateTags = try TemplateTagRecord.fetchAll(
                db, sql: "SELECT * FROM template_tags ORDER BY template_id, tag_id"
            )
            let customized = try String.fetchAll(
                db, sql: """
                SELECT type FROM favorite_category_state WHERE is_customized = 1
                UNION
                SELECT c.type FROM favorite_categories f JOIN categories c ON c.id = f.category_id
                WHERE NOT EXISTS (SELECT 1 FROM favorite_category_state s WHERE s.type = c.type)
                ORDER BY type
                """
            )
            let exchangeRates = try ExchangeRateRecord.fetchAll(
                db, sql: "SELECT * FROM exchange_rates ORDER BY base_currency, currency"
            )
            let rateHistory = try TransactionRateHistoryRecord.fetchAll(
                db, sql: "SELECT * FROM transaction_rate_history ORDER BY archived_at, id"
            )
            let counts = BackupCounts(
                transactions: transactions.count, categories: categories.count,
                tags: tags.count, importBatches: importBatches.count,
                templates: templates.count,
                favoriteCategories: favoriteCategories.count,
                merchantPresets: merchantPresets.count
            )
            return LedgerBackup(
                formatVersion: formatVersion, appVersion: appVersion,
                schemaVersion: Migrations.currentSchemaVersion,
                backupCreatedAt: LedgerDateFormat.now(), currency: settings.currency,
                counts: counts, appSettings: settings, categories: categories, tags: tags,
                transactions: transactions, transactionTags: transactionTags,
                importBatches: importBatches, favoriteCategories: favoriteCategories,
                merchantPresets: merchantPresets, templates: templates,
                templateTags: templateTags, favoriteCustomizedTypes: customized,
                exchangeRates: exchangeRates, transactionRateHistory: rateHistory
            )
        }
        var icons: [String: Data] = [:]
        let store = CategoryIconStore(manager: manager)
        for index in backup.categories.indices {
            guard let filename = backup.categories[index].customIcon else { continue }
            if let data = store.data(for: filename) {
                icons[filename] = data
            } else {
                // Keep the backup valid even if an old icon file went missing:
                // the category falls back to its SF Symbol instead of a
                // dangling custom-icon filename.
                backup.categories[index].customIcon = nil
            }
        }
        backup.categoryIcons = icons
        return backup
    }

    static func encode(_ backup: LedgerBackup) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(backup)
    }

    static func decode(data: Data) throws -> LedgerBackup {
        let normalized = data.starts(with: [0xEF, 0xBB, 0xBF]) ? Data(data.dropFirst(3)) : data
        do {
            return try JSONDecoder().decode(LedgerBackup.self, from: normalized)
        } catch let error as DecodingError {
            throw LedgerError.file("备份文件结构无效：\(decodingDescription(error))")
        } catch {
            throw LedgerError.file("无法读取备份文件。")
        }
    }

    /// Validates versions, counts, references and domain invariants without
    /// touching the live database.
    static func validate(_ backup: LedgerBackup) throws {
        guard backup.formatVersion == formatVersion || backup.formatVersion == scopedFormatVersion else {
            if backup.formatVersion > scopedFormatVersion {
                throw LedgerError.file("这个备份来自更新版本（格式 \(backup.formatVersion)），当前版本不能强制恢复。请先升级 App。")
            }
            throw LedgerError.file("不支持的备份格式版本（\(backup.formatVersion)）。")
        }
        if backup.formatVersion == scopedFormatVersion {
            guard let scope = backup.exportScope else {
                throw LedgerError.file("范围备份缺少筛选范围信息，文件可能已损坏。")
            }
            if let problem = scope.validationProblem() {
                throw LedgerError.file("范围备份的筛选范围无效：\(problem)")
            }
            if let ids = scope.categoryIds {
                let known = Set(backup.categories.map(\.id))
                guard ids.allSatisfy(known.contains) else {
                    throw LedgerError.file("范围备份引用了不存在的分类筛选条件。")
                }
            }
            guard backup.categories.contains(where: { $0.id == SeedData.systemExpenseCategoryId && $0.isSystem }),
                  backup.categories.contains(where: { $0.id == SeedData.systemIncomeCategoryId && $0.isSystem }) else {
                throw LedgerError.file("范围备份缺少必需的系统分类。")
            }
        } else {
            guard backup.exportScope == nil else {
                throw LedgerError.file("完整备份不应包含范围信息。")
            }
        }
        guard backup.schemaVersion >= 1,
              backup.schemaVersion <= Migrations.currentSchemaVersion else {
            if backup.schemaVersion > Migrations.currentSchemaVersion {
                throw LedgerError.file("这份备份来自更新版本的社区记账，当前版本无法恢复。请先更新 App。")
            }
            throw LedgerError.file("不支持的账本数据版本（\(backup.schemaVersion)）。")
        }
        guard CurrencyCatalog.isValidCode(backup.currency),
              backup.currency == backup.appSettings.currency else {
            throw LedgerError.file("备份的基准货币无效，或与设置中的基准货币不一致。")
        }
        let favoriteRecords = backup.favoriteCategories ?? []
        let merchantRecords = backup.merchantPresets ?? []
        let templateRecords = backup.templates ?? []
        let templateTagRecords = backup.templateTags ?? []
        let baseCountsMatch = backup.counts.transactions == backup.transactions.count &&
            backup.counts.categories == backup.categories.count &&
            backup.counts.tags == backup.tags.count &&
            backup.counts.importBatches == backup.importBatches.count
        guard baseCountsMatch else {
            throw LedgerError.file("备份的数量校验不一致，文件可能已损坏。")
        }
        if backup.schemaVersion >= 2 {
            guard backup.counts.favoriteCategories == favoriteRecords.count,
                  backup.counts.merchantPresets == merchantRecords.count else {
                throw LedgerError.file("备份的常用配置数量校验不一致，文件可能已损坏。")
            }
        }
        if backup.schemaVersion >= 3 {
            guard backup.counts.templates == templateRecords.count else {
                throw LedgerError.file("备份的模板数量校验不一致，文件可能已损坏。")
            }
        } else if let templateCount = backup.counts.templates {
            guard templateCount == templateRecords.count else {
                throw LedgerError.file("备份的模板数量校验不一致，文件可能已损坏。")
            }
        }
        guard backup.appSettings.id == 1 else {
            throw LedgerError.file("备份缺少有效的用户设置。")
        }
        guard Set(backup.categories.map(\.id)).count == backup.categories.count else {
            throw LedgerError.file("备份中存在重复的分类 ID。")
        }
        guard Set(backup.tags.map(\.id)).count == backup.tags.count else {
            throw LedgerError.file("备份中存在重复的标签 ID。")
        }
        guard Set(backup.transactions.map(\.id)).count == backup.transactions.count else {
            throw LedgerError.file("备份中存在重复的账单 ID。")
        }
        let categoryById = Dictionary(uniqueKeysWithValues: backup.categories.map { ($0.id, $0) })
        let tagIds = Set(backup.tags.map(\.id))
        let transactionIds = Set(backup.transactions.map(\.id))
        let batchIds = Set(backup.importBatches.map(\.id))

        let expectedSystemTypes: [String: TransactionType] = [
            SeedData.systemExpenseCategoryId: .expense,
            SeedData.systemIncomeCategoryId: .income
        ]
        for (id, type) in expectedSystemTypes {
            guard let category = categoryById[id], category.isSystem, category.type == type else {
                throw LedgerError.file("备份缺少必需的系统分类。")
            }
        }
        for category in backup.categories {
            if let parentId = category.parentId {
                guard parentId != category.id,
                      let parent = categoryById[parentId],
                      parent.parentId == nil, parent.type == category.type else {
                    throw LedgerError.file("分类「\(category.displayName)」的层级或引用无效。")
                }
            }
        }
        let categoriesWithChildren = Set(backup.categories.compactMap(\.parentId))
        for transaction in backup.transactions {
            guard transaction.amountMinor > 0, transaction.amountMinor <= Money.maxMinor,
                  DateOnly(string: transaction.transactionDate) != nil,
                  let category = categoryById[transaction.categoryId],
                  category.type == transaction.type else {
                throw LedgerError.file("备份中存在金额、日期或分类无效的账单。")
            }
            guard !categoriesWithChildren.contains(category.id) else {
                throw LedgerError.file("备份中有账单直接引用了包含子分类的一级分类。")
            }
            if let batchId = transaction.importBatchId, !batchIds.contains(batchId) {
                throw LedgerError.file("备份中的账单引用了不存在的导入批次。")
            }
        }
        guard Set(backup.transactionTags.map { "\($0.transactionId)|\($0.tagId)" }).count == backup.transactionTags.count else {
            throw LedgerError.file("备份中存在重复的账单标签关系。")
        }
        for relation in backup.transactionTags {
            guard transactionIds.contains(relation.transactionId), tagIds.contains(relation.tagId) else {
                throw LedgerError.file("备份中的账单标签关系引用无效。")
            }
        }
        guard Set(favoriteRecords.map(\.categoryId)).count == favoriteRecords.count else {
            throw LedgerError.file("备份中存在重复的常用分类。")
        }
        let customizedTypes = backup.favoriteCustomizedTypes ?? []
        guard Set(customizedTypes).count == customizedTypes.count,
              customizedTypes.allSatisfy({ $0 == TransactionType.expense.rawValue || $0 == TransactionType.income.rawValue }) else {
            throw LedgerError.file("备份中的常用分类自定义标记无效。")
        }
        var favoriteCountsByType: [TransactionType: Int] = [:]
        for favorite in favoriteRecords {
            guard let category = categoryById[favorite.categoryId],
                  !categoriesWithChildren.contains(category.id), !category.isSystem else {
                throw LedgerError.file("备份中的常用分类引用无效。")
            }
            favoriteCountsByType[category.type, default: 0] += 1
        }
        guard (favoriteCountsByType[.expense] ?? 0) <= 5,
              (favoriteCountsByType[.income] ?? 0) <= 5 else {
            throw LedgerError.file("备份中的常用分类超过 5 个。")
        }
        guard Set(templateRecords.map(\.id)).count == templateRecords.count else {
            throw LedgerError.file("备份中存在重复的模板 ID。")
        }
        for template in templateRecords {
            guard !template.name.trimmed.isEmpty, template.name.count <= 30,
                  template.amountMinor == nil || (template.amountMinor! > 0 && template.amountMinor! <= Money.maxMinor) else {
                throw LedgerError.file("备份中存在名称或金额无效的模板。")
            }
            if let categoryId = template.categoryId {
                guard let category = categoryById[categoryId], category.type == template.type,
                      !categoriesWithChildren.contains(categoryId) else {
                    throw LedgerError.file("备份中的模板分类引用无效。")
                }
            }
        }
        guard Set(templateTagRecords.map { "\($0.templateId)|\($0.tagId)" }).count == templateTagRecords.count else {
            throw LedgerError.file("备份中存在重复的模板标签关系。")
        }
        let templateIds = Set(templateRecords.map(\.id))
        for relation in templateTagRecords {
            guard templateIds.contains(relation.templateId), tagIds.contains(relation.tagId) else {
                throw LedgerError.file("备份中的模板标签关系引用无效。")
            }
        }
        guard Set(merchantRecords.map(\.id)).count == merchantRecords.count else {
            throw LedgerError.file("备份中存在重复的常用商户 ID。")
        }
        let merchantNames = merchantRecords.map { $0.name.trimmed.lowercased() }
        guard Set(merchantNames).count == merchantNames.count,
              merchantNames.allSatisfy({ !$0.isEmpty && $0.count <= 30 }) else {
            throw LedgerError.file("备份中的常用商户名称无效或重复。")
        }
        let iconAssets = backup.categoryIcons ?? [:]
        for (filename, data) in iconAssets {
            guard CategoryIconStore.isSafeFilename(filename), !data.isEmpty else {
                throw LedgerError.file("备份中的分类图标资源无效。")
            }
        }
        if backup.schemaVersion >= 4 {
            for category in backup.categories {
                if let filename = category.customIcon {
                    guard CategoryIconStore.isSafeFilename(filename), iconAssets[filename] != nil else {
                        throw LedgerError.file("备份缺少分类「\(category.displayName)」的自定义图标资源。")
                    }
                }
            }
        } else if backup.categories.contains(where: { $0.customIcon != nil }) {
            throw LedgerError.file("旧版备份不应包含自定义图标引用。")
        }
        guard CurrencyCatalog.isValidCode(backup.appSettings.currency) else {
            throw LedgerError.file("备份设置中的基准货币无效。")
        }
        let rates = backup.exchangeRates ?? []
        let history = backup.transactionRateHistory ?? []
        guard Set(rates.map(\.id)).count == rates.count else {
            throw LedgerError.file("备份中存在重复的汇率记录 ID。")
        }
        let ratePairs = rates.map { "\($0.baseCurrency)|\($0.currency)" }
        guard Set(ratePairs).count == ratePairs.count else {
            throw LedgerError.file("备份中存在重复的货币对汇率。")
        }
        for rate in rates {
            guard CurrencyCatalog.isValidCode(rate.baseCurrency),
                  CurrencyCatalog.isValidCode(rate.currency),
                  rate.baseCurrency != rate.currency,
                  CurrencyMath.parseRate(rate.rate) != nil else {
                throw LedgerError.file("备份中存在无效的货币或汇率。")
            }
        }
        guard Set(history.map(\.id)).count == history.count else {
            throw LedgerError.file("备份中存在重复的汇率历史 ID。")
        }
        for record in history {
            guard transactionIds.contains(record.transactionId),
                  CurrencyCatalog.isValidCode(record.baseCurrency),
                  record.baseAmountMinor == nil || record.baseAmountMinor! >= 0,
                  record.exchangeRate == nil || CurrencyMath.parseRate(record.exchangeRate!) != nil else {
                throw LedgerError.file("备份中的交易汇率历史引用无效。")
            }
        }
    }

    static func validate(data: Data) throws -> LedgerBackup {
        let backup = try decode(data: data)
        try validate(backup)
        return backup
    }

    /// Serializes full restores in-process. The UI prevents double taps; this
    /// gate also protects callers using the service from other screens.
    static func restore(data: Data, manager: DatabaseManager) throws -> RestoreResult {
        try LocalDataOperationGate.run {
            try restoreWithoutGate(data: data, manager: manager)
        }
    }

    /// Writes a pre-restore safety JSON and then performs the atomic replacement.
    /// If anything fails before replacement, the original database is untouched.
    private static func restoreWithoutGate(data: Data, manager: DatabaseManager) throws -> RestoreResult {
        guard let databaseURL = manager.url else { throw DatabaseManagerError.fileDatabaseRequired }
        let backup = try validate(data: data)
        guard backup.formatVersion == formatVersion else {
            throw LedgerError.file("范围备份只能使用选择性合并恢复，不能完整替换当前账本。")
        }
        let safetyURL = try writeSafetyBackup(manager: manager)
        let workDirectory = databaseURL.deletingLastPathComponent()
            .appendingPathComponent("RestoreWork", isDirectory: true)
        try FileManager.default.createDirectory(at: workDirectory, withIntermediateDirectories: true)
        let tempURL = workDirectory.appendingPathComponent("restore-\(UUID().uuidString).sqlite")
        try? FileManager.default.removeItem(at: tempURL)
        do {
            var configuration = Configuration()
            configuration.prepareDatabase { db in
                try db.execute(sql: "PRAGMA foreign_keys = ON")
            }
            let queue = try DatabaseQueue(path: tempURL.path, configuration: configuration)
            try Migrations.migrator.migrate(queue)
            try queue.write { db in
                try insertBackup(backup, db: db)
                try verifyDatabaseMatchesBackup(backup, db: db)
            }
            let iconStore = CategoryIconStore(manager: manager)
            for (filename, data) in backup.categoryIcons ?? [:] {
                try iconStore.saveIconData(data, filename: filename)
            }
            try queue.close()
        } catch {
            try? FileManager.default.removeItem(at: tempURL)
            if let ledgerError = error as? LedgerError { throw ledgerError }
            throw LedgerError.file("无法构建恢复数据，原数据未改变：\(error.localizedDescription)")
        }

        try manager.suspendFileConnection()
        do {
            for suffix in ["-wal", "-shm", "-journal"] {
                try? FileManager.default.removeItem(atPath: databaseURL.path + suffix)
            }
            _ = try FileManager.default.replaceItemAt(databaseURL, withItemAt: tempURL)
            for suffix in ["-wal", "-shm", "-journal"] {
                try? FileManager.default.removeItem(atPath: databaseURL.path + suffix)
            }
            try manager.reopenAfterReplacement()
        } catch {
            try? manager.reopenFileConnection()
            try? FileManager.default.removeItem(at: tempURL)
            throw LedgerError.file("替换账本失败，已尝试保留原数据：\(error.localizedDescription)")
        }
        return RestoreResult(summary: backup.summaryText, safetyBackupURL: safetyURL)
    }

    static func writeSafetyBackup(manager: DatabaseManager) throws -> URL {
        guard let databaseURL = manager.url else { throw DatabaseManagerError.fileDatabaseRequired }
        let directory = databaseURL.deletingLastPathComponent()
            .appendingPathComponent("SafetyBackups", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        // Always add a unique suffix. This preserves the old prefix used by
        // SafetyBackupStore while making same-second collisions impossible.
        let name = "PersonalLedger_PreRestore_\(formatter.string(from: Date()))_\(UUID().uuidString.prefix(8)).json"
        let url = directory.appendingPathComponent(name)
        let current = try makeBackup(manager: manager)
        let data = try encode(current)
        try data.write(to: url, options: .atomic)
        return url
    }

    private static func insertBackup(_ backup: LedgerBackup, db: Database) throws {
        for batch in backup.importBatches { try batch.insert(db) }
        // Parent rows must exist before their children because of the FK.
        for category in backup.categories where category.parentId == nil { try category.insert(db) }
        for category in backup.categories where category.parentId != nil { try category.insert(db) }
        for tag in backup.tags { try tag.insert(db) }
        for favorite in backup.favoriteCategories ?? [] { try favorite.insert(db) }
        // An explicit mode list distinguishes smart pins from older manual-only backups.
        if backup.favoriteCustomizedTypes != nil {
            try db.execute(sql: """
                INSERT INTO favorite_category_state (type, is_customized)
                SELECT DISTINCT type, 0 FROM categories WHERE id IN (SELECT category_id FROM favorite_categories)
                """)
        }
        for type in backup.favoriteCustomizedTypes ?? [] {
            try db.execute(sql: "INSERT OR REPLACE INTO favorite_category_state (type, is_customized) VALUES (?, 1)",
                           arguments: [type])
        }
        for merchant in backup.merchantPresets ?? [] { try merchant.insert(db) }
        for template in backup.templates ?? [] { try template.insert(db) }
        for relation in backup.templateTags ?? [] { try relation.insert(db) }
        for transaction in backup.transactions { try transaction.insert(db) }
        for relation in backup.transactionTags { try relation.insert(db) }
        for rate in backup.exchangeRates ?? [] { try rate.insert(db) }
        for record in backup.transactionRateHistory ?? [] { try record.insert(db) }
        try backup.appSettings.insert(db)
        if backup.schemaVersion < 7 {
            // Old single-currency backups: the old amount is the original amount
            // in the old base currency (implicit 1:1). Fill additive snapshots
            // after insertion, never rewriting original amounts.
            try db.execute(sql: """
                UPDATE transactions SET
                    original_currency = ?, base_currency = ?, base_amount_minor = amount_minor,
                    exchange_rate = '1', rate_source = 'legacy_backup',
                    rate_recorded_at = COALESCE(updated_at, created_at),
                    conversion_status = 'converted'
                """, arguments: [backup.currency, backup.currency])
        }
        // A v1 backup predates quick-pick merchants. Give an upgraded install
        // the same starter presets while preserving all other restored choices.
        if backup.schemaVersion < 2 {
            try SeedData.seedDefaultMerchantsIfNeeded(db: db)
        }
    }

    private static func verifyDatabaseMatchesBackup(_ backup: LedgerBackup, db: Database) throws {
        let counts = BackupCounts(
            transactions: try LedgerTransaction.fetchCount(db),
            categories: try CategoryRecord.fetchCount(db),
            tags: try TagRecord.fetchCount(db),
            importBatches: try ImportBatchRecord.fetchCount(db),
            templates: try TemplateRecord.fetchCount(db),
            favoriteCategories: try FavoriteCategoryRecord.fetchCount(db),
            merchantPresets: try MerchantPresetRecord.fetchCount(db)
        )
        guard counts.transactions == backup.counts.transactions,
              counts.categories == backup.counts.categories,
              counts.tags == backup.counts.tags,
              counts.importBatches == backup.counts.importBatches,
              backup.counts.templates == nil || counts.templates == backup.counts.templates,
              backup.counts.favoriteCategories == nil ||
                counts.favoriteCategories == backup.counts.favoriteCategories,
              backup.counts.merchantPresets == nil ||
                counts.merchantPresets == backup.counts.merchantPresets else {
            throw LedgerError.file("恢复数据数量校验失败。")
        }
        let fkErrors = try Row.fetchAll(db, sql: "PRAGMA foreign_key_check")
        guard fkErrors.isEmpty else {
            throw LedgerError.file("恢复数据存在无效引用。")
        }
        let quickCheck = try String.fetchOne(db, sql: "PRAGMA quick_check") ?? ""
        guard quickCheck == "ok" else {
            throw LedgerError.file("恢复数据的完整性检查失败。")
        }
    }

    private static func decodingDescription(_ error: DecodingError) -> String {
        switch error {
        case .keyNotFound(let key, _): return "缺少字段 \(key.stringValue)"
        case .typeMismatch(_, let context), .valueNotFound(_, let context), .dataCorrupted(let context):
            let path = context.codingPath.map(\.stringValue).joined(separator: ".")
            return path.isEmpty ? context.debugDescription : "字段 \(path) 的类型或值无效"
        @unknown default: return "无法解析 JSON"
        }
    }
}
