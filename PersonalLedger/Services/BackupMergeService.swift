import Foundation
import GRDB

enum BackupMergePolicy {
    case skipExisting
    case overwriteExisting
}

struct BackupMergePreview: Equatable {
    var selectedTransactions: Int
    var addedTransactions: Int
    var overwrittenTransactions: Int
    var skippedTransactions: Int
    var newCategories: Int
    var newTags: Int
    var newImportBatches: Int
    var selectedIncomeMinor: Int64
    var selectedExpenseMinor: Int64
    var unconvertedCount: Int
}

/// Selective merge restore. Unlike the historical full replacement, this path
/// never deletes data outside the selected range. It runs entirely inside one
/// GRDB write transaction after creating a full pre-merge safety backup.
enum BackupMergeService {
    private struct CategoryPathKey: Hashable {
        let type: TransactionType
        let parentID: String?
        let name: String
    }

    private struct Plan {
        var selected: [LedgerTransaction]
        var added: [LedgerTransaction]
        var overwritten: [LedgerTransaction]
        var skippedCount: Int
        var categoryMap: [String: String]
        var newCategories: [CategoryRecord]
        var tagMap: [String: String]
        var newTags: [TagRecord]
        var newImportBatches: [ImportBatchRecord]
        var preview: BackupMergePreview
    }

    // MARK: - Preview

    /// Read-only plan used by the confirmation screen. It never writes to the
    /// database or filesystem.
    static func preview(backup: LedgerBackup, scope: BackupExportScope,
                        policy: BackupMergePolicy, manager: DatabaseManager) throws -> BackupMergePreview {
        try manager.read { db in
            let currentCurrency = try String.fetchOne(
                db, sql: "SELECT currency FROM app_settings WHERE id = 1"
            ) ?? ""
            guard currentCurrency == backup.currency else {
                throw LedgerError.file("当前基准货币（\(currentCurrency)）与备份（\(backup.currency)）不一致。合并会混合不同基准的金额，已停止操作；请使用完整替换或换回同币种备份。")
            }
            return try makePlan(backup: backup, scope: scope, policy: policy, db: db).preview
        }
    }

    // MARK: - Merge

    @discardableResult
    static func merge(backup: LedgerBackup, scope: BackupExportScope,
                      policy: BackupMergePolicy, manager: DatabaseManager) throws -> RestoreResult {
        try LocalDataOperationGate.run {
            try mergeWithoutGate(backup: backup, scope: scope, policy: policy, manager: manager)
        }
    }

    private static func mergeWithoutGate(backup: LedgerBackup, scope: BackupExportScope,
                                         policy: BackupMergePolicy, manager: DatabaseManager) throws -> RestoreResult {
        try BackupService.validate(backup)
        guard backup.schemaVersion == Migrations.currentSchemaVersion else {
            throw LedgerError.file("选择性合并只支持当前 schema v7 的备份；更旧的备份请使用完整替换升级数据。")
        }
        if let problem = scope.validationProblem() {
            throw LedgerError.file(problem)
        }
        let currentCurrency = try manager.read { db in
            try String.fetchOne(db, sql: "SELECT currency FROM app_settings WHERE id = 1") ?? ""
        }
        guard currentCurrency == backup.currency else {
            throw LedgerError.file("当前基准货币（\(currentCurrency)）与备份（\(backup.currency)）不一致。合并会混合不同基准的金额，已停止操作；请使用完整替换或换回同币种备份。")
        }

        // Build the plan once before creating a safety copy so malformed or
        // unsupported input never leaves behind a partial operation.
        _ = try preview(backup: backup, scope: scope, policy: policy, manager: manager)

        let safetyURL = try BackupService.writeSafetyBackup(manager: manager)
        let iconStore = CategoryIconStore(manager: manager)
        let outcome = try manager.write { db -> Outcome in
            let plan = try makePlan(backup: backup, scope: scope, policy: policy, db: db)

            for category in plan.newCategories { try category.insert(db) }
            for tag in plan.newTags { try tag.insert(db) }
            for batch in plan.newImportBatches { try batch.insert(db) }

            // Copies path-referenced custom icons for newly created categories.
            for category in plan.newCategories {
                guard let filename = category.customIcon,
                      let iconData = (backup.categoryIcons ?? [:])[filename] else { continue }
                _ = try iconStore.saveIconData(iconData, filename: filename)
            }

            let applied = plan.added + plan.overwritten
            let addedIDs = Set(plan.added.map(\.id))
            let countBefore = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM transactions") ?? 0
            let backupLinksByTransaction = Dictionary(grouping: backup.transactionTags,
                                                      by: \.transactionId)
            let backupHistoryByTransaction = Dictionary(
                grouping: backup.transactionRateHistory ?? [], by: \.transactionId
            )

            for original in applied {
                var record = original
                record.categoryId = plan.categoryMap[original.categoryId] ?? original.categoryId
                if addedIDs.contains(record.id) {
                    try record.insert(db)
                } else {
                    try record.update(db)
                }

                // Overwriting replaces the backup-visible transaction fields
                // and its tag/rate-history children with the backup version.
                try db.execute(sql: "DELETE FROM transaction_tags WHERE transaction_id = ?",
                               arguments: [record.id])
                var mappedTagIDs = Set<String>()
                for link in backupLinksByTransaction[record.id] ?? [] {
                    let mapped = plan.tagMap[link.tagId] ?? link.tagId
                    mappedTagIDs.insert(mapped)
                }
                for tagID in mappedTagIDs.sorted() {
                    try TransactionTagRecord(transactionId: record.id, tagId: tagID).insert(db)
                }

                try db.execute(sql: "DELETE FROM transaction_rate_history WHERE transaction_id = ?",
                               arguments: [record.id])
                for history in backupHistoryByTransaction[record.id] ?? [] {
                    try history.insert(db)
                }
            }

            // Defensive: this operation may only add the planned rows and
            // overwrite existing IDs; no unrelated transaction may be removed.
            let countAfter = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM transactions") ?? -1
            guard countAfter == countBefore + plan.added.count else {
                throw LedgerError.file("合并计划不一致，已取消。")
            }
            let fkErrors = try Row.fetchAll(db, sql: "PRAGMA foreign_key_check")
            guard fkErrors.isEmpty else {
                throw LedgerError.file("合并后的数据引用校验失败，已回滚。")
            }
            let quickCheck = try String.fetchOne(db, sql: "PRAGMA quick_check") ?? ""
            guard quickCheck == "ok" else {
                throw LedgerError.file("合并后的数据引用校验失败，已回滚。")
            }
            return Outcome(preview: plan.preview)
        }

        let summary = L10n.localized(
            "新增 \(outcome.preview.addedTransactions) 笔，覆盖 \(outcome.preview.overwrittenTransactions) 笔，跳过 \(outcome.preview.skippedTransactions) 笔；新增分类 \(outcome.preview.newCategories) 个、标签 \(outcome.preview.newTags) 个。"
        )
        return RestoreResult(summary: summary, safetyBackupURL: safetyURL)
    }

    private struct Outcome {
        let preview: BackupMergePreview
    }

    // MARK: - Planning

    private static func makePlan(backup: LedgerBackup, scope rawScope: BackupExportScope,
                                 policy: BackupMergePolicy, db: Database) throws -> Plan {
        let scope = rawScope.normalized
        let selected = BackupScopeFilter.transactions(in: backup, matching: scope)
        let existingIDs = Set(try String.fetchAll(db, sql: "SELECT id FROM transactions"))
        let added = selected.filter { !existingIDs.contains($0.id) }
        let existingSelected = selected.filter { existingIDs.contains($0.id) }
        let overwritten = policy == .overwriteExisting ? existingSelected : []
        let skipped = selected.count - added.count - overwritten.count
        let toApply = added + overwritten
        let toApplyIDs = Set(toApply.map(\.id))

        // Only categories used by rows that will actually be inserted/updated
        // need to exist in the target ledger.
        let categoryBackupByID = Dictionary(uniqueKeysWithValues: backup.categories.map { ($0.id, $0) })
        var neededCategoryIDs = Set<String>()
        func addCategoryWithAncestors(_ id: String) throws {
            var current: String? = id
            while let cid = current {
                neededCategoryIDs.insert(cid)
                guard let category = categoryBackupByID[cid] else {
                    throw LedgerError.file("合并备份缺少交易引用的分类。")
                }
                current = category.parentId
            }
        }
        for tx in toApply { try addCategoryWithAncestors(tx.categoryId) }

        let categoryPlan = try resolveCategories(needed: neededCategoryIDs, backup: backup, db: db)
        // Enforce the leaf-only category invariant before any write:
        // 1) A merged transaction cannot land on a category that now has children
        //    in the live ledger (or will gain children from `categoryPlan.new`).
        // 2) A newly added child category cannot attach under an existing root
        //    that already has direct transactions in the live ledger.
        let existingParentsWithChildren = Set(
            try String.fetchAll(db, sql: "SELECT DISTINCT parent_id FROM categories WHERE parent_id IS NOT NULL")
        )
        let newParentsWithChildren = Set(categoryPlan.new.compactMap(\.parentId))
        let allParentsWithChildren = existingParentsWithChildren.union(newParentsWithChildren)
        for tx in toApply {
            let resolvedCategoryId = categoryPlan.map[tx.categoryId] ?? tx.categoryId
            if allParentsWithChildren.contains(resolvedCategoryId) {
                throw LedgerError.file("合并冲突：当前账本中的目标一级分类已包含二级分类，无法直接写入挂在一级分类上的历史账单。请先调整分类层级，或使用完整替换恢复。")
            }
        }
        if !newParentsWithChildren.isEmpty {
            let existingDirectTxCategories = Set(
                try String.fetchAll(db, sql: "SELECT DISTINCT category_id FROM transactions")
            )
            for parentId in newParentsWithChildren where existingDirectTxCategories.contains(parentId) {
                throw LedgerError.file("合并冲突：当前账本中的对应一级分类已有直属账单，不能再添加二级分类。请先整理该分类，或使用完整替换恢复。")
            }
        }
        let tagPlan = try resolveTags(backup: backup, toApplyIDs: toApplyIDs, db: db)
        let batchPlan = try resolveImportBatches(backup: backup, toApply: toApply, db: db)

        let preview = BackupMergePreview(
            selectedTransactions: selected.count,
            addedTransactions: added.count,
            overwrittenTransactions: overwritten.count,
            skippedTransactions: skipped,
            newCategories: categoryPlan.new.count,
            newTags: tagPlan.new.count,
            newImportBatches: batchPlan.count,
            selectedIncomeMinor: selected.filter { $0.type == .income }
                .reduce(Int64(0)) { $0 + ($1.statisticalBaseMinor ?? 0) },
            selectedExpenseMinor: selected.filter { $0.type == .expense }
                .reduce(Int64(0)) { $0 + ($1.statisticalBaseMinor ?? 0) },
            unconvertedCount: selected.filter { $0.statisticalBaseMinor == nil }.count
        )
        return Plan(selected: selected, added: added, overwritten: overwritten,
                    skippedCount: skipped, categoryMap: categoryPlan.map,
                    newCategories: categoryPlan.new, tagMap: tagPlan.map, newTags: tagPlan.new,
                    newImportBatches: batchPlan, preview: preview)
    }

    // MARK: - Referenced category / tag / batch resolution

    private static func resolveCategories(needed: Set<String>, backup: LedgerBackup,
                                          db: Database) throws -> (map: [String: String], new: [CategoryRecord]) {
        let backupByID = Dictionary(uniqueKeysWithValues: backup.categories.map { ($0.id, $0) })
        let current = try CategoryRecord.fetchAll(db)
        let currentByID = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })
        var usedIDs = Set(current.map(\.id))
        var rootLookup: [CategoryPathKey: String] = [:]
        var childLookup: [CategoryPathKey: String] = [:]
        for category in current {
            let key = CategoryPathKey(type: category.type, parentID: category.parentId, name: category.name)
            if category.parentId == nil { rootLookup[key] = category.id }
            else { childLookup[key] = category.id }
        }

        let neededRecords = needed.compactMap { backupByID[$0] }
            .sorted { ($0.parentId == nil ? 0 : 1, $0.sortOrder, $0.name) <
                      ($1.parentId == nil ? 0 : 1, $1.sortOrder, $1.name) }
        var map: [String: String] = [:]
        var new: [CategoryRecord] = []

        for category in neededRecords {
            if let existing = currentByID[category.id], existing.type == category.type {
                map[category.id] = existing.id
                continue
            }
            let parentID: String?
            if let sourceParent = category.parentId {
                guard let targetParent = map[sourceParent] else {
                    throw LedgerError.file("分类「\(category.displayName)」的父分类未能解析。")
                }
                parentID = targetParent
            } else {
                parentID = nil
            }
            let key = CategoryPathKey(type: category.type, parentID: parentID, name: category.name)
            if let existingID = parentID == nil ? rootLookup[key] : childLookup[key] {
                map[category.id] = existingID
                continue
            }
            let targetID: String
            if usedIDs.contains(category.id) {
                targetID = UUID().uuidString
            } else {
                targetID = category.id
            }
            usedIDs.insert(targetID)
            var record = category
            record.id = targetID
            record.parentId = parentID
            new.append(record)
            map[category.id] = targetID
            if parentID == nil { rootLookup[key] = targetID }
            else { childLookup[key] = targetID }
        }
        return (map, new)
    }

    private static func resolveTags(backup: LedgerBackup, toApplyIDs: Set<String>,
                                    db: Database) throws -> (map: [String: String], new: [TagRecord]) {
        let needed = Set(backup.transactionTags.filter { toApplyIDs.contains($0.transactionId) }
            .map(\.tagId))
        let backupByID = Dictionary(uniqueKeysWithValues: backup.tags.map { ($0.id, $0) })
        let current = try TagRecord.fetchAll(db)
        let currentByID = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })
        let currentByName = Dictionary(current.map { ($0.name.lowercased(), $0.id) },
                                       uniquingKeysWith: { first, _ in first })
        var usedIDs = Set(current.map(\.id))
        var map: [String: String] = [:]
        var new: [TagRecord] = []

        for sourceID in needed.sorted() {
            guard let source = backupByID[sourceID] else {
                throw LedgerError.file("合并备份缺少交易引用的标签。")
            }
            if currentByID[source.id] != nil {
                map[sourceID] = source.id
                continue
            }
            if let byName = currentByName[source.name.lowercased()] {
                map[sourceID] = byName
                continue
            }
            let targetID = usedIDs.contains(source.id) ? UUID().uuidString : source.id
            usedIDs.insert(targetID)
            var record = source
            record.id = targetID
            new.append(record)
            map[sourceID] = targetID
        }
        return (map, new)
    }

    private static func resolveImportBatches(backup: LedgerBackup, toApply: [LedgerTransaction],
                                             db: Database) throws -> [ImportBatchRecord] {
        let needed = Set(toApply.compactMap(\.importBatchId))
        let existing = Set(try String.fetchAll(db, sql: "SELECT id FROM import_batches"))
        let byID = Dictionary(uniqueKeysWithValues: backup.importBatches.map { ($0.id, $0) })
        var new: [ImportBatchRecord] = []
        for id in needed.sorted() where !existing.contains(id) {
            guard let batch = byID[id] else {
                throw LedgerError.file("合并备份缺少交易引用的导入批次。")
            }
            new.append(batch)
        }
        return new
    }
}
