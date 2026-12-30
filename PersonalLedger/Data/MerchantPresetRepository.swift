import Foundation
import GRDB

/// Quick-pick merchant/object names used by the entry merchant field.
struct MerchantPresetRepository {
    let manager: DatabaseManager

    func fetchAll() throws -> [MerchantPresetRecord] {
        try manager.read { db in try Self.loadAll(db) }
    }

    func fetchAllAsync() async throws -> [MerchantPresetRecord] {
        try await manager.read { db in try Self.loadAll(db) }
    }

    func countAsync() async throws -> Int {
        try await manager.read { db in try MerchantPresetRecord.fetchCount(db) }
    }

    private static func loadAll(_ db: Database) throws -> [MerchantPresetRecord] {
        try MerchantPresetRecord.fetchAll(
            db, sql: "SELECT * FROM merchant_presets ORDER BY sort_order ASC, name ASC"
        )
    }

    @discardableResult
    func save(name rawName: String, editing id: String? = nil) throws -> MerchantPresetRecord {
        try manager.write { db in
            let name = try Self.validatedName(rawName, excluding: id, db: db)
            let now = LedgerDateFormat.now()
            if let id {
                guard var preset = try MerchantPresetRecord.fetchOne(db, key: id) else {
                    throw LedgerError.notFound("常用商户不存在。")
                }
                preset.name = name
                preset.updatedAt = now
                try preset.update(db)
                return preset
            }
            let order = try Int.fetchOne(
                db, sql: "SELECT COALESCE(MAX(sort_order), -1) + 1 FROM merchant_presets"
            ) ?? 0
            let preset = MerchantPresetRecord(
                id: UUID().uuidString.lowercased(), name: name, sortOrder: order,
                createdAt: now, updatedAt: now
            )
            try preset.insert(db)
            return preset
        }
    }

    func delete(id: String) throws {
        try manager.write { db in
            guard let preset = try MerchantPresetRecord.fetchOne(db, key: id) else {
                throw LedgerError.notFound("常用商户不存在。")
            }
            try preset.delete(db)
        }
    }

    func reorder(orderedIds: [String]) throws {
        try manager.write { db in
            let now = LedgerDateFormat.now()
            let all = try MerchantPresetRecord.fetchAll(
                db, sql: "SELECT * FROM merchant_presets ORDER BY sort_order ASC, name ASC"
            )
            let byId = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
            let visible = orderedIds.compactMap { byId[$0] }
            let visibleIds = Set(orderedIds)
            var iterator = visible.makeIterator()
            let merged = all.map { visibleIds.contains($0.id) ? (iterator.next() ?? $0) : $0 }
            for (index, preset) in merged.enumerated() {
                try db.execute(
                    sql: "UPDATE merchant_presets SET sort_order = ?, updated_at = ? WHERE id = ?",
                    arguments: [index, now, preset.id]
                )
            }
        }
    }

    private static func validatedName(_ raw: String, excluding: String?, db: Database) throws -> String {
        let name = raw.trimmed
        guard !name.isEmpty else { throw LedgerError.validation("请输入商户 / 对象名称。") }
        guard name.count <= 30 else { throw LedgerError.validation("商户 / 对象名称不能超过 30 个字。") }
        var sql = "SELECT COUNT(*) FROM merchant_presets WHERE name = ? COLLATE NOCASE"
        var arguments: [(any DatabaseValueConvertible)?] = [name]
        if let excluding {
            sql += " AND id <> ?"
            arguments.append(excluding)
        }
        if try Int.fetchOne(db, sql: sql, arguments: StatementArguments(arguments)) ?? 0 > 0 {
            throw LedgerError.validation("已存在常用商户「\(name)」。")
        }
        return name
    }
}
