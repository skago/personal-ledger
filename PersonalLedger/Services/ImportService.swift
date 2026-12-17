import Foundation
import GRDB

struct ImportService {
    let manager: DatabaseManager

    func recentBatches(limit: Int = 5) throws -> [ImportBatchRecord] {
        try manager.read { db in
            try ImportBatchRecord.fetchAll(
                db,
                sql: "SELECT * FROM import_batches ORDER BY imported_at DESC, id DESC LIMIT ?",
                arguments: [max(1, limit)]
            )
        }
    }

    // MARK: - Analyze

    /// Parses, validates, plans category creation/mapping and flags suspected
    /// duplicates without writing a single row. Safe to call repeatedly as the
    /// user adjusts column or category mapping.
    func analyze(table: TabularFile,
                 mapping: ImportColumnMapping,
                 categoryChoices: [String: ImportCategoryChoice] = [:]) throws -> ImportAnalysis {
        guard mapping.date != nil, mapping.type != nil, mapping.amount != nil else {
            throw LedgerError.validation("请先映射日期、收支类型和金额这三个必填字段。")
        }
        let mapped = mapping.mappedColumns
        guard Set(mapped).count == mapped.count else {
            throw LedgerError.validation("同一列不能同时映射到多个字段，请调整字段映射。")
        }
        for column in mapped where !table.headers.contains(column) {
            throw LedgerError.validation("找不到映射的列「\(column)」，请重新选择。")
        }
        return try manager.read { db in
            try Self.analyze(table: table, mapping: mapping, choices: categoryChoices, db: db)
        }
    }

    static func analyze(table: TabularFile,
                        mapping: ImportColumnMapping,
                        choices: [String: ImportCategoryChoice],
                        db: Database) throws -> ImportAnalysis {
        let headerIndex = Dictionary(uniqueKeysWithValues: table.headers.enumerated().map { ($0.element, $0.offset) })
        let dateIndex = mapping.date.flatMap { headerIndex[$0] }
        let typeIndex = mapping.type.flatMap { headerIndex[$0] }
        let amountIndex = mapping.amount.flatMap { headerIndex[$0] }
        guard let dateIndex, let typeIndex, let amountIndex else {
            throw LedgerError.validation("字段映射与文件表头不一致，请重新选择。")
        }
        let categoryIndex = mapping.category.flatMap { headerIndex[$0] }
        let subcategoryIndex = mapping.subcategory.flatMap { headerIndex[$0] }
        let merchantIndex = mapping.merchant.flatMap { headerIndex[$0] }
        let noteIndex = mapping.note.flatMap { headerIndex[$0] }
        let tagsIndex = mapping.tags.flatMap { headerIndex[$0] }
        let sourceIndex = mapping.sourceId.flatMap { headerIndex[$0] }

        struct ParsedRow {
            let rowNumber: Int
            let type: TransactionType
            let amountMinor: Int64
            let date: String
            let pathNames: [String]
            let categoryKey: String
            let merchant: String?
            let note: String?
            let tagNames: [String]
            let sourceRecordId: String?
        }

        var parsed: [ParsedRow] = []
        var issues: [ImportIssue] = []

        func value(_ row: [String], _ index: Int?) -> String {
            guard let index, index < row.count else { return "" }
            return row[index].trimmed
        }

        for (offset, row) in table.rows.enumerated() {
            let rowNumber = offset + 1
            let dateRaw = value(row, dateIndex)
            guard let date = DateOnly(string: dateRaw) else {
                issues.append(ImportIssue(rowNumber: rowNumber, kind: "日期格式无法识别",
                                          message: "日期为空或无法识别", rawValue: dateRaw))
                continue
            }
            let amountRaw = value(row, amountIndex)
            guard let amount = Money.parse(amountRaw, allowFormatting: true), amount > 0 else {
                issues.append(ImportIssue(rowNumber: rowNumber, kind: "金额为空或无效",
                                          message: "金额必须为大于零的合法数字", rawValue: amountRaw))
                continue
            }
            let typeRaw = value(row, typeIndex)
            if let unsupported = unsupportedType(typeRaw) {
                issues.append(ImportIssue(rowNumber: rowNumber, kind: "不支持的账单类型",
                                          message: "暂不支持「\(unsupported)」，不会写入普通账单", rawValue: typeRaw))
                continue
            }
            guard let type = parseType(typeRaw) else {
                issues.append(ImportIssue(rowNumber: rowNumber, kind: "收支类型无法识别",
                                          message: "无法识别收支类型，仅支持收入/支出", rawValue: typeRaw))
                continue
            }

            let categoryRaw = value(row, categoryIndex)
            let subcategoryRaw = value(row, subcategoryIndex)
            let path = normalizeCategoryPath(category: categoryRaw, subcategory: subcategoryRaw)
            let key = categoryKey(type: type, pathNames: path)
            let tags = parseTags(value(row, tagsIndex))
            parsed.append(ParsedRow(
                rowNumber: rowNumber, type: type, amountMinor: amount, date: date.string,
                pathNames: path, categoryKey: key,
                merchant: value(row, merchantIndex).nilIfBlank,
                note: value(row, noteIndex).nilIfBlank,
                tagNames: tags,
                sourceRecordId: value(row, sourceIndex).nilIfBlank
            ))
        }

        // Planning uses the current database state plus planned category uses.
        let existingCategories = try CategoryRecord.fetchAll(db)
        var categories = existingCategories
        var transactionRefs: [String: Int] = [:]
        let txRefRows = try Row.fetchAll(db, sql: "SELECT category_id, COUNT(*) AS n FROM transactions GROUP BY category_id")
        for row in txRefRows { transactionRefs[row["category_id"]] = row["n"] }
        var grouped: [String: (type: TransactionType, path: [String], count: Int)] = [:]
        for row in parsed {
            if var existing = grouped[row.categoryKey] {
                existing.count += 1
                grouped[row.categoryKey] = existing
            } else {
                grouped[row.categoryKey] = (row.type, row.pathNames, 1)
            }
        }
        // Child paths are planned before parent-only paths, so a newly converted
        // parent cannot accidentally be reused as a leaf.
        let planOrder = grouped.keys.sorted { lhs, rhs in
            let leftCount = grouped[lhs]?.path.count ?? 0
            let rightCount = grouped[rhs]?.path.count ?? 0
            if leftCount != rightCount { return leftCount > rightCount }
            return lhs < rhs
        }
        var categoriesToCreate: [CategoryRecord] = []
        var targetIds: [String: String] = [:]
        var resolutionLabels: [String: String] = [:]
        let now = LedgerDateFormat.now()

        func systemId(_ type: TransactionType) -> String {
            type == .income ? SeedData.systemIncomeCategoryId : SeedData.systemExpenseCategoryId
        }
        func hasChildren(_ id: String) -> Bool { categories.contains { $0.parentId == id } }
        func isSelectable(_ category: CategoryRecord) -> Bool {
            guard category.isActive, !hasChildren(category.id) else { return false }
            if let parentId = category.parentId {
                return categories.first(where: { $0.id == parentId })?.isActive == true
            }
            return true
        }
        func exactLeaf(type: TransactionType, path: [String]) -> CategoryRecord? {
            guard !path.isEmpty else { return nil }
            if path.count == 1 {
                return categories.first {
                    $0.type == type && $0.parentId == nil && $0.name == path[0] && !hasChildren($0.id)
                }
            }
            if path.count == 2, let root = categories.first(where: {
                $0.type == type && $0.parentId == nil && $0.name == path[0]
            }) {
                return categories.first {
                    $0.type == type && $0.parentId == root.id && $0.name == path[1] && !hasChildren($0.id)
                }
            }
            return nil
        }
        func nextSortOrder(type: TransactionType, parentId: String?) -> Int {
            let siblings = categories.filter { $0.type == type && $0.parentId == parentId }
            return (siblings.map(\.sortOrder).max() ?? -1) + 1
        }
        func pathLabel(_ path: [String]) -> String {
            path.isEmpty ? "未填写分类" : path.joined(separator: " / ")
        }
        func displayPath(_ category: CategoryRecord) -> [String] {
            if let parentId = category.parentId,
               let parent = categories.first(where: { $0.id == parentId }) {
                return [parent.name, category.name]
            }
            return [category.name]
        }
        func use(_ category: CategoryRecord, label: String?, count: Int) -> (String, String) {
            transactionRefs[category.id, default: 0] += count
            return (category.id, "\(label ?? pathLabel(displayPath(category)))（已有）")
        }

        for key in planOrder {
            guard let group = grouped[key] else { continue }
            let type = group.type
            let path = group.path
            let choice = choices[key] ?? .auto
            let system = systemId(type)
            let applyUncategorized: (String) -> Void = { reason in
                targetIds[key] = system
                resolutionLabels[key] = "待分类（\(reason)）"
            }

            if path.isEmpty {
                applyUncategorized("未提供分类")
                continue
            }
            switch choice {
            case .uncategorized:
                applyUncategorized("用户选择")
                continue
            case .existing(let id):
                if let category = categories.first(where: { $0.id == id }),
                   category.type == type, !hasChildren(category.id), !category.isSystem {
                    let result = use(category, label: pathLabel(displayPath(category)), count: group.count)
                    targetIds[key] = result.0
                    resolutionLabels[key] = result.1
                } else {
                    applyUncategorized("所选分类无效")
                }
                continue
            case .auto, .create:
                break
            }

            if let existing = exactLeaf(type: type, path: path),
               isSelectable(existing),
               choice == .auto || choice == .create {
                let result = use(existing, label: pathLabel(displayPath(existing)), count: group.count)
                targetIds[key] = result.0
                resolutionLabels[key] = result.1
                continue
            }

            guard choice == .create else {
                applyUncategorized("未匹配到同名有效分类")
                continue
            }

            // Explicit "create" request. It must never silently create duplicate
            // same-name siblings; such conflicts fall back to 待分类 and are shown.
            guard path.count <= 2,
                  path.allSatisfy({ !$0.isEmpty && $0.count <= 30 }) else {
                applyUncategorized("名称无法作为分类")
                continue
            }
            if path.count == 1 {
                let name = path[0]
                if categories.contains(where: { $0.type == type && $0.parentId == nil && $0.name == name }) {
                    applyUncategorized("同名分类已存在")
                    continue
                }
                let new = CategoryRecord(
                    id: UUID().uuidString.lowercased(), name: name, type: type, parentId: nil,
                    icon: "tag.fill", color: SeedData.categoryColors[categoriesToCreate.count % SeedData.categoryColors.count],
                    sortOrder: nextSortOrder(type: type, parentId: nil), isActive: true, isSystem: false,
                    createdAt: now, updatedAt: now
                )
                categories.append(new)
                categoriesToCreate.append(new)
                let result = use(new, label: nil, count: group.count)
                targetIds[key] = result.0
                resolutionLabels[key] = "\(name)（将新建）"
                continue
            }

            let rootName = path[0]
            let childName = path[1]
            var root = categories.first { $0.type == type && $0.parentId == nil && $0.name == rootName }
            if let existingRoot = root {
                guard existingRoot.isActive, !existingRoot.isSystem,
                      existingRoot.type == type, existingRoot.parentId == nil else {
                    applyUncategorized("同名一级分类不可用")
                    continue
                }
                if hasChildren(existingRoot.id) {
                    if categories.contains(where: { $0.parentId == existingRoot.id && $0.name == childName }) {
                        applyUncategorized("同名二级分类已存在")
                        continue
                    }
                } else {
                    let blockedByTransactions = transactionRefs[existingRoot.id, default: 0] > 0
                    guard !blockedByTransactions else {
                        applyUncategorized("一级分类已有引用，不能添加子分类")
                        continue
                    }
                }
            } else {
                let newRoot = CategoryRecord(
                    id: UUID().uuidString.lowercased(), name: rootName, type: type, parentId: nil,
                    icon: "tag.fill", color: SeedData.categoryColors[categoriesToCreate.count % SeedData.categoryColors.count],
                    sortOrder: nextSortOrder(type: type, parentId: nil), isActive: true, isSystem: false,
                    createdAt: now, updatedAt: now
                )
                categories.append(newRoot)
                categoriesToCreate.append(newRoot)
                root = newRoot
            }
            guard let root else {
                applyUncategorized("无法创建一级分类")
                continue
            }
            if categories.contains(where: { $0.parentId == root.id && $0.name == childName }) {
                applyUncategorized("同名二级分类已存在")
                continue
            }
            let newChild = CategoryRecord(
                id: UUID().uuidString.lowercased(), name: childName, type: type, parentId: root.id,
                icon: "tag.fill", color: root.color,
                sortOrder: nextSortOrder(type: type, parentId: root.id), isActive: true, isSystem: false,
                createdAt: now, updatedAt: now
            )
            categories.append(newChild)
            categoriesToCreate.append(newChild)
            let result = use(newChild, label: nil, count: group.count)
            targetIds[key] = result.0
            resolutionLabels[key] = "\(rootName) / \(childName)（将新建）"
        }

        // Duplicate detection is intentionally non-destructive and uses source IDs
        // first, then a content fingerprint including normalized category path.
        let existingSourceIds = Set(try String.fetchAll(
            db, sql: "SELECT source_record_id FROM transactions WHERE source_record_id IS NOT NULL"
        ))
        var existingFingerprints: [String] = []
        let existingRows = try Row.fetchAll(db, sql: """
            SELECT t.transaction_date, t.type, t.amount_minor, t.merchant, t.note,
                   c.name AS category_name, p.name AS parent_name
            FROM transactions t
            JOIN categories c ON c.id = t.category_id
            LEFT JOIN categories p ON p.id = c.parent_id
            """)
        for row in existingRows {
            let parentName: String? = row["parent_name"]
            let categoryName: String = row["category_name"]
            let path = parentName.map { [$0, categoryName] } ?? [categoryName]
            let fingerprint = Self.fingerprint(date: row["transaction_date"],
                                               type: row["type"],
                                               amountMinor: row["amount_minor"],
                                               path: path,
                                               merchant: row["merchant"],
                                               note: row["note"])
            existingFingerprints.append(fingerprint)
        }
        let existingFingerprintSet = Set(existingFingerprints)
        var seenSources = Set<String>()
        var seenFingerprints = Set<String>()
        var candidates: [ImportCandidate] = []
        for row in parsed {
            var duplicateReason: String?
            if let source = row.sourceRecordId {
                if existingSourceIds.contains(source) {
                    duplicateReason = "已存在相同来源记录 ID"
                } else if seenSources.contains(source) {
                    duplicateReason = "文件内来源记录 ID 重复"
                } else {
                    seenSources.insert(source)
                }
            } else {
                let fingerprint = Self.fingerprint(
                    date: row.date, type: row.type.rawValue, amountMinor: row.amountMinor,
                    path: row.pathNames, merchant: row.merchant, note: row.note
                )
                if existingFingerprintSet.contains(fingerprint) {
                    duplicateReason = "与已有账单的日期、类型、金额、分类、商户、备注相同"
                } else if seenFingerprints.contains(fingerprint) {
                    duplicateReason = "文件内疑似重复"
                } else {
                    seenFingerprints.insert(fingerprint)
                }
            }
            candidates.append(ImportCandidate(
                rowNumber: row.rowNumber, type: row.type, amountMinor: row.amountMinor,
                transactionDate: row.date, pathNames: row.pathNames, categoryKey: row.categoryKey,
                merchant: row.merchant, note: row.note, tagNames: row.tagNames,
                sourceRecordId: row.sourceRecordId,
                isDuplicate: duplicateReason != nil, duplicateReason: duplicateReason,
                categoryChoice: choices[row.categoryKey] ?? .auto
            ))
        }

        let prompts: [ImportCategoryPrompt] = grouped.keys.sorted().compactMap { key in
            guard let group = grouped[key] else { return nil }
            return ImportCategoryPrompt(
                key: key, type: group.type, pathNames: group.path, count: group.count,
                choice: choices[key] ?? .auto,
                resolutionLabel: resolutionLabels[key] ?? "待分类"
            )
        }

        let existingTagNames = Set(try TagRecord.fetchAll(db).map { $0.name.lowercased() })
        var seenTagNames = Set<String>()
        var newTagNames: [String] = []
        for row in parsed {
            for name in row.tagNames where !existingTagNames.contains(name.lowercased()) {
                let lower = name.lowercased()
                if seenTagNames.insert(lower).inserted { newTagNames.append(name) }
            }
        }

        return ImportAnalysis(
            table: table, mapping: mapping, totalRowCount: table.rows.count,
            validRows: candidates, issues: issues, prompts: prompts,
            categoriesToCreate: categoriesToCreate, categoryTargetByKey: targetIds,
            newTagNames: newTagNames
        )
    }

    // MARK: - Execute

    /// Writes the already-previewed plan in a single transaction. Any failure
    /// rolls back the import batch, new categories, tags and bills together.
    func execute(_ analysis: ImportAnalysis,
                 skippingDuplicates: Bool,
                 excludingInvalid: Bool) throws -> ImportReport {
        guard excludingInvalid || analysis.issues.isEmpty else {
            throw LedgerError.validation("请先确认排除 \(analysis.issues.count) 条异常记录，再继续导入。")
        }
        let rows = analysis.validRows.filter { !skippingDuplicates || !$0.isDuplicate }
        guard !rows.isEmpty else {
            throw LedgerError.validation("没有可导入的账单。")
        }
        let skippedDuplicates = analysis.skippedDuplicateCount(skippingDuplicates: skippingDuplicates)
        return try manager.write { db in
            let now = LedgerDateFormat.now()
            let batchId = UUID().uuidString.lowercased()
            let batch = ImportBatchRecord(
                id: batchId, source: analysis.table.format.rawValue.uppercased(),
                fileName: analysis.table.fileName, importedAt: now,
                totalCount: analysis.totalRowCount, importedCount: rows.count,
                skippedDuplicateCount: skippedDuplicates, errorCount: analysis.invalidCount,
                resultSummary: nil
            )
            try batch.insert(db)
            for category in analysis.categoriesToCreate {
                try category.insert(db)
            }
            var tags = try TagRecord.fetchAll(db)
            var tagsByName = Dictionary(uniqueKeysWithValues: tags.map { ($0.name.lowercased(), $0) })
            var nextTagOrder = (tags.map(\.sortOrder).max() ?? -1) + 1
            var createdTagCount = 0

            for row in rows {
                guard let categoryId = analysis.categoryTargetByKey[row.categoryKey],
                      let category = try CategoryRecord.fetchOne(db, key: categoryId),
                      category.type == row.type else {
                    throw LedgerError.validation("分类映射已经失效，请重新检查导入预览。")
                }
                let childCount = try Int.fetchOne(
                    db, sql: "SELECT COUNT(*) FROM categories WHERE parent_id = ?", arguments: [category.id]
                ) ?? 0
                guard childCount == 0 else {
                    throw LedgerError.validation("导入目标不能是包含子分类的一级分类，请重新检查分类映射。")
                }
                var tagIds: [String] = []
                for name in row.tagNames {
                    let lower = name.lowercased()
                    if let existing = tagsByName[lower] {
                        tagIds.append(existing.id)
                    } else {
                        let tag = TagRecord(
                            id: UUID().uuidString.lowercased(), name: name,
                            color: SeedData.tagColors[createdTagCount % SeedData.tagColors.count],
                            sortOrder: nextTagOrder, createdAt: now, updatedAt: now
                        )
                        try tag.insert(db)
                        tags.append(tag)
                        tagsByName[lower] = tag
                        nextTagOrder += 1
                        createdTagCount += 1
                        tagIds.append(tag.id)
                    }
                }
                let transaction = LedgerTransaction(
                    id: UUID().uuidString.lowercased(), type: row.type,
                    amountMinor: row.amountMinor, transactionDate: row.transactionDate,
                    categoryId: category.id, merchant: row.merchant, note: row.note,
                    createdAt: now, updatedAt: now, importBatchId: batchId,
                    sourceRecordId: row.sourceRecordId
                )
                try transaction.insert(db)
                for tagId in Set(tagIds) {
                    try TransactionTagRecord(transactionId: transaction.id, tagId: tagId).insert(db)
                }
            }
            let summary = "导入 \(rows.count) 笔；跳过疑似重复 \(skippedDuplicates) 条；排除异常 \(analysis.invalidCount) 条；新建分类 \(analysis.categoriesToCreate.count) 个；新建标签 \(createdTagCount) 个"
            var completedBatch = batch
            completedBatch.resultSummary = summary
            try completedBatch.update(db)
            return ImportReport(
                batchId: batchId, totalRowCount: analysis.totalRowCount,
                importedCount: rows.count, skippedDuplicateCount: skippedDuplicates,
                invalidCount: analysis.invalidCount,
                createdCategoryCount: analysis.categoriesToCreate.count,
                createdTagCount: createdTagCount, issues: analysis.issues,
                fileName: analysis.table.fileName
            )
        }
    }

    // MARK: - Value parsing helpers

    static func categoryKey(type: TransactionType, pathNames: [String]) -> String {
        (["category", type.rawValue] + pathNames.map { $0.trimmed }).joined(separator: "\u{1F}")
    }

    static func normalizeCategoryPath(category: String, subcategory: String) -> [String] {
        let categoryValue = category.trimmed
        let subValue = subcategory.trimmed
        if !categoryValue.isEmpty && !subValue.isEmpty { return [categoryValue, subValue] }
        if !categoryValue.isEmpty {
            let separators = CharacterSet(charactersIn: "/／>＞")
            let parts = categoryValue.components(separatedBy: separators)
                .map { $0.trimmed }.filter { !$0.isEmpty }
            return Array(parts.prefix(2))
        }
        if !subValue.isEmpty {
            let separators = CharacterSet(charactersIn: "/／>＞")
            let parts = subValue.components(separatedBy: separators)
                .map { $0.trimmed }.filter { !$0.isEmpty }
            return Array(parts.prefix(2))
        }
        return []
    }

    static func parseType(_ raw: String) -> TransactionType? {
        let value = raw.lowercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\t", with: "")
            .trimmed
        switch value {
        case "收入", "income", "in", "收", "入", "i", "+":
            return .income
        case "支出", "expense", "out", "支", "出", "o", "-":
            return .expense
        default:
            return nil
        }
    }

    static func unsupportedType(_ raw: String) -> String? {
        let value = raw.lowercased().replacingOccurrences(of: " ", with: "")
        let unsupported = ["转账", "借贷", "还款", "借入", "借出", "信用卡还款", "transfer", "loan", "repay", "borrow", "lend"]
        if let match = unsupported.first(where: { value.contains($0) }) { return match }
        return nil
    }

    static func parseTags(_ raw: String) -> [String] {
        let separators = CharacterSet(charactersIn: ",，;；|、")
        let parts = raw.components(separatedBy: separators).map { $0.trimmed }.filter { !$0.isEmpty }
        var seen = Set<String>()
        return parts.filter { seen.insert($0.lowercased()).inserted }
    }

    static func fingerprint(date: String, type: String, amountMinor: Int64,
                            path: [String], merchant: String?, note: String?) -> String {
        [
            date.trimmed,
            type.lowercased(),
            String(amountMinor),
            path.map { $0.trimmed.lowercased() }.joined(separator: "/"),
            (merchant ?? "").trimmed.lowercased(),
            (note ?? "").trimmed.lowercased()
        ].joined(separator: "\u{1F}")
    }
}
