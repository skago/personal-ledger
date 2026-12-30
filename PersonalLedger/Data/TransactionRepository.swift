import Foundation
import GRDB

struct LedgerDateBounds: Equatable, Sendable {
    let first: DateOnly
    let last: DateOnly
}

struct HomeLedgerSnapshot: Sendable {
    let bounds: LedgerDateBounds?
    let details: [TransactionDetails]
    let visibleDetails: [TransactionDetails]
    let groups: [TimeGroupNode]
    let incomeMinor: Int64
    let expenseMinor: Int64
    let unconvertedBuckets: [UnconvertedCurrencyBucket]
}

struct TransactionRepository {
    let manager: DatabaseManager

    func fetch(id: String) throws -> TransactionDetails? {
        try manager.read { db in try Self.details(db, ids: [id]).first }
    }

    func totalCount() throws -> Int {
        try manager.read { db in try LedgerTransaction.fetchCount(db) }
    }

    func totalCountAsync() async throws -> Int {
        try await manager.read { db in try LedgerTransaction.fetchCount(db) }
    }

    func dateRange() throws -> (first: DateOnly, last: DateOnly)? {
        try manager.read { db in try Self.dateRange(db) }
    }

    func dateRangeAsync() async throws -> (first: DateOnly, last: DateOnly)? {
        try await manager.read { db in try Self.dateRange(db) }
    }

    static func dateRange(_ db: Database) throws -> (first: DateOnly, last: DateOnly)? {
        guard let firstString = try String.fetchOne(
            db, sql: "SELECT MIN(transaction_date) FROM transactions"
        ),
              let lastString = try String.fetchOne(
            db, sql: "SELECT MAX(transaction_date) FROM transactions"
        ),
              let first = DateOnly(string: firstString),
              let last = DateOnly(string: lastString) else { return nil }
        return (first, last)
    }

    /// Loads date bounds, matching transactions, grouped tree and summary
    /// totals in a single off-main-actor database pass so opening 明细 never
    /// pays two serial queue hops or blocks the main thread on grouping.
    func fetchHomeSnapshotAsync(
        filter: SearchFilter,
        typeFilter: TransactionType?,
        grouping: LedgerTimeGrouping
    ) async throws -> HomeLedgerSnapshot {
        try await manager.read { db in
            let rawBounds = try Self.dateRange(db)
            let loaded = try Self.allDetails(db, matching: filter)
            let visible: [TransactionDetails]
            if let typeFilter {
                visible = loaded.filter { $0.transaction.type == typeFilter }
            } else {
                visible = loaded
            }
            let groups = TimeGroupingBuilder.build(details: visible, grouping: grouping,
                                                   presorted: true)
            var income: Int64 = 0
            var expense: Int64 = 0
            for detail in loaded {
                guard let amount = detail.transaction.statisticalBaseMinor else { continue }
                if detail.transaction.type == .income {
                    income += amount
                } else {
                    expense += amount
                }
            }
            let unconverted = UnconvertedCurrencyAggregation.buckets(from: loaded.map(\.transaction))
            return HomeLedgerSnapshot(
                bounds: rawBounds.map { LedgerDateBounds(first: $0.first, last: $0.last) },
                details: loaded,
                visibleDetails: visible,
                groups: groups,
                incomeMinor: income,
                expenseMinor: expense,
                unconvertedBuckets: unconverted
            )
        }
    }

    func fetchAll(inMonthOf anchor: DateOnly) throws -> [TransactionDetails] {
        let start = anchor.firstDayOfMonth
        let end = anchor.lastDayOfMonth
        return try manager.read { db in
            let transactions = try LedgerTransaction.fetchAll(
                db,
                sql: """
                    SELECT * FROM transactions
                    WHERE transaction_date >= ? AND transaction_date <= ?
                    ORDER BY transaction_date DESC, created_at DESC, id DESC
                    """,
                arguments: [start.string, end.string]
            )
            return try Self.details(db, transactions: transactions)
        }
    }

    /// The most recently *created* transactions' leaf categories. A leaf is
    /// selectable only when it is active and its parent (if any) is active.
    func recentCategories(type: TransactionType, limit: Int = 8) throws -> [CategoryRecord] {
        try manager.read { db in
            try Self.recentCategories(db, type: type, limit: limit)
        }
    }

    static func recentCategories(_ db: Database, type: TransactionType, limit: Int = 8) throws -> [CategoryRecord] {
        try CategoryRecord.fetchAll(db, sql: """
            SELECT c.*
            FROM categories c
            JOIN (
                -- A whole import shares one creation time. Use bill dates before
                -- insertion order so reverse-sorted files surface recent spending.
                SELECT category_id, MAX(created_at) AS last_used,
                       MAX(transaction_date) AS last_date, MAX(rowid) AS last_rowid
                FROM transactions GROUP BY category_id
            ) u ON u.category_id = c.id
            WHERE c.type = ? AND c.is_active = 1
              AND NOT EXISTS (SELECT 1 FROM categories ch WHERE ch.parent_id = c.id)
              AND (c.parent_id IS NULL OR EXISTS (
                  SELECT 1 FROM categories p WHERE p.id = c.parent_id AND p.is_active = 1
              ))
            ORDER BY u.last_used DESC, u.last_date DESC, u.last_rowid DESC
            LIMIT ?
            """, arguments: [type.rawValue, limit])
    }

    @discardableResult
    func save(draft: TransactionDraft, editing id: String? = nil) throws -> LedgerTransaction {
        try manager.write { db in
            guard draft.amountMinor > 0 else {
                throw LedgerError.validation("金额必须大于零。")
            }
            guard draft.amountMinor <= Money.maxMinor else {
                throw LedgerError.validation("金额超出允许范围。")
            }
            guard let date = DateOnly(string: draft.transactionDate) else {
                throw LedgerError.validation("请选择有效的账单日期。")
            }
            let category: CategoryRecord
            if let categoryId = draft.categoryId {
                guard let existingCategory = try CategoryRecord.fetchOne(db, key: categoryId) else {
                    throw LedgerError.validation("选择的分类已不存在，请重新选择。")
                }
                category = existingCategory
            } else {
                // A transaction without a selected category is recorded into
                // the matching system 「待分类」 instead of being rejected.
                let fallbackId = draft.type == .income
                    ? SeedData.systemIncomeCategoryId
                    : SeedData.systemExpenseCategoryId
                guard let fallback = try CategoryRecord.fetchOne(db, key: fallbackId),
                      fallback.isSystem, fallback.type == draft.type else {
                    throw LedgerError.validation("系统「待分类」不可用，请到分类管理中检查。")
                }
                category = fallback
            }
            guard category.type == draft.type else {
                throw LedgerError.validation("分类与收支类型不匹配，请重新选择。")
            }
            let now = LedgerDateFormat.now()
            let settings = try AppSettingsRecord.fetchOne(db, key: 1)
            let baseCurrency = CurrencyCatalog.normalizedCode(settings?.currency)
            let requestedCurrency = draft.originalCurrency.trimmed.uppercased()
            let originalCurrency = requestedCurrency.isEmpty ? baseCurrency : requestedCurrency
            guard CurrencyCatalog.isValidCode(originalCurrency) else {
                throw LedgerError.validation("交易货币无效，请使用 ISO 4217 三位代码。")
            }
            guard CurrencyCatalog.isValidCode(baseCurrency) else {
                throw LedgerError.validation("基准货币无效，请到「货币与汇率」中重新选择。")
            }

            let rawRate = draft.exchangeRate?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            var convertedMinor: Int64?
            var usedRate: String?
            var rateSource: String?
            if originalCurrency == baseCurrency {
                convertedMinor = draft.amountMinor
                usedRate = "1"
                rateSource = "base"
            } else if !rawRate.isEmpty {
                guard let canonical = CurrencyMath.canonicalRate(rawRate) else {
                    throw LedgerError.validation("请输入大于零的有效汇率。")
                }
                guard let converted = CurrencyMath.convert(amountMinor: draft.amountMinor,
                                                            originalCurrency: originalCurrency,
                                                            baseCurrency: baseCurrency,
                                                            rateText: canonical) else {
                    throw LedgerError.validation("汇率换算结果超出允许范围，请检查汇率。")
                }
                convertedMinor = converted
                usedRate = canonical
                rateSource = "manual"
            }
            let conversionStatus = convertedMinor == nil ? "unconverted" : "converted"
            let rateRecordedAt = convertedMinor == nil ? nil : now

            let transaction: LedgerTransaction
            if let id {
                guard var existing = try LedgerTransaction.fetchOne(db, key: id) else {
                    throw LedgerError.notFound("这笔账单不存在，可能已被删除。")
                }
                if existing.categoryId != category.id || existing.type != draft.type {
                    try Self.validateSelectable(category, db: db)
                }
                let financialChanged = existing.amountMinor != draft.amountMinor
                    || existing.type != draft.type
                    || existing.effectiveOriginalCurrency != originalCurrency
                    || existing.effectiveBaseCurrency != baseCurrency
                    || existing.exchangeRate != usedRate
                    || existing.baseAmountMinor != convertedMinor
                    || existing.conversionStatus != conversionStatus
                if financialChanged {
                    try TransactionRateHistoryRecord(
                        id: UUID().uuidString.lowercased(), transactionId: existing.id,
                        baseCurrency: existing.effectiveBaseCurrency,
                        baseAmountMinor: existing.baseAmountMinor,
                        exchangeRate: existing.exchangeRate,
                        rateSource: existing.rateSource,
                        rateRecordedAt: existing.rateRecordedAt,
                        archivedAt: now
                    ).insert(db)
                }
                existing.type = draft.type
                existing.amountMinor = draft.amountMinor
                existing.transactionDate = date.string
                existing.categoryId = category.id
                existing.merchant = draft.merchant.nilIfBlank
                existing.note = draft.note.nilIfBlank
                existing.updatedAt = now
                existing.originalCurrency = originalCurrency
                existing.baseCurrency = baseCurrency
                existing.baseAmountMinor = convertedMinor
                existing.exchangeRate = usedRate
                existing.rateSource = rateSource
                existing.rateRecordedAt = rateRecordedAt
                existing.conversionStatus = conversionStatus
                try existing.update(db)
                transaction = existing
            } else {
                try Self.validateSelectable(category, db: db)
                transaction = LedgerTransaction(
                    id: UUID().uuidString.lowercased(),
                    type: draft.type,
                    amountMinor: draft.amountMinor,
                    transactionDate: date.string,
                    categoryId: category.id,
                    merchant: draft.merchant.nilIfBlank,
                    note: draft.note.nilIfBlank,
                    createdAt: now,
                    updatedAt: now,
                    importBatchId: nil,
                    sourceRecordId: nil,
                    originalCurrency: originalCurrency,
                    baseCurrency: baseCurrency,
                    baseAmountMinor: convertedMinor,
                    exchangeRate: usedRate,
                    rateSource: rateSource,
                    rateRecordedAt: rateRecordedAt,
                    conversionStatus: conversionStatus
                )
                try transaction.insert(db)
            }

            try Self.replaceTags(db, transactionId: transaction.id, tagIds: draft.tagIds)
            return transaction
        }
    }

    func delete(id: String) throws {
        try manager.write { db in
            guard let existing = try LedgerTransaction.fetchOne(db, key: id) else {
                throw LedgerError.notFound("这笔账单不存在，可能已被删除。")
            }
            try existing.delete(db)
        }
    }

    /// Searches all matching rows. Distinct dimensions are ANDed, category
    /// selections and tag selections are each ORed. Dates and bounds are inclusive.
    /// SQL form of the converted-base amount. Unconverted rows contribute 0
    /// and never silently enter a base-currency total.
    static let convertedBaseSQL = "(CASE WHEN COALESCE(t.conversion_status, 'converted') = 'unconverted' THEN 0 ELSE COALESCE(t.base_amount_minor, t.amount_minor) END)"

    func search(filter: SearchFilter, limit: Int = 80, offset: Int = 0) throws -> SearchResultPage {
        try manager.read { db in
            try Self.searchPage(db, filter: filter, limit: limit, offset: offset)
        }
    }

    func searchAsync(filter: SearchFilter, limit: Int = 80,
                     offset: Int = 0) async throws -> SearchResultPage {
        try await manager.read { db in
            try Self.searchPage(db, filter: filter, limit: limit, offset: offset)
        }
    }

    private static func searchPage(_ db: Database, filter: SearchFilter,
                                   limit: Int, offset: Int) throws -> SearchResultPage {
        let built = whereClause(filter, db: db)
        let aggregate = try Row.fetchOne(
            db,
            sql: """
                SELECT COUNT(*) AS count,
                       COALESCE(SUM(CASE WHEN t.type = 'income' THEN \(convertedBaseSQL) ELSE 0 END), 0) AS income,
                       COALESCE(SUM(CASE WHEN t.type = 'expense' THEN \(convertedBaseSQL) ELSE 0 END), 0) AS expense
                FROM transactions t
                WHERE \(built.sql)
                """,
            arguments: StatementArguments(built.arguments)
        )
        let total = aggregate?["count"] as Int? ?? 0
        let unconverted = try unconvertedBuckets(db: db, whereSQL: built.sql,
                                     arguments: built.arguments)
        guard total > 0 else {
            return SearchResultPage(items: [], totalCount: 0, incomeMinor: 0,
                                    expenseMinor: 0, hasMore: false, unconverted: unconverted)
        }
        var pageArguments = built.arguments
        pageArguments.append(max(1, limit))
        pageArguments.append(max(0, offset))
        let ids = try String.fetchAll(
            db,
            sql: """
                SELECT t.id FROM transactions t
                WHERE \(built.sql)
                ORDER BY \(orderClause(filter.sort))
                LIMIT ? OFFSET ?
                """,
            arguments: StatementArguments(pageArguments)
        )
        let items = try details(db, ids: ids)
        return SearchResultPage(
            items: items,
            totalCount: total,
            incomeMinor: aggregate?["income"] as Int64? ?? 0,
            expenseMinor: aggregate?["expense"] as Int64? ?? 0,
            hasMore: offset + items.count < total,
            unconverted: unconverted
        )
    }

    /// Unpaginated details for CSV export of the current search result.
    func allDetails(matching filter: SearchFilter) throws -> [TransactionDetails] {
        try manager.read { db in try Self.allDetails(db, matching: filter) }
    }

    func allDetailsAsync(matching filter: SearchFilter) async throws -> [TransactionDetails] {
        try await manager.read { db in try Self.allDetails(db, matching: filter) }
    }

    static func allDetails(_ db: Database, matching filter: SearchFilter) throws -> [TransactionDetails] {
        let built = whereClause(filter, db: db)
        // Fetch the ordered transaction rows directly instead of fetching every
        // id and then asking SQLite for those same rows by a huge IN list. This
        // removes one full query and avoids the SQLite variable limit on a
        // multi-year ledger.
        let transactions = try LedgerTransaction.fetchAll(
            db,
            sql: """
                SELECT t.* FROM transactions t
                WHERE \(built.sql)
                ORDER BY \(orderClause(filter.sort))
                """,
            arguments: StatementArguments(built.arguments)
        )
        return try details(db, transactions: transactions)
    }

    // MARK: - Shared presentation queries

    static func details(_ db: Database, ids: [String]) throws -> [TransactionDetails] {
        guard !ids.isEmpty else { return [] }
        let placeholders = Array(repeating: "?", count: ids.count).joined(separator: ",")
        let transactions = try LedgerTransaction.fetchAll(
            db,
            sql: "SELECT * FROM transactions WHERE id IN (\(placeholders))",
            arguments: StatementArguments(ids)
        )
        let byId = Dictionary(uniqueKeysWithValues: transactions.map { ($0.id, $0) })
        let ordered = ids.compactMap { byId[$0] }
        return try details(db, transactions: ordered)
    }

    static func details(_ db: Database, transactions: [LedgerTransaction]) throws -> [TransactionDetails] {
        guard !transactions.isEmpty else { return [] }
        let categories = try CategoryRecord.fetchAll(db)
        let categoryById = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
        let ids = transactions.map(\.id)
        var tagsByTransaction: [String: [TagRecord]] = [:]
        // Keep each IN list below SQLite's variable limit. An all-time detail
        // result can contain tens of thousands of rows; putting every id in one
        // statement would eventually fail with "too many SQL variables".
        let batchSize = 2_000
        for offset in stride(from: 0, to: ids.count, by: batchSize) {
            let end = min(offset + batchSize, ids.count)
            let chunk = Array(ids[offset..<end])
            let placeholders = Array(repeating: "?", count: chunk.count).joined(separator: ",")
            let tagRows = try Row.fetchAll(
                db,
                sql: """
                    SELECT tt.transaction_id, g.*
                    FROM transaction_tags tt JOIN tags g ON g.id = tt.tag_id
                    WHERE tt.transaction_id IN (\(placeholders))
                    ORDER BY g.sort_order ASC, g.name ASC
                    """,
                arguments: StatementArguments(chunk)
            )
            for row in tagRows {
                let transactionId: String = row["transaction_id"]
                let tag = try TagRecord(row: row)
                tagsByTransaction[transactionId, default: []].append(tag)
            }
        }
        return transactions.compactMap { transaction in
            guard let category = categoryById[transaction.categoryId] else { return nil }
            let parentName = category.parentId.flatMap { categoryById[$0]?.name }
            return TransactionDetails(
                transaction: transaction,
                category: category,
                parentCategoryName: parentName,
                tags: tagsByTransaction[transaction.id] ?? []
            )
        }
    }

    static func validateSelectable(_ category: CategoryRecord, db: Database) throws {
        guard category.isActive else {
            throw LedgerError.validation("这个分类已停用，请选择其他分类。")
        }
        if let parentId = category.parentId {
            guard let parent = try CategoryRecord.fetchOne(db, key: parentId),
                  parent.isActive else {
                throw LedgerError.validation("所属一级分类已停用，请选择其他分类。")
            }
        }
        let childCount = try Int.fetchOne(
            db, sql: "SELECT COUNT(*) FROM categories WHERE parent_id = ?", arguments: [category.id]
        ) ?? 0
        guard childCount == 0 else {
            throw LedgerError.validation("「\(category.displayName)」包含子分类，请选择具体的二级分类。")
        }
    }

    static func replaceTags(_ db: Database, transactionId: String, tagIds: Set<String>) throws {
        try db.execute(sql: "DELETE FROM transaction_tags WHERE transaction_id = ?", arguments: [transactionId])
        for tagId in tagIds.sorted() {
            guard try TagRecord.fetchOne(db, key: tagId) != nil else {
                throw LedgerError.validation("所选标签已不存在，请重新选择。")
            }
            try db.execute(
                sql: "INSERT INTO transaction_tags (transaction_id, tag_id) VALUES (?, ?)",
                arguments: [transactionId, tagId]
            )
        }
    }

    // MARK: - Filter SQL

    struct SQLWhere {
        var sql: String
        var arguments: [(any DatabaseValueConvertible)?]
    }

    static func whereClause(_ filter: SearchFilter, db: Database) -> SQLWhere {
        var clauses = ["1 = 1"]
        var arguments: [(any DatabaseValueConvertible)?] = []

        if let type = filter.type {
            clauses.append("t.type = ?")
            arguments.append(type.rawValue)
        }
        if let start = filter.startDate {
            clauses.append("t.transaction_date >= ?")
            arguments.append(start.string)
        }
        if let end = filter.endDate {
            clauses.append("t.transaction_date <= ?")
            arguments.append(end.string)
        }
        if let min = filter.minAmountMinor {
            clauses.append("\(Self.convertedBaseSQL) >= ?")
            arguments.append(min)
        }
        if let max = filter.maxAmountMinor {
            clauses.append("\(Self.convertedBaseSQL) <= ?")
            arguments.append(max)
        }
        if !filter.categoryIds.isEmpty {
            let ids = Array(filter.categoryIds).sorted()
            let marks = Array(repeating: "?", count: ids.count).joined(separator: ",")
            // Selecting a first-level category includes its direct children.
            clauses.append("""
                (t.category_id IN (\(marks)) OR t.category_id IN (
                    SELECT child.id FROM categories child WHERE child.parent_id IN (\(marks))
                ))
                """)
            arguments.append(contentsOf: ids.map { Optional($0) as (any DatabaseValueConvertible)? })
            arguments.append(contentsOf: ids.map { Optional($0) as (any DatabaseValueConvertible)? })
        }
        if !filter.tagIds.isEmpty {
            let ids = Array(filter.tagIds).sorted()
            let marks = Array(repeating: "?", count: ids.count).joined(separator: ",")
            clauses.append("""
                EXISTS (
                    SELECT 1 FROM transaction_tags tt
                    WHERE tt.transaction_id = t.id AND tt.tag_id IN (\(marks))
                )
                """)
            arguments.append(contentsOf: ids.map { Optional($0) as (any DatabaseValueConvertible)? })
        }

        let keyword = filter.trimmedKeyword
        if !keyword.isEmpty {
            let pattern = keyword.lowercased()
            var keywordClause = """
                (
                    instr(lower(COALESCE(t.merchant, '')), ?) > 0 OR
                    instr(lower(COALESCE(t.note, '')), ?) > 0 OR
                    EXISTS (
                        SELECT 1 FROM categories c
                        LEFT JOIN categories p ON p.id = c.parent_id
                        WHERE c.id = t.category_id AND (
                            instr(lower(c.name), ?) > 0 OR
                            instr(lower(COALESCE(p.name, '')), ?) > 0
                        )
                    ) OR
                    EXISTS (
                        SELECT 1 FROM transaction_tags tt
                        JOIN tags g ON g.id = tt.tag_id
                        WHERE tt.transaction_id = t.id AND instr(lower(g.name), ?) > 0
                    )
                )
                """
            var keywordArguments: [String] = Array(repeating: pattern, count: 5)
            // P3: a translated preset is presented with its stable ID's
            // localized name while the database still holds the canonical
            // seed name. Let a keyword in the current interface language find
            // those transactions too (including a parent's children), without
            // ever changing any stored name.
            let categories = (try? CategoryRecord.fetchAll(db)) ?? []
            let byID = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
            let localizedIDs = categories.filter { category in
                let parent = category.parentId.flatMap { byID[$0] }
                let haystack = [CategoryDisplay.searchTerms(category.name), category.displayName,
                                CategoryDisplay.searchTerms(parent?.name ?? ""), parent?.displayName ?? ""]
                    .joined(separator: " ").lowercased()
                return haystack.contains(pattern)
            }.map(\.id).sorted()
            if !localizedIDs.isEmpty {
                let marks = Array(repeating: "?", count: localizedIDs.count).joined(separator: ",")
                // Keep the OR inside the keyword group so the date/type
                // filters still AND with it (otherwise search would escape the
                // current period).
                keywordClause = "(\(keywordClause) OR t.category_id IN (\(marks)))"
                keywordArguments.append(contentsOf: localizedIDs)
            }
            clauses.append(keywordClause)
            arguments.append(contentsOf: keywordArguments.map { Optional($0) as (any DatabaseValueConvertible)? })
        }
        return SQLWhere(sql: clauses.joined(separator: " AND "), arguments: arguments)
    }

    static func orderClause(_ sort: SearchSort) -> String {
        switch sort {
        case .dateDesc: return "t.transaction_date DESC, t.created_at DESC, t.id DESC"
        case .dateAsc: return "t.transaction_date ASC, t.created_at ASC, t.id ASC"
        case .amountDesc: return "\(Self.convertedBaseSQL) DESC, t.transaction_date DESC, t.id DESC"
        case .amountAsc: return "\(Self.convertedBaseSQL) ASC, t.transaction_date DESC, t.id DESC"
        }
    }
    /// Original-currency amounts of unconverted rows under the same filter.
    static func unconvertedBuckets(db: Database, whereSQL: String,
                                    arguments: [(any DatabaseValueConvertible)?]) throws -> [UnconvertedCurrencyBucket] {
        let rows = try Row.fetchAll(db, sql: """
            SELECT COALESCE(t.original_currency, t.base_currency, '') AS code, t.type AS type,
                   COUNT(*) AS count, SUM(t.amount_minor) AS amount
            FROM transactions t
            WHERE \(whereSQL) AND COALESCE(t.conversion_status, 'converted') = 'unconverted'
            GROUP BY code, type
            ORDER BY code, type
            """, arguments: StatementArguments(arguments))
        return rows.compactMap { row in
            guard let type = TransactionType(rawValue: row["type"]),
                  let code = row["code"] as String?, !code.isEmpty else { return nil }
            return UnconvertedCurrencyBucket(currencyCode: code, type: type,
                                             count: row["count"] as Int? ?? 0,
                                             amountMinor: row["amount"] as Int64? ?? 0)
        }
    }

}
