import Foundation
import GRDB

struct CategoryReferenceCounts: Equatable {
    var transactions: Int
    var children: Int

    var isReferenced: Bool { transactions > 0 || children > 0 }
}

/// Read-only usage summary for a single category, used to rank pickers and
/// power the category organizer without mutating any ledger data.
struct CategoryUsageStats: Equatable, Sendable {
    var transactionCount: Int
    var lastUsedDate: String?
    var lastCreatedAt: String?
    var windowCount = 0
    var historicalCount = 0
    var lastBillDate: String? = nil

    static let zero = CategoryUsageStats(transactionCount: 0, lastUsedDate: nil, lastCreatedAt: nil)
}

/// A group of non-system categories of the same type that share the same
/// visible name (e.g. a top-level "餐饮" and a nested "食品酒水 / 餐饮").
struct DuplicateCategoryNameGroup: Identifiable, Equatable, Sendable {
    var id: String
    var displayName: String
    var categories: [CategoryRecord]
    var totalTransactions: Int
}

struct FavoriteSelection: Equatable, Sendable {
    var manual = false
    var ids: [String] = []

    func ranked(type: TransactionType, categories: [CategoryRecord],
                stats: [String: CategoryUsageStats]) -> [CategoryRecord] {
        let leaves = CategoryRepository.orderedSelectableLeaves(categories)
            .filter { $0.type == type && !$0.isSystem }
        let byID = Dictionary(uniqueKeysWithValues: leaves.map { ($0.id, $0) })
        var result: [CategoryRecord] = []
        var seen = Set<String>()
        func append(_ keys: [String]) {
            for id in keys {
                guard result.count < 5 else { break }
                if let live = byID[id], seen.insert(id).inserted { result.append(live) }
            }
        }
        append(ids)
        guard !manual, result.count < 5 else { return result }
        let used = leaves.filter { (stats[$0.id]?.historicalCount ?? 0) > 0 }.sorted {
            let lhs = stats[$0.id] ?? .zero
            let rhs = stats[$1.id] ?? .zero
            if lhs.windowCount != rhs.windowCount { return lhs.windowCount > rhs.windowCount }
            if lhs.windowCount == 0, lhs.historicalCount != rhs.historicalCount {
                return lhs.historicalCount > rhs.historicalCount
            }
            if lhs.lastBillDate != rhs.lastBillDate { return (lhs.lastBillDate ?? "") > (rhs.lastBillDate ?? "") }
            return ($0.sortOrder, $0.id) < ($1.sortOrder, $1.id)
        }
        append(used.map(\.id))
        append(type == .expense
            ? ["cat-expense-lunch", "cat-expense-taxi", "cat-expense-daily", "cat-expense-fun", "cat-expense-breakfast"]
            : ["cat-income-salary", "cat-income-bonus", "cat-income-side", "cat-income-investment", "cat-income-gifts"])
        append(leaves.map(\.id))
        return result
    }
}

struct EntryReferencesSnapshot: Sendable {
    let selections: [TransactionType: FavoriteSelection]
    let categoryByID: [String: CategoryRecord]
    let duplicatesByType: [TransactionType: Set<String>]
    let categories: [CategoryRecord]
    let usageStats: [String: CategoryUsageStats]
    let tags: [TagRecord]
    let favorites: [CategoryRecord]
}

struct CategoryListSnapshot: Sendable {
    let categories: [CategoryRecord]
    let usageStats: [String: CategoryUsageStats]
    let favoriteIdsByType: [TransactionType: [String]]
}

struct CategoryRepository {
    let manager: DatabaseManager

    /// One read for both directions. The picker and its four shortcuts share the same list.
    func fetchEntryReferencesAsync(asOf: DateOnly = .today()) async throws -> EntryReferencesSnapshot {
        try await manager.read { db in
            let categories = try Self.loadAll(db)
            let stats = try Self.loadUsageStats(db, asOf: asOf)
            let tags = try TagRecord.fetchAll(db, sql: "SELECT * FROM tags ORDER BY sort_order ASC, name ASC")
            let selections = try Self.selections(db, categories: categories)
            let favorites = Self.rankedFavorites(selections, categories: categories, stats: stats)
            return EntryReferencesSnapshot(
                selections: selections,
                categoryByID: Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) }),
                duplicatesByType: [
                    .expense: Self.duplicateDisplayNameKeys(in: categories, type: .expense),
                    .income: Self.duplicateDisplayNameKeys(in: categories, type: .income)
                ],
                categories: categories,
                usageStats: stats,
                tags: tags,
                favorites: favorites
            )
        }
    }

    func fetchCategoryListSnapshotAsync() async throws -> CategoryListSnapshot {
        try await manager.read { db in
            let categories = try Self.loadAll(db)
            let stats = (try? Self.loadUsageStats(db)) ?? [:]
            let selections = try Self.selections(db, categories: categories)
            return CategoryListSnapshot(
                categories: categories,
                usageStats: stats,
                favoriteIdsByType: selections.mapValues(\.ids)
            )
        }
    }

    /// Loads categories, usage statistics, merchant links and precomputes all
    /// organizer diagnostics off the main actor so opening 整理分类 on a 160+
    /// category ledger never stalls UI rendering or recomputes on every frame.
    func fetchAll() throws -> [CategoryRecord] {
        try manager.read { db in try Self.loadAll(db) }
    }

    func fetchAllAsync() async throws -> [CategoryRecord] {
        try await manager.read { db in try Self.loadAll(db) }
    }

    private static func loadAll(_ db: Database) throws -> [CategoryRecord] {
        try CategoryRecord.fetchAll(db, sql: """
            SELECT * FROM categories
            ORDER BY type ASC, parent_id IS NOT NULL ASC, sort_order ASC, name ASC
            """)
    }

    func count() throws -> Int {
        try manager.read { db in try CategoryRecord.fetchCount(db) }
    }

    func countAsync() async throws -> Int {
        try await manager.read { db in try CategoryRecord.fetchCount(db) }
    }

    func fetch(id: String) throws -> CategoryRecord? {
        try manager.read { db in
            try CategoryRecord.fetchOne(db, key: id)
        }
    }

    func referenceCounts(id: String) throws -> CategoryReferenceCounts {
        try manager.read { db in try Self.referenceCounts(id: id, db: db) }
    }

    /// Aggregates transaction counts and last-used dates per category in one
    /// SQL pass so 160+ categories can be ranked and disambiguated cleanly.
    func fetchUsageStats() throws -> [String: CategoryUsageStats] {
        try manager.read { db in try Self.loadUsageStats(db) }
    }

    func fetchUsageStatsAsync() async throws -> [String: CategoryUsageStats] {
        try await manager.read { db in try Self.loadUsageStats(db) }
    }

    private static func loadUsageStats(_ db: Database, asOf: DateOnly = .today()) throws -> [String: CategoryUsageStats] {
        let rows = try Row.fetchAll(db, sql: """
            SELECT category_id,
                   COUNT(*) AS tx_count,
                   MAX(transaction_date) AS last_date,
                   MAX(created_at) AS last_created,
                   COUNT(CASE WHEN transaction_date BETWEEN ? AND ? THEN 1 END) AS window_count,
                   COUNT(CASE WHEN transaction_date <= ? THEN 1 END) AS historical_count,
                   MAX(CASE WHEN transaction_date <= ? THEN transaction_date END) AS last_bill_date
            FROM transactions
            GROUP BY category_id
            """, arguments: [asOf.adding(days: -89).string, asOf.string, asOf.string, asOf.string])
        var result: [String: CategoryUsageStats] = [:]
        result.reserveCapacity(rows.count)
        for row in rows {
            let id: String = row["category_id"]
            result[id] = CategoryUsageStats(
                transactionCount: row["tx_count"] ?? 0,
                lastUsedDate: row["last_date"],
                lastCreatedAt: row["last_created"],
                windowCount: row["window_count"] ?? 0, historicalCount: row["historical_count"] ?? 0,
                lastBillDate: row["last_bill_date"]
            )
        }
        return result
    }

    /// Total usage for a category, rolling direct child counts into a first-level
    /// parent so parent tiles rank by real traffic rather than import order.
    static func effectiveUsageCount(for category: CategoryRecord,
                                    in all: [CategoryRecord],
                                    stats: [String: CategoryUsageStats]) -> Int {
        let direct = stats[category.id]?.transactionCount ?? 0
        guard category.parentId == nil else { return direct }
        let childrenTotal = all
            .filter { $0.parentId == category.id }
            .reduce(0) { $0 + (stats[$1.id]?.transactionCount ?? 0) }
        return direct + childrenTotal
    }

    /// Finds same-type, non-system categories that share a normalized display
    /// name (regardless of level), ordered by combined usage descending so the
    /// highest-impact conflicts appear first in the organizer.
    static func duplicateNameGroups(in all: [CategoryRecord],
                                    type: TransactionType,
                                    stats: [String: CategoryUsageStats]) -> [DuplicateCategoryNameGroup] {
        let candidates = all.filter { $0.type == type && !$0.isSystem }
        var buckets: [String: [CategoryRecord]] = [:]
        for category in candidates {
            let key = category.name.trimmed.lowercased()
            guard !key.isEmpty else { continue }
            buckets[key, default: []].append(category)
        }
        return buckets.compactMap { key, members -> DuplicateCategoryNameGroup? in
            guard members.count > 1 else { return nil }
            let sortedMembers = members.sorted { lhs, rhs in
                let leftCount = effectiveUsageCount(for: lhs, in: all, stats: stats)
                let rightCount = effectiveUsageCount(for: rhs, in: all, stats: stats)
                if leftCount != rightCount { return leftCount > rightCount }
                if (lhs.parentId == nil) != (rhs.parentId == nil) { return lhs.parentId == nil }
                return (lhs.sortOrder, lhs.id) < (rhs.sortOrder, rhs.id)
            }
            let total = sortedMembers.reduce(0) {
                $0 + (stats[$1.id]?.transactionCount ?? 0)
            }
            return DuplicateCategoryNameGroup(
                id: "\(type.rawValue)::\(key)",
                displayName: sortedMembers[0].displayName,
                categories: sortedMembers,
                totalTransactions: total
            )
        }.sorted { lhs, rhs in
            if lhs.totalTransactions != rhs.totalTransactions {
                return lhs.totalTransactions > rhs.totalTransactions
            }
            return lhs.displayName.localizedCompare(rhs.displayName) == .orderedAscending
        }
    }

    /// Human-readable full path for a category ("食品酒水 / 餐饮" or "餐饮").
    static func fullPath(of category: CategoryRecord,
                         byId: [String: CategoryRecord]) -> String {
        if let parentId = category.parentId, let parent = byId[parentId] {
            return "\(parent.displayName) / \(category.displayName)"
        }
        return category.displayName
    }

    /// Names that collide within a transaction type (case-insensitive), used to
    /// show disambiguating paths on compact quick-pick chips only when needed.
    static func duplicateDisplayNameKeys(in all: [CategoryRecord],
                                         type: TransactionType) -> Set<String> {
        var counts: [String: Int] = [:]
        for category in all where category.type == type && !category.isSystem {
            let key = category.displayName.trimmed.lowercased()
            guard !key.isEmpty else { continue }
            counts[key, default: 0] += 1
        }
        return Set(counts.filter { $0.value > 1 }.keys)
    }

    /// Matches a query against category name, localized display name, parent name
    /// and combined "Parent / Child" path (whitespace-separated AND tokens).
    static func matchesQuery(_ query: String,
                             category: CategoryRecord,
                             byId: [String: CategoryRecord]) -> Bool {
        let tokens = query.trimmed.lowercased()
            .split(whereSeparator: { $0.isWhitespace || $0 == "/" || $0 == "／" })
            .map(String.init)
            .filter { !$0.isEmpty }
        guard !tokens.isEmpty else { return true }
        let parent = category.parentId.flatMap { byId[$0] }
        let haystack = [
            CategoryDisplay.searchTerms(category.name),
            CategoryDisplay.searchTerms(parent?.name ?? ""),
            category.displayName,
            parent?.name ?? "",
            parent?.displayName ?? "",
            fullPath(of: category, byId: byId)
        ].joined(separator: " ").lowercased()
        return tokens.allSatisfy { haystack.contains($0) }
    }

    @discardableResult
    func create(_ draft: CategoryDraft) throws -> CategoryRecord {
        try manager.write { db in
            let name = try Self.validatedName(draft.name)
            let now = LedgerDateFormat.now()
            var parentId = draft.parentId
            if let requestedParent = parentId {
                guard let parent = try CategoryRecord.fetchOne(db, key: requestedParent) else {
                    throw LedgerError.validation("所属一级分类不存在。")
                }
                guard parent.parentId == nil else {
                    throw LedgerError.validation("最多支持两级分类。")
                }
                guard parent.type == draft.type else {
                    throw LedgerError.validation("所属一级分类的收支类型不一致。")
                }
                guard !parent.isSystem else {
                    throw LedgerError.validation("「待分类」是系统分类，不能在其下新建子分类。")
                }
                guard parent.isActive else {
                    throw LedgerError.validation("请先启用所属一级分类。")
                }
                // Turning a previously selectable leaf into a parent would make
                // existing direct transactions ambiguous. Ask the user to move
                // them first instead of silently changing their meaning.
                if try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM transactions WHERE category_id = ?",
                                    arguments: [parent.id]) ?? 0 > 0 {
                    throw LedgerError.validation("「\(parent.displayName)」已有账单，不能直接添加子分类。请先将这些账单迁移到其他分类。")
                }
                // Keep the existing parent id. A nil parent means root.
                parentId = parent.id
                 _ = try Self.ensureNameAvailable(type: draft.type, parentId: parentId, name: name, excluding: nil, db: db)
            } else {
                _ = try Self.ensureNameAvailable(type: draft.type, parentId: nil, name: name, excluding: nil, db: db)
            }
            let nextOrder = try Self.nextSortOrder(type: draft.type, parentId: parentId, db: db)
            let category = CategoryRecord(
                id: UUID().uuidString.lowercased(), name: name, type: draft.type,
                parentId: parentId, icon: draft.icon, color: draft.color,
                sortOrder: nextOrder, isActive: draft.isActive, isSystem: false,
                createdAt: now, updatedAt: now, customIcon: draft.customIcon
            )
            try category.insert(db)
            return category
        }
    }

    @discardableResult
    func update(id: String, draft: CategoryDraft) throws -> CategoryRecord {
        try manager.write { db in
            guard var category = try CategoryRecord.fetchOne(db, key: id) else {
                throw LedgerError.notFound("分类不存在。")
            }
            let name = try Self.validatedName(draft.name)
            guard draft.type == category.type else {
                throw LedgerError.validation("已有分类不能修改收支类型。")
            }
            if category.isSystem && (!draft.isActive || draft.parentId != nil || name != category.name) {
                throw LedgerError.validation("系统「待分类」不能改名、停用或移动。")
            }

            let newParentId = draft.parentId != category.parentId ? draft.parentId : category.parentId
            if let newParentId {
                guard newParentId != category.id else {
                    throw LedgerError.validation("分类不能成为自己的父分类。")
                }
                guard let parent = try CategoryRecord.fetchOne(db, key: newParentId) else {
                    throw LedgerError.validation("所属一级分类不存在。")
                }
                guard parent.parentId == nil, parent.type == category.type else {
                    throw LedgerError.validation("所属一级分类无效或类型不一致。")
                }
                guard !parent.isSystem else {
                    throw LedgerError.validation("不能移动到系统「待分类」下。")
                }
                let counts = try Self.referenceCounts(id: newParentId, db: db)
                guard counts.transactions == 0 else {
                    throw LedgerError.validation("目标一级分类已有账单，不能再添加子分类。")
                }
            }
            // A category that has children is itself a first-level grouping and
            // cannot be moved underneath another group (would create a third level).
            let childCount = try Int.fetchOne(
                db, sql: "SELECT COUNT(*) FROM categories WHERE parent_id = ?", arguments: [category.id]
            ) ?? 0
            if childCount > 0 && newParentId != nil {
                throw LedgerError.validation("包含子分类的一级分类不能再移动到其他分类下。")
            }
            if category.isSystem {
                // Only cosmetic fields can change.
            }
            _ = try Self.ensureNameAvailable(type: category.type, parentId: newParentId,
                                              name: name, excluding: category.id, db: db)
            category.name = name
            category.parentId = newParentId
            category.icon = draft.icon
            category.color = draft.color
            category.isActive = draft.isActive
            category.customIcon = draft.customIcon
            category.updatedAt = LedgerDateFormat.now()
            try category.update(db)
            return category
        }
    }

    func delete(id: String) throws {
        try manager.write { db in
            guard let category = try CategoryRecord.fetchOne(db, key: id) else {
                throw LedgerError.notFound("分类不存在。")
            }
            guard !category.isSystem else {
                throw LedgerError.blocked("系统「待分类」不能删除。")
            }
            let counts = try Self.referenceCounts(id: id, db: db)
            guard !counts.isReferenced else {
                var reasons: [String] = []
                if counts.transactions > 0 { reasons.append("\(counts.transactions) 笔账单") }
                if counts.children > 0 { reasons.append("\(counts.children) 个子分类") }
                throw LedgerError.blocked("「\(category.displayName)」仍被\(reasons.joined(separator: "、"))引用，不能直接删除。可先迁移或停用。")
            }
            try category.delete(db)
        }
    }

    func setActive(id: String, isActive: Bool) throws {
        try manager.write { db in
            guard var category = try CategoryRecord.fetchOne(db, key: id) else {
                throw LedgerError.notFound("分类不存在。")
            }
            guard !category.isSystem || isActive else {
                throw LedgerError.validation("系统「待分类」不能停用。")
            }
            category.isActive = isActive
            category.updatedAt = LedgerDateFormat.now()
            try category.update(db)
        }
    }

    /// Moves every transaction to a compatible active leaf category, then deletes
    /// the source category in one transaction.
    func migrateAndDelete(sourceId: String, targetId: String) throws {
        try manager.write { db in
            guard sourceId != targetId else {
                throw LedgerError.validation("目标分类不能与当前分类相同。")
            }
            guard let source = try CategoryRecord.fetchOne(db, key: sourceId) else {
                throw LedgerError.notFound("原分类不存在。")
            }
            guard !source.isSystem else {
                throw LedgerError.blocked("系统「待分类」不能删除，但可以将其中的账单重新分类。")
            }
            guard let target = try CategoryRecord.fetchOne(db, key: targetId) else {
                throw LedgerError.notFound("目标分类不存在。")
            }
            guard target.type == source.type else {
                throw LedgerError.validation("目标分类的收支类型不一致。")
            }
            try TransactionRepository.validateSelectable(target, db: db)
            let children = try Int.fetchOne(
                db, sql: "SELECT COUNT(*) FROM categories WHERE parent_id = ?", arguments: [sourceId]
            ) ?? 0
            guard children == 0 else {
                throw LedgerError.blocked("请先处理「\(source.displayName)」的子分类。")
            }
            try db.execute(sql: "UPDATE transactions SET category_id = ?, updated_at = ? WHERE category_id = ?",
                           arguments: [targetId, LedgerDateFormat.now(), sourceId])
            try source.delete(db)
        }
    }

    /// Persists the order of siblings within one parent group. Other groups are
    /// untouched. IDs not matching the group are ignored defensively.
    func reorder(type: TransactionType, parentId: String?, orderedIds: [String]) throws {
        try manager.write { db in
            guard !orderedIds.isEmpty else { return }
            let now = LedgerDateFormat.now()
            for (index, id) in orderedIds.enumerated() {
                if let parentId {
                    try db.execute(sql: """
                        UPDATE categories SET sort_order = ?, updated_at = ?
                        WHERE id = ? AND type = ? AND parent_id = ?
                        """, arguments: [index, now, id, type.rawValue, parentId])
                } else {
                    try db.execute(sql: """
                        UPDATE categories SET sort_order = ?, updated_at = ?
                        WHERE id = ? AND type = ? AND parent_id IS NULL
                        """, arguments: [index, now, id, type.rawValue])
                }
            }
        }
    }

    static func referenceCounts(id: String, db: Database) throws -> CategoryReferenceCounts {
        let transactions = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM transactions WHERE category_id = ?",
                                            arguments: [id]) ?? 0
        let children = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM categories WHERE parent_id = ?",
                                        arguments: [id]) ?? 0
        return CategoryReferenceCounts(transactions: transactions, children: children)
    }

    // MARK: - 常用分类（快捷入口）

    private static func selections(_ db: Database, categories: [CategoryRecord]) throws
        -> [TransactionType: FavoriteSelection] {
        let stored = try String.fetchAll(db, sql: """
            SELECT category_id FROM favorite_categories ORDER BY sort_order, created_at, category_id
            """)
        let selectable = orderedSelectableLeaves(categories).filter { !$0.isSystem }
        var result: [TransactionType: FavoriteSelection] = [:]
        for type in TransactionType.allCases {
            let valid = Set(selectable.filter { $0.type == type }.map(\.id))
            let ids = stored.filter(valid.contains)
            // Older ledgers can contain explicit choices but no state row.
            let manual = try Bool.fetchOne(db, sql: "SELECT is_customized FROM favorite_category_state WHERE type = ?",
                                           arguments: [type.rawValue]) ?? !ids.isEmpty
            result[type] = FavoriteSelection(manual: manual, ids: Array(ids.prefix(5)))
        }
        return result
    }

    private static func rankedFavorites(_ selections: [TransactionType: FavoriteSelection],
                                        categories: [CategoryRecord], stats: [String: CategoryUsageStats]) -> [CategoryRecord] {
        TransactionType.allCases.flatMap { type in
            (selections[type] ?? FavoriteSelection()).ranked(type: type, categories: categories, stats: stats)
        }
    }

    func fetchFavoriteCategories() throws -> [CategoryRecord] {
        try manager.read { db in try Self.fetchFavoriteCategories(db) }
    }

    func fetchFavoriteCategories(type: TransactionType) throws -> [CategoryRecord] {
        try fetchFavoriteCategories().filter { $0.type == type }
    }

    static func fetchFavoriteCategories(_ db: Database) throws -> [CategoryRecord] {
        let all = try loadAll(db)
        return try rankedFavorites(selections(db, categories: all), categories: all, stats: loadUsageStats(db))
    }

    /// All active, leaf, non-system categories in stable display order.
    func fetchSelectableLeafCategories() throws -> [CategoryRecord] {
        try manager.read { db in
            let all = try CategoryRecord.fetchAll(db, sql: """
                SELECT * FROM categories
                ORDER BY type ASC, parent_id IS NOT NULL ASC, sort_order ASC, name ASC
                """)
            return Self.orderedSelectableLeaves(all).filter { !$0.isSystem }
        }
    }

    static func orderedSelectableLeaves(_ all: [CategoryRecord]) -> [CategoryRecord] {
        let roots = all.filter { $0.parentId == nil }
            .sorted { ($0.type.rawValue, $0.sortOrder, $0.name) < ($1.type.rawValue, $1.sortOrder, $1.name) }
        var result: [CategoryRecord] = []
        for root in roots {
            let children = all.filter { $0.parentId == root.id }
                .sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
            if children.isEmpty {
                if root.isActive { result.append(root) }
            } else {
                for child in children where child.isActive && root.isActive { result.append(child) }
            }
        }
        return result
    }

    /// Replaces only one type's ordered quick-pick list. Each type supports
    /// zero to five valid, active, leaf, non-system category IDs; the other
    /// type's independent list is left untouched.
    func replaceFavoriteCategories(type: TransactionType, orderedIds: [String]) throws {
        try saveSelections([type: FavoriteSelection(manual: true, ids: orderedIds)])
    }

    func saveSelections(_ changes: [TransactionType: FavoriteSelection]) throws {
        try manager.write { db in
            for (type, selection) in changes {
                try Self.saveSelection(db, type: type, selection: selection)
            }
        }
    }

    func updatePins(type: TransactionType, ids: [String]) throws {
        try manager.write { db in
            let current = try Self.selections(db, categories: Self.loadAll(db))[type]
            try Self.saveSelection(db, type: type, selection: FavoriteSelection(manual: current?.manual ?? false, ids: ids))
        }
    }

    private static func saveSelection(_ db: Database, type: TransactionType, selection: FavoriteSelection) throws {
        let orderedIds = selection.ids
        guard orderedIds.count <= 5 else {
            throw LedgerError.validation("每种类型的常用分类最多 5 个。")
        }
        guard Set(orderedIds).count == orderedIds.count else {
            throw LedgerError.validation("常用分类不能重复。")
        }
        let all = try CategoryRecord.fetchAll(db)
        let selectable = Dictionary(uniqueKeysWithValues: Self.orderedSelectableLeaves(all)
            .filter { !$0.isSystem && $0.type == type }.map { ($0.id, $0) })
        for id in orderedIds {
            guard selectable[id] != nil else {
                throw LedgerError.validation("只能选择该类型下有效的末级分类。")
            }
        }
        let now = LedgerDateFormat.now()
        try db.execute(sql: """
            DELETE FROM favorite_categories
            WHERE category_id IN (SELECT id FROM categories WHERE type = ?)
            """, arguments: [type.rawValue])
        try db.execute(sql: """
            INSERT INTO favorite_category_state (type, is_customized) VALUES (?, ?)
            ON CONFLICT(type) DO UPDATE SET is_customized = excluded.is_customized
            """, arguments: [type.rawValue, selection.manual])
        for (index, id) in orderedIds.enumerated() {
            try FavoriteCategoryRecord(categoryId: id, sortOrder: index, createdAt: now).insert(db)
        }
    }

    private static func validatedName(_ raw: String) throws -> String {
        let name = raw.trimmed
        guard !name.isEmpty else { throw LedgerError.validation("请输入分类名称。") }
        guard name.count <= 30 else { throw LedgerError.validation("分类名称不能超过 30 个字。") }
        return name
    }

    private static func ensureNameAvailable(type: TransactionType, parentId: String?, name: String,
                                            excluding: String?, db: Database) throws -> Bool {
        var sql = "SELECT COUNT(*) FROM categories WHERE type = ? AND name = ?"
        var arguments: [(any DatabaseValueConvertible)?] = [type.rawValue, name]
        if let parentId {
            sql += " AND parent_id = ?"
            arguments.append(parentId)
        } else {
            sql += " AND parent_id IS NULL"
        }
        if let excluding {
            sql += " AND id <> ?"
            arguments.append(excluding)
        }
        let count = try Int.fetchOne(db, sql: sql, arguments: StatementArguments(arguments)) ?? 0
        guard count == 0 else {
            throw LedgerError.validation("同一级下已存在名为「\(name)」的分类。")
        }
        return true
    }

    private static func nextSortOrder(type: TransactionType, parentId: String?, db: Database) throws -> Int {
        let sql: String
        let arguments: StatementArguments
        if let parentId {
            sql = "SELECT COALESCE(MAX(sort_order), -1) + 1 FROM categories WHERE type = ? AND parent_id = ?"
            arguments = [type.rawValue, parentId]
        } else {
            sql = "SELECT COALESCE(MAX(sort_order), -1) + 1 FROM categories WHERE type = ? AND parent_id IS NULL"
            arguments = [type.rawValue]
        }
        return try Int.fetchOne(db, sql: sql, arguments: arguments) ?? 0
    }
}
