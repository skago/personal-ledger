import Foundation

extension BackupService {
    /// Builds a scoped (format 2) backup from the complete in-memory backup.
    /// The result contains the selected transactions plus everything they
    /// reference: ancestor/selected categories, tags, category icons, import
    /// batches and transaction rate history. Settings and unreferenced
    /// dictionaries are intentionally not included.
    static func makeScopedBackup(from full: LedgerBackup, scope rawScope: BackupExportScope) throws -> LedgerBackup {
        let scope = rawScope.normalized
        if let problem = scope.validationProblem() {
            throw LedgerError.file(problem)
        }
        let selected = BackupScopeFilter.transactions(in: full, matching: scope)
        let selectedTransactionIDs = Set(selected.map(\.id))

        let categoryById = Dictionary(uniqueKeysWithValues: full.categories.map { ($0.id, $0) })
        var includedCategoryIDs = Set<String>([
            SeedData.systemExpenseCategoryId, SeedData.systemIncomeCategoryId,
        ])
        func includeAncestors(of id: String) {
            var current: String? = id
            while let cid = current, let category = categoryById[cid] {
                if !includedCategoryIDs.insert(cid).inserted { break }
                current = category.parentId
            }
        }
        for transaction in selected { includeAncestors(of: transaction.categoryId) }
        for id in scope.categoryIds ?? [] { includeAncestors(of: id) }
        let categories = full.categories.filter { includedCategoryIDs.contains($0.id) }

        let includedLinks = full.transactionTags.filter { selectedTransactionIDs.contains($0.transactionId) }
        let includedTagIDs = Set(includedLinks.map(\.tagId))
        let tags = full.tags.filter { includedTagIDs.contains($0.id) }

        let includedBatchIDs = Set(selected.compactMap(\.importBatchId))
        let importBatches = full.importBatches.filter { includedBatchIDs.contains($0.id) }
        let rateHistory = (full.transactionRateHistory ?? []).filter {
            selectedTransactionIDs.contains($0.transactionId)
        }

        // Category icons are only worth carrying when an included category
        // actually points at them. The validator requires the referenced
        // custom_icon payload to exist in the same backup.
        let iconNames = Set(categories.compactMap(\.customIcon))
        let allIcons = full.categoryIcons ?? [:]
        let icons = allIcons.filter { iconNames.contains($0.key) }

        var scoped = full
        scoped.formatVersion = scopedFormatVersion
        scoped.exportScope = scope
        scoped.transactions = selected
        scoped.categories = categories
        scoped.tags = tags
        scoped.transactionTags = includedLinks
        scoped.importBatches = importBatches
        scoped.transactionRateHistory = rateHistory
        scoped.categoryIcons = icons
        scoped.favoriteCategories = []
        scoped.merchantPresets = []
        scoped.templates = []
        scoped.templateTags = []
        scoped.favoriteCustomizedTypes = []
        scoped.exchangeRates = []
        // LedgerBackup requires an app_settings value for decoding even though
        // a scoped backup never carries or restores user preferences. Use a
        // neutral schema placeholder (base currency only), not the real
        // appearance/language/default-type settings.
        scoped.appSettings = AppSettingsRecord(
            id: 1, currency: full.currency, appearance: AppearanceMode.system.rawValue,
            defaultType: .expense, backupReminderDays: 30,
            createdAt: full.backupCreatedAt, updatedAt: full.backupCreatedAt
        )
        scoped.counts = BackupCounts(
            transactions: selected.count,
            categories: categories.count,
            tags: tags.count,
            importBatches: importBatches.count,
            templates: 0,
            favoriteCategories: 0,
            merchantPresets: 0
        )
        try validate(scoped)
        return scoped
    }

    static func makeScopedBackup(manager: DatabaseManager,
                                 scope: BackupExportScope) throws -> LedgerBackup {
        let full = try makeBackup(manager: manager)
        return try makeScopedBackup(from: full, scope: scope)
    }
}


struct BackupScopeSummary: Equatable {
    let transactionCount: Int
    let categoryCount: Int
    let tagCount: Int
    let incomeMinor: Int64
    let expenseMinor: Int64
    let firstDate: String?
    let lastDate: String?
    let unconvertedCount: Int
}

extension BackupService {
    static func previewScopedBackup(manager: DatabaseManager,
                                   scope: BackupExportScope) throws -> BackupScopeSummary {
        let scoped = try makeScopedBackup(manager: manager, scope: scope)
        let tx = scoped.transactions
        return BackupScopeSummary(
            transactionCount: tx.count,
            categoryCount: scoped.counts.categories,
            tagCount: scoped.counts.tags,
            incomeMinor: tx.filter { $0.type == .income }
                .reduce(Int64(0)) { $0 + ($1.statisticalBaseMinor ?? 0) },
            expenseMinor: tx.filter { $0.type == .expense }
                .reduce(Int64(0)) { $0 + ($1.statisticalBaseMinor ?? 0) },
            firstDate: tx.map(\.transactionDate).min(),
            lastDate: tx.map(\.transactionDate).max(),
            unconvertedCount: tx.filter { $0.statisticalBaseMinor == nil }.count
        )
    }
}
