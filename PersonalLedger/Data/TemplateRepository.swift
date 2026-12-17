import Foundation
import GRDB

struct TemplateRepository {
    let manager: DatabaseManager

    func fetchAll() throws -> [TemplateDetails] {
        try manager.read { db in
            let rows = try TemplateRecord.fetchAll(db, sql: """
                SELECT * FROM templates ORDER BY is_active DESC, type ASC, sort_order ASC, name ASC
                """)
            return try Self.details(rows, db: db)
        }
    }

    func fetchActive(type: TransactionType? = nil) throws -> [TemplateDetails] {
        try manager.read { db in
            let rows: [TemplateRecord]
            if let type {
                rows = try TemplateRecord.fetchAll(db, sql: """
                    SELECT * FROM templates WHERE is_active = 1 AND type = ?
                    ORDER BY sort_order ASC, name ASC
                    """, arguments: [type.rawValue])
            } else {
                rows = try TemplateRecord.fetchAll(db, sql: """
                    SELECT * FROM templates WHERE is_active = 1 ORDER BY type ASC, sort_order ASC, name ASC
                    """)
            }
            return try Self.details(rows, db: db)
        }
    }

    func fetch(id: String) throws -> TemplateDetails? {
        try manager.read { db in
            guard let row = try TemplateRecord.fetchOne(db, key: id) else { return nil }
            return try Self.details([row], db: db).first
        }
    }

    @discardableResult
    func save(_ draft: TemplateDraft, editing id: String? = nil) throws -> TemplateDetails {
        try manager.write { db in
            let name = draft.name.trimmed
            guard !name.isEmpty else { throw LedgerError.validation("请输入模板名称。") }
            guard name.count <= 30 else { throw LedgerError.validation("模板名称不能超过 30 个字。") }
            if let amount = draft.amountMinor {
                guard amount > 0 else { throw LedgerError.validation("模板金额必须大于零。") }
                guard amount <= Money.maxMinor else { throw LedgerError.validation("模板金额超出允许范围。") }
            }
            if let categoryId = draft.categoryId {
                guard let category = try CategoryRecord.fetchOne(db, key: categoryId) else {
                    throw LedgerError.validation("模板引用的分类不存在。")
                }
                guard category.type == draft.type else {
                    throw LedgerError.validation("模板分类与收支类型不一致。")
                }
                try TransactionRepository.validateSelectable(category, db: db)
            }
            for tagId in draft.tagIds {
                guard try TagRecord.fetchOne(db, key: tagId) != nil else {
                    throw LedgerError.validation("模板引用的标签不存在。")
                }
            }

            let now = LedgerDateFormat.now()
            let template: TemplateRecord
            if let id {
                guard var existing = try TemplateRecord.fetchOne(db, key: id) else {
                    throw LedgerError.notFound("模板不存在，可能已被删除。")
                }
                existing.name = name
                existing.type = draft.type
                existing.amountMinor = draft.amountMinor
                existing.categoryId = draft.categoryId
                existing.defaultNote = draft.defaultNote.nilIfBlank
                existing.isActive = draft.isActive
                existing.updatedAt = now
                try existing.update(db)
                template = existing
            } else {
                let order = try Int.fetchOne(db, sql: "SELECT COALESCE(MAX(sort_order), -1) + 1 FROM templates") ?? 0
                template = TemplateRecord(
                    id: UUID().uuidString.lowercased(), name: name, type: draft.type,
                    amountMinor: draft.amountMinor, categoryId: draft.categoryId,
                    defaultNote: draft.defaultNote.nilIfBlank, sortOrder: order,
                    isActive: draft.isActive, createdAt: now, updatedAt: now
                )
                try template.insert(db)
            }
            try replaceTags(db, templateId: template.id, tagIds: draft.tagIds)
            return try Self.details([template], db: db).first ?? TemplateDetails(template: template, category: nil, tags: [])
        }
    }

    func delete(id: String) throws {
        try manager.write { db in
            guard let existing = try TemplateRecord.fetchOne(db, key: id) else {
                throw LedgerError.notFound("模板不存在，可能已被删除。")
            }
            try existing.delete(db)
        }
    }

    func setActive(id: String, isActive: Bool) throws {
        try manager.write { db in
            guard var template = try TemplateRecord.fetchOne(db, key: id) else {
                throw LedgerError.notFound("模板不存在。")
            }
            template.isActive = isActive
            template.updatedAt = LedgerDateFormat.now()
            try template.update(db)
        }
    }

    func reorder(orderedIds: [String]) throws {
        try manager.write { db in
            let now = LedgerDateFormat.now()
            for (index, id) in orderedIds.enumerated() {
                try db.execute(sql: "UPDATE templates SET sort_order = ?, updated_at = ? WHERE id = ?",
                               arguments: [index, now, id])
            }
        }
    }

    private func replaceTags(_ db: Database, templateId: String, tagIds: Set<String>) throws {
        try db.execute(sql: "DELETE FROM template_tags WHERE template_id = ?", arguments: [templateId])
        for tagId in tagIds.sorted() {
            try TemplateTagRecord(templateId: templateId, tagId: tagId).insert(db)
        }
    }

    private static func details(_ rows: [TemplateRecord], db: Database) throws -> [TemplateDetails] {
        guard !rows.isEmpty else { return [] }
        let categories = try CategoryRecord.fetchAll(db)
        let categoryById = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
        let tags = try TagRecord.fetchAll(db, sql: "SELECT * FROM tags ORDER BY sort_order, name")
        let tagById = Dictionary(uniqueKeysWithValues: tags.map { ($0.id, $0) })
        var tagsByTemplate: [String: [TagRecord]] = [:]
        let relationRows = try Row.fetchAll(
            db, sql: "SELECT tt.template_id, tt.tag_id FROM template_tags tt ORDER BY tt.tag_id"
        )
        for row in relationRows {
            let templateId: String = row["template_id"]
            let tagId: String = row["tag_id"]
            if let tag = tagById[tagId] { tagsByTemplate[templateId, default: []].append(tag) }
        }
        return rows.map { row in
            TemplateDetails(
                template: row,
                category: row.categoryId.flatMap { categoryById[$0] },
                tags: tagsByTemplate[row.id] ?? []
            )
        }
    }
}
