import Foundation
import GRDB

struct CategoryReferenceCounts: Equatable {
    var transactions: Int
    var children: Int

    var isReferenced: Bool { transactions > 0 || children > 0 }
}

struct CategoryRepository {
    let manager: DatabaseManager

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
                throw LedgerError.blocked("请先处理「\(source.name)」的子分类。")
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

    /// Categories shown at the top of the entry chooser. 支出 and 收入 keep two
    /// independent ordered lists (0–5 items each). If a type has no stored rows,
    /// derive up to five from that type's real usage then stable category order.
    func fetchFavoriteCategories() throws -> [CategoryRecord] {
        try manager.read { db in try Self.fetchFavoriteCategories(db) }
    }

    /// Convenience overload for callers that only need one type's favorites.
    func fetchFavoriteCategories(type: TransactionType) throws -> [CategoryRecord] {
        try manager.read { db in try Self.fetchFavoriteCategories(db, type: type) }
    }

    static func fetchFavoriteCategories(_ db: Database) throws -> [CategoryRecord] {
        var result: [CategoryRecord] = []
        for type in TransactionType.allCases {
            result.append(contentsOf: try fetchFavoriteCategories(db, type: type))
        }
        return result
    }

    static func fetchFavoriteCategories(_ db: Database, type: TransactionType) throws -> [CategoryRecord] {
        let all = try CategoryRecord.fetchAll(db, sql: """
            SELECT * FROM categories
            ORDER BY type ASC, parent_id IS NOT NULL ASC, sort_order ASC, name ASC
            """)
        let selectable = Self.orderedSelectableLeaves(all)
            .filter { $0.type == type && !$0.isSystem }
        let byId = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        let stored = try FavoriteCategoryRecord.fetchAll(
            db, sql: "SELECT * FROM favorite_categories ORDER BY sort_order ASC, created_at ASC"
        )
        let selectableIds = Set(selectable.map(\.id))
        let validStored = stored.map(\.categoryId).filter { selectableIds.contains($0) }
        let customized = try Bool.fetchOne(
            db, sql: "SELECT is_customized FROM favorite_category_state WHERE type = ?",
            arguments: [type.rawValue]
        ) ?? false
        if customized || !validStored.isEmpty {
            return Array(validStored.prefix(5)).compactMap { byId[$0] }
        }
        guard !selectable.isEmpty else { return [] }

        let usageRows = try Row.fetchAll(
            db, sql: "SELECT category_id, COUNT(*) AS usage_count FROM transactions GROUP BY category_id"
        )
        var usage: [String: Int] = [:]
        for row in usageRows { usage[row["category_id"]] = row["usage_count"] }
        let originalOrder = Dictionary(uniqueKeysWithValues: selectable.enumerated().map { ($0.element.id, $0.offset) })
        return Array(selectable.sorted { lhs, rhs in
            let left = usage[lhs.id, default: 0]
            let right = usage[rhs.id, default: 0]
            if left != right { return left > right }
            return (originalOrder[lhs.id] ?? 0) < (originalOrder[rhs.id] ?? 0)
        }.prefix(5))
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
        try manager.write { db in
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
                INSERT INTO favorite_category_state (type, is_customized) VALUES (?, 1)
                ON CONFLICT(type) DO UPDATE SET is_customized = 1
                """, arguments: [type.rawValue])
            for (index, id) in orderedIds.enumerated() {
                try FavoriteCategoryRecord(categoryId: id, sortOrder: index, createdAt: now).insert(db)
            }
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
