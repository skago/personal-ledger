import Foundation
import GRDB

struct TagRepository {
    let manager: DatabaseManager

    func fetchAll() throws -> [TagRecord] {
        try manager.read { db in try Self.loadAll(db) }
    }

    func fetchAllAsync() async throws -> [TagRecord] {
        try await manager.read { db in try Self.loadAll(db) }
    }

    private static func loadAll(_ db: Database) throws -> [TagRecord] {
        try TagRecord.fetchAll(db, sql: "SELECT * FROM tags ORDER BY sort_order ASC, name ASC")
    }

    func countAsync() async throws -> Int {
        try await manager.read { db in try TagRecord.fetchCount(db) }
    }

    func fetchAllWithUsage() throws -> [TagUsage] {
        try manager.read { db in
            let rows = try Row.fetchAll(db, sql: """
                SELECT g.*, COUNT(tt.transaction_id) AS usage_count
                FROM tags g
                LEFT JOIN transaction_tags tt ON tt.tag_id = g.id
                GROUP BY g.id
                ORDER BY g.sort_order ASC, g.name ASC
                """)
            return try rows.map { row in
                TagUsage(tag: try TagRecord(row: row), transactionCount: row["usage_count"])
            }
        }
    }

    func create(name raw: String, color: String) throws -> TagRecord {
        try manager.write { db in
            let name = try Self.validatedName(raw, excluding: nil, db: db)
            let now = LedgerDateFormat.now()
            let order = try Int.fetchOne(db, sql: "SELECT COALESCE(MAX(sort_order), -1) + 1 FROM tags") ?? 0
            let tag = TagRecord(id: UUID().uuidString.lowercased(), name: name, color: color,
                                sortOrder: order, createdAt: now, updatedAt: now)
            try tag.insert(db)
            return tag
        }
    }

    @discardableResult
    func update(id: String, name raw: String, color: String) throws -> TagRecord {
        try manager.write { db in
            guard var tag = try TagRecord.fetchOne(db, key: id) else {
                throw LedgerError.notFound("标签不存在。")
            }
            tag.name = try Self.validatedName(raw, excluding: id, db: db)
            tag.color = color
            tag.updatedAt = LedgerDateFormat.now()
            try tag.update(db)
            return tag
        }
    }

    func delete(id: String) throws {
        try manager.write { db in
            guard let tag = try TagRecord.fetchOne(db, key: id) else {
                throw LedgerError.notFound("标签不存在。")
            }
            // transaction_tags and template_tags both cascade on tag delete.
            try tag.delete(db)
        }
    }

    func reorder(orderedIds: [String]) throws {
        try manager.write { db in
            let now = LedgerDateFormat.now()
            for (index, id) in orderedIds.enumerated() {
                try db.execute(sql: "UPDATE tags SET sort_order = ?, updated_at = ? WHERE id = ?",
                               arguments: [index, now, id])
            }
        }
    }

    private static func validatedName(_ raw: String, excluding: String?, db: Database) throws -> String {
        let name = raw.trimmed
        guard !name.isEmpty else { throw LedgerError.validation("请输入标签名称。") }
        guard name.count <= 20 else { throw LedgerError.validation("标签名称不能超过 20 个字。") }
        var sql = "SELECT COUNT(*) FROM tags WHERE name = ? COLLATE NOCASE"
        var arguments: [(any DatabaseValueConvertible)?] = [name]
        if let excluding {
            sql += " AND id <> ?"
            arguments.append(excluding)
        }
        if try Int.fetchOne(db, sql: sql, arguments: StatementArguments(arguments)) ?? 0 > 0 {
            throw LedgerError.validation("已存在名为「\(name)」的标签。")
        }
        return name
    }
}
