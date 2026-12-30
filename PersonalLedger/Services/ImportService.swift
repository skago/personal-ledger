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
                 categoryChoices: [String: ImportCategoryChoice] = [:],
                 defaultCurrency: String? = nil) throws -> ImportAnalysis {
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
            try Self.analyze(table: table, mapping: mapping, choices: categoryChoices,
                             defaultCurrency: defaultCurrency, db: db)
        }
    }

    static func analyze(table: TabularFile,
                        mapping: ImportColumnMapping,
                        choices: [String: ImportCategoryChoice],
                        defaultCurrency: String? = nil,
                        db: Database) throws -> ImportAnalysis {
        // TabularFile.make now guarantees unique headers. Keep a non-crashing
        // fallback for defensively handling a manually constructed table:
        // duplicate user input must never trigger Dictionary's fatal error.
        let headerIndex = Dictionary(table.headers.enumerated().map { ($0.element, $0.offset) },
                                     uniquingKeysWith: { first, _ in first })
        let dateIndex = mapping.date.flatMap { headerIndex[$0] }
        let typeIndex = mapping.type.flatMap { headerIndex[$0] }
        let amountIndex = mapping.amount.flatMap { headerIndex[$0] }
        guard let dateIndex, let typeIndex, let amountIndex else {
            throw LedgerError.validation("字段映射与文件表头不一致，请重新选择。")
        }
        let currencyIndex = mapping.currency.flatMap { headerIndex[$0] }
        let baseCurrencyIndex = mapping.baseCurrency.flatMap { headerIndex[$0] }
        let baseAmountIndex = mapping.baseAmount.flatMap { headerIndex[$0] }
        let exchangeRateIndex = mapping.exchangeRate.flatMap { headerIndex[$0] }
        let conversionStatusIndex = mapping.conversionStatus.flatMap { headerIndex[$0] }
        let categoryIndex = mapping.category.flatMap { headerIndex[$0] }
        let subcategoryIndex = mapping.subcategory.flatMap { headerIndex[$0] }
        let merchantIndex = mapping.merchant.flatMap { headerIndex[$0] }
        let noteIndex = mapping.note.flatMap { headerIndex[$0] }
        let tagsIndex = mapping.tags.flatMap { headerIndex[$0] }
        let sourceIndex = mapping.sourceId.flatMap { headerIndex[$0] }
        let recordIndex = mapping.recordId.flatMap { headerIndex[$0] }

        // Schema v7 requires an original currency for every row. A missing
        // currency column must be resolved by an explicit choice from the UI;
        // the caller-provided default is only used for that unambiguous case.
        let ledgerBase = CurrencyCatalog.normalizedCode(
            (try String.fetchOne(db, sql: "SELECT currency FROM app_settings WHERE id = 1")) ?? CurrencyDisplay.baseCurrency
        )
        let fallbackRaw = (defaultCurrency ?? ledgerBase).trimmed.uppercased()
        guard CurrencyCatalog.isValidCode(fallbackRaw) else {
            throw LedgerError.validation("请选择有效的默认币种。")
        }
        let fallbackCurrency = fallbackRaw
        let ledgerStateToken = try Self.ledgerStateToken(db: db)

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
            let recordId: String?
            let originalCurrency: String
            let baseCurrency: String
            let baseAmountMinor: Int64?
            let exchangeRate: String?
            let conversionStatus: String
        }

        var parsed: [ParsedRow] = []
        var issues: [ImportIssue] = []

        func value(_ row: [String], _ index: Int?) -> String {
            guard let index, index < row.count else { return "" }
            // Undo the spreadsheet-formula protection before text is stored.
            return CSVCodec.restoreSpreadsheetText(row[index]).trimmed
        }

        func statusValue(_ raw: String) -> String? {
            switch raw.lowercased().replacingOccurrences(of: " ", with: "") {
            case "converted", "已换算", "已折算", "true", "yes", "1":
                return "converted"
            case "unconverted", "未换算", "未折算", "false", "no", "0":
                return "unconverted"
            default:
                return nil
            }
        }

        for (offset, row) in table.rows.enumerated() {
            let rowNumber = offset + 1
            let dateRaw = value(row, dateIndex)
            guard let date = DateOnly(string: dateRaw) else {
                issues.append(ImportIssue(rowNumber: rowNumber, kind: "日期格式无法识别",
                                          message: "日期为空或无法识别", rawValue: dateRaw))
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

            let currencyRaw = value(row, currencyIndex)
            let originalCurrency: String
            if currencyIndex != nil {
                guard !currencyRaw.isEmpty else {
                    issues.append(ImportIssue(rowNumber: rowNumber, kind: "原始币种为空",
                                              message: "已映射币种列，但这一行没有币种；不会猜测默认币种", rawValue: currencyRaw))
                    continue
                }
                let code = currencyRaw.uppercased()
                guard CurrencyCatalog.isValidCode(code) else {
                    issues.append(ImportIssue(rowNumber: rowNumber, kind: "币种无法识别",
                                              message: "币种必须为有效的三位 ISO 4217 代码", rawValue: currencyRaw))
                    continue
                }
                originalCurrency = code
            } else {
                originalCurrency = fallbackCurrency
            }

            let amountRaw = value(row, amountIndex)
            let amount: Int64
            do {
                amount = try CSVAmountParser.parse(
                    amountRaw,
                    fractionDigits: CurrencyCatalog.fractionDigits(for: originalCurrency)
                )
            } catch {
                issues.append(ImportIssue(rowNumber: rowNumber, kind: "原始金额无效",
                                          message: error.localizedDescription, rawValue: amountRaw,
                                          field: "原始金额"))
                continue
            }

            let baseCurrencyRaw = value(row, baseCurrencyIndex)
            var baseCurrency = ledgerBase
            if !baseCurrencyRaw.isEmpty {
                let code = baseCurrencyRaw.uppercased()
                guard CurrencyCatalog.isValidCode(code) else {
                    issues.append(ImportIssue(rowNumber: rowNumber, kind: "基准币种无法识别",
                                              message: "基准币种必须为有效的三位 ISO 4217 代码", rawValue: baseCurrencyRaw))
                    continue
                }
                baseCurrency = code
            }
            guard baseCurrency == ledgerBase else {
                issues.append(ImportIssue(rowNumber: rowNumber, kind: "基准币种不一致",
                                          message: "文件基准币种 \(baseCurrency) 与当前账本 \(ledgerBase) 不一致；请先使用同一基准币种，避免混算", rawValue: baseCurrencyRaw))
                continue
            }

            let baseAmountRaw = value(row, baseAmountIndex)
            let hasBaseAmount = !baseAmountRaw.isEmpty
            let hasBaseCurrencyCell = baseCurrencyIndex != nil && !baseCurrencyRaw.isEmpty
            if hasBaseAmount && !hasBaseCurrencyCell {
                issues.append(ImportIssue(rowNumber: rowNumber, kind: "缺少基准币种",
                                          message: "提供基准金额时必须同时提供基准币种，不能猜测", rawValue: baseAmountRaw))
                continue
            }
            var parsedBaseAmount: Int64?
            if hasBaseAmount {
                do {
                    parsedBaseAmount = try CSVAmountParser.parse(
                        baseAmountRaw,
                        fractionDigits: CurrencyCatalog.fractionDigits(for: baseCurrency)
                    )
                } catch {
                    issues.append(ImportIssue(rowNumber: rowNumber, kind: "基准金额无效",
                                              message: error.localizedDescription, rawValue: baseAmountRaw,
                                              field: "基准金额"))
                    continue
                }
            }

            let rateRaw = value(row, exchangeRateIndex)
            var canonicalRate: String?
            if !rateRaw.isEmpty {
                guard let value = CurrencyMath.canonicalRate(rateRaw) else {
                    issues.append(ImportIssue(rowNumber: rowNumber, kind: "汇率无效",
                                              message: "汇率必须为大于零的十进制数字", rawValue: rateRaw))
                    continue
                }
                canonicalRate = value
            }
            let statusRaw = value(row, conversionStatusIndex)
            var requestedStatus: String?
            if !statusRaw.isEmpty {
                guard let value = statusValue(statusRaw) else {
                    issues.append(ImportIssue(rowNumber: rowNumber, kind: "换算状态无法识别",
                                              message: "换算状态只能是已换算或未换算", rawValue: statusRaw))
                    continue
                }
                requestedStatus = value
            }

            var finalBaseAmount: Int64?
            var finalRate: String?
            var finalStatus: String
            if originalCurrency == ledgerBase {
                if requestedStatus == "unconverted" {
                    issues.append(ImportIssue(rowNumber: rowNumber, kind: "换算状态矛盾",
                                              message: "原币种与基准币种相同时不能标为未换算", rawValue: statusRaw))
                    continue
                }
                if let parsedBaseAmount, parsedBaseAmount != amount {
                    issues.append(ImportIssue(rowNumber: rowNumber, kind: "基准金额不一致",
                                              message: "原币种与基准币种相同时，基准金额应与原始金额相同", rawValue: baseAmountRaw))
                    continue
                }
                if let canonicalRate, CurrencyMath.parseRate(canonicalRate) != Decimal(1) {
                    issues.append(ImportIssue(rowNumber: rowNumber, kind: "汇率不一致",
                                              message: "原币种与基准币种相同时，汇率应为 1", rawValue: rateRaw))
                    continue
                }
                finalBaseAmount = amount
                finalRate = "1"
                finalStatus = "converted"
            } else if requestedStatus == "unconverted" {
                guard parsedBaseAmount == nil, canonicalRate == nil else {
                    issues.append(ImportIssue(rowNumber: rowNumber, kind: "换算状态矛盾",
                                              message: "未换算记录不应同时提供基准金额或汇率", rawValue: statusRaw))
                    continue
                }
                finalStatus = "unconverted"
            } else if let parsedBaseAmount {
                if let canonicalRate {
                    guard let computed = CurrencyMath.convert(amountMinor: amount,
                                                              originalCurrency: originalCurrency,
                                                              baseCurrency: ledgerBase,
                                                              rateText: canonicalRate),
                          computed == parsedBaseAmount else {
                        issues.append(ImportIssue(rowNumber: rowNumber, kind: "汇率与基准金额不一致",
                                                  message: "提供的汇率换算结果与基准金额不一致；不会替代表格中的值", rawValue: "汇率 \(rateRaw) / 基准金额 \(baseAmountRaw)"))
                        continue
                    }
                    finalRate = canonicalRate
                }
                finalBaseAmount = parsedBaseAmount
                finalStatus = "converted"
            } else if let canonicalRate {
                guard let computed = CurrencyMath.convert(amountMinor: amount,
                                                          originalCurrency: originalCurrency,
                                                          baseCurrency: ledgerBase,
                                                          rateText: canonicalRate), computed > 0 else {
                    issues.append(ImportIssue(rowNumber: rowNumber, kind: "汇率换算无效",
                                              message: "汇率换算结果无效或超出允许范围", rawValue: rateRaw))
                    continue
                }
                finalBaseAmount = computed
                finalRate = canonicalRate
                finalStatus = "converted"
            } else if requestedStatus == "converted" {
                issues.append(ImportIssue(rowNumber: rowNumber, kind: "缺少汇率或基准金额",
                                          message: "标记为已换算，但没有可用的汇率或基准金额", rawValue: statusRaw))
                continue
            } else {
                // A foreign-currency row with no rate is explicit "unconverted":
                // amount stays in its original currency and is excluded from
                // base-currency statistics instead of guessing today's rate.
                finalStatus = "unconverted"
            }

            let recordId = value(row, recordIndex).nilIfBlank
            if let recordId, recordId.count > 128 {
                issues.append(ImportIssue(rowNumber: rowNumber, kind: "记录 ID 过长",
                                          message: "记录 ID 最多 128 个字符", rawValue: recordId))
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
                sourceRecordId: value(row, sourceIndex).nilIfBlank,
                recordId: recordId,
                originalCurrency: originalCurrency, baseCurrency: ledgerBase,
                baseAmountMinor: finalBaseAmount, exchangeRate: finalRate,
                conversionStatus: finalStatus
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

        // Internal record IDs can prove identity only when their key content
        // agrees. Third-party source IDs have no reliable source namespace in
        // schema v7, so they are review hints, never certain duplicates.
        let existingRecordSignatures: [String: String] = try {
            var signatures: [String: String] = [:]
            var tagsByTransaction: [String: [String]] = [:]
            let tagRows = try Row.fetchAll(db, sql: """
                SELECT tt.transaction_id, g.name
                FROM transaction_tags tt JOIN tags g ON g.id = tt.tag_id
                ORDER BY tt.transaction_id, g.name
                """)
            for tagRow in tagRows {
                tagsByTransaction[tagRow["transaction_id"], default: []].append(tagRow["name"])
            }
            let rows = try Row.fetchAll(db, sql: """
                SELECT t.id AS transaction_id, t.transaction_date, t.type, t.amount_minor,
                       t.merchant, t.note,
                       COALESCE(t.original_currency, t.base_currency, ?) AS original_currency,
                       COALESCE(t.base_currency, ?) AS base_currency,
                       CASE WHEN COALESCE(t.conversion_status, 'converted') = 'unconverted' THEN NULL
                            ELSE COALESCE(t.base_amount_minor, t.amount_minor) END AS effective_base_amount,
                       COALESCE(t.conversion_status, 'converted') AS conversion_status,
                       COALESCE(t.exchange_rate, '') AS exchange_rate,
                       c.name AS category_name, p.name AS parent_name
                FROM transactions t
                JOIN categories c ON c.id = t.category_id
                LEFT JOIN categories p ON p.id = c.parent_id
                ORDER BY t.id
                """, arguments: [ledgerBase, ledgerBase])
            for row in rows {
                let parentName: String? = row["parent_name"]
                let categoryName: String = row["category_name"]
                let path = parentName.map { [$0, categoryName] } ?? [categoryName]
                let originalCurrency: String = row["original_currency"]
                let baseCurrency: String = row["base_currency"]
                let storedRate: String = row["exchange_rate"]
                let normalizedRate = originalCurrency == baseCurrency ? "1" : storedRate
                let signature = Self.recordContentSignature(
                    date: row["transaction_date"], type: row["type"],
                    amountMinor: row["amount_minor"], originalCurrency: originalCurrency,
                    baseCurrency: baseCurrency,
                    baseAmountMinor: row["effective_base_amount"] as Int64?,
                    exchangeRate: normalizedRate, conversionStatus: row["conversion_status"],
                    path: path, merchant: row["merchant"], note: row["note"],
                    tagNames: tagsByTransaction[row["transaction_id"], default: []]
                )
                signatures[row["transaction_id"]] = signature
            }
            return signatures
        }()

        let existingSourceIds = Set(try String.fetchAll(
            db, sql: "SELECT source_record_id FROM transactions WHERE source_record_id IS NOT NULL"
        ))
        var existingFingerprintSet = Set<String>()
        let existingRows = try Row.fetchAll(db, sql: """
            SELECT t.transaction_date, t.type, t.amount_minor, t.merchant, t.note,
                   COALESCE(t.original_currency, t.base_currency, ?) AS original_currency,
                   c.name AS category_name, p.name AS parent_name
            FROM transactions t
            JOIN categories c ON c.id = t.category_id
            LEFT JOIN categories p ON p.id = c.parent_id
            """, arguments: [ledgerBase])
        for row in existingRows {
            let parentName: String? = row["parent_name"]
            let categoryName: String = row["category_name"]
            let path = parentName.map { [$0, categoryName] } ?? [categoryName]
            let fingerprint = Self.fingerprint(date: row["transaction_date"],
                                               type: row["type"],
                                               amountMinor: row["amount_minor"],
                                               originalCurrency: row["original_currency"],
                                               path: path,
                                               merchant: row["merchant"],
                                               note: row["note"])
            existingFingerprintSet.insert(fingerprint)
        }
        var seenRecordSignatures: [String: String] = [:]
        var seenSources = Set<String>()
        var seenFingerprints = Set<String>()
        var candidates: [ImportCandidate] = []
        for row in parsed {
            var duplicateReason: String?
            var certain = false
            var conflict = false
            // Compare against the category path that execution will actually
            // store. A blank CSV category that maps to the system 待分类
            // category is still the same content as the existing row.
            let resolvedPath: [String]
            if let targetID = targetIds[row.categoryKey],
               let target = categories.first(where: { $0.id == targetID }) {
                resolvedPath = displayPath(target)
            } else {
                resolvedPath = row.pathNames
            }
            let signature = Self.recordContentSignature(
                date: row.date, type: row.type.rawValue, amountMinor: row.amountMinor,
                originalCurrency: row.originalCurrency, baseCurrency: row.baseCurrency,
                baseAmountMinor: row.baseAmountMinor, exchangeRate: row.exchangeRate ?? "",
                conversionStatus: row.conversionStatus,
                path: resolvedPath, merchant: row.merchant, note: row.note,
                tagNames: row.tagNames
            )
            if let recordId = row.recordId {
                if let existing = existingRecordSignatures[recordId] {
                    if existing == signature {
                        duplicateReason = "已存在相同记录 ID（内容一致）"
                        certain = true
                    } else {
                        duplicateReason = "记录 ID 与已有交易相同，但关键内容不一致（冲突）"
                        conflict = true
                    }
                } else if let inFile = seenRecordSignatures[recordId] {
                    if inFile == signature {
                        duplicateReason = "文件内记录 ID 重复（内容一致）"
                        certain = true
                    } else {
                        duplicateReason = "文件内记录 ID 重复，但关键内容不一致（冲突）"
                        conflict = true
                    }
                }
                seenRecordSignatures[recordId] = signature
            }
            if let source = row.sourceRecordId {
                if existingSourceIds.contains(source) {
                    if duplicateReason == nil {
                        duplicateReason = "来源记录 ID 相同，但无法确认来源身份（疑似）"
                    }
                } else if seenSources.contains(source) {
                    if duplicateReason == nil {
                        duplicateReason = "文件内来源记录 ID 相同，但无法确认来源身份（疑似）"
                    }
                }
                seenSources.insert(source)
            }

            let fingerprint = Self.fingerprint(
                date: row.date, type: row.type.rawValue, amountMinor: row.amountMinor,
                originalCurrency: row.originalCurrency,
                path: row.pathNames, merchant: row.merchant, note: row.note
            )
            if duplicateReason == nil {
                if existingFingerprintSet.contains(fingerprint) {
                    duplicateReason = "与已有账单的日期、类型、金额、币种、分类、商户、备注相同（疑似）"
                } else if seenFingerprints.contains(fingerprint) {
                    duplicateReason = "文件内有相同内容的另一笔（疑似，未自动跳过）"
                }
            }
            seenFingerprints.insert(fingerprint)

            candidates.append(ImportCandidate(
                rowNumber: row.rowNumber, type: row.type, amountMinor: row.amountMinor,
                transactionDate: row.date, pathNames: row.pathNames, categoryKey: row.categoryKey,
                merchant: row.merchant, note: row.note, tagNames: row.tagNames,
                sourceRecordId: row.sourceRecordId, recordId: row.recordId,
                originalCurrency: row.originalCurrency, baseCurrency: row.baseCurrency,
                baseAmountMinor: row.baseAmountMinor, exchangeRate: row.exchangeRate,
                conversionStatus: row.conversionStatus,
                isDuplicate: duplicateReason != nil, isCertainDuplicate: certain,
                isConflict: conflict, duplicateReason: duplicateReason,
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
            newTagNames: newTagNames, baseCurrency: ledgerBase,
            ledgerStateToken: ledgerStateToken
        )
    }

    // MARK: - Execute

    /// Writes the already-previewed plan in a single transaction. Any failure
    /// rolls back the import batch, new categories, tags and bills together.
    /// A fresh pre-import safety copy is created first; if that fails, no
    /// destructive write is attempted.
    func execute(_ analysis: ImportAnalysis,
                 skippingPossibleDuplicates: Bool,
                 excludingInvalid: Bool,
                 rowDecisions: [Int: Bool] = [:]) throws -> ImportReport {
        try LocalDataOperationGate.run {
            try executeWithoutGate(analysis,
                                   skippingPossibleDuplicates: skippingPossibleDuplicates,
                                   excludingInvalid: excludingInvalid,
                                   rowDecisions: rowDecisions)
        }
    }

    private func executeWithoutGate(_ analysis: ImportAnalysis,
                                    skippingPossibleDuplicates: Bool,
                                    excludingInvalid: Bool,
                                    rowDecisions: [Int: Bool]) throws -> ImportReport {
        guard excludingInvalid || analysis.issues.isEmpty else {
            throw LedgerError.validation("请先确认排除 \(analysis.issues.count) 条异常记录，再继续导入。")
        }
        let rows = analysis.validRows.filter { row in
            if row.isDuplicate && row.isCertainDuplicate { return false }
            if let decision = rowDecisions[row.rowNumber] { return decision }
            // A same-ID content conflict is an explicit keep/skip decision.
            // Without one, the service must match the UI default and never
            // auto-write the row just because the caller used the old Bool API.
            if row.isConflict { return false }
            if row.isDuplicate && skippingPossibleDuplicates { return false }
            return true
        }
        guard !rows.isEmpty else {
            throw LedgerError.validation("没有可导入的账单。")
        }
        let skippedCertain = analysis.certainDuplicateCount
        let includedDuplicateRows = Set(rows.filter(\.isDuplicate).map(\.rowNumber))
        let skippedConflict = analysis.validRows.filter { row in
            row.isConflict && !includedDuplicateRows.contains(row.rowNumber)
        }.count
        let skippedPossible = analysis.validRows.filter { row in
            row.isDuplicate && !row.isCertainDuplicate && !row.isConflict
                && !includedDuplicateRows.contains(row.rowNumber)
        }.count
        let skippedDuplicates = skippedCertain + skippedPossible + skippedConflict

        // A preview is only valid for the ledger state it was built from.
        // Re-check before creating a safety copy and again inside the single
        // write transaction so a concurrent normal save or another import
        // cannot make us write a stale plan.
        let currentToken = try manager.read { db in try Self.ledgerStateToken(db: db) }
        guard currentToken == analysis.ledgerStateToken else {
            throw LedgerError.validation("账本在预览后发生了变化，请返回上一步重新检查后再导入。")
        }
        let safetyURL = try BackupService.writeSafetyBackup(manager: manager)
        return try manager.write { db in
            guard analysis.ledgerStateToken == (try Self.ledgerStateToken(db: db)) else {
                throw LedgerError.validation("账本在预览后发生了变化，请返回上一步重新检查后再导入。")
            }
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
            var usedTransactionIDs = Set(try String.fetchAll(db, sql: "SELECT id FROM transactions"))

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
                // Preserve an internal record ID only when it is free. A
                // conflict with existing content is imported as a new record;
                // the existing row is never overwritten.
                var transactionID = row.recordId ?? UUID().uuidString.lowercased()
                while usedTransactionIDs.contains(transactionID) {
                    transactionID = UUID().uuidString.lowercased()
                }
                usedTransactionIDs.insert(transactionID)
                let transaction = LedgerTransaction(
                    id: transactionID, type: row.type,
                    amountMinor: row.amountMinor, transactionDate: row.transactionDate,
                    categoryId: category.id, merchant: row.merchant, note: row.note,
                    createdAt: now, updatedAt: now, importBatchId: batchId,
                    sourceRecordId: row.sourceRecordId,
                    originalCurrency: row.originalCurrency,
                    baseCurrency: row.baseCurrency,
                    baseAmountMinor: row.baseAmountMinor,
                    exchangeRate: row.exchangeRate,
                    rateSource: row.conversionStatus == "converted" ? "import" : nil,
                    rateRecordedAt: nil,
                    conversionStatus: row.conversionStatus
                )
                try transaction.insert(db)
                for tagId in Set(tagIds) {
                    try TransactionTagRecord(transactionId: transaction.id, tagId: tagId).insert(db)
                }
            }
            let summary = "导入 \(rows.count) 笔；跳过确定重复 \(skippedCertain) 条；跳过疑似重复 \(skippedPossible) 条；跳过冲突 \(skippedConflict) 条；排除异常 \(analysis.invalidCount) 条；新建分类 \(analysis.categoriesToCreate.count) 个；新建标签 \(createdTagCount) 个"
            var completedBatch = batch
            completedBatch.resultSummary = summary
            try completedBatch.update(db)
            return ImportReport(
                batchId: batchId, totalRowCount: analysis.totalRowCount,
                importedCount: rows.count, skippedDuplicateCount: skippedDuplicates,
                skippedCertainDuplicateCount: skippedCertain,
                skippedPossibleDuplicateCount: skippedPossible,
                skippedConflictDuplicateCount: skippedConflict,
                invalidCount: analysis.invalidCount,
                createdCategoryCount: analysis.categoriesToCreate.count,
                createdTagCount: createdTagCount, issues: analysis.issues,
                fileName: analysis.table.fileName, safetyBackupURL: safetyURL
            )
        }
    }

    // MARK: - Value parsing helpers

    /// Captures the ledger state relevant to an import preview. The token is
    /// checked again inside the write transaction so an analysis created for a
    /// different ledger state cannot write rows from a stale preview.
    static func ledgerStateToken(db: Database) throws -> Int {
        var hasher = Hasher()
        hasher.combine("P2.5-v1")
        let transactionRows = try String.fetchAll(db, sql: """
            SELECT COALESCE(id, '') || char(31) || COALESCE(updated_at, '') || char(31) ||
                   COALESCE(type, '') || char(31) || amount_minor || char(31) ||
                   COALESCE(transaction_date, '') || char(31) || COALESCE(category_id, '') || char(31) ||
                   COALESCE(merchant, '') || char(31) || COALESCE(note, '') || char(31) ||
                   COALESCE(original_currency, '') || char(31) || COALESCE(base_currency, '') || char(31) ||
                   COALESCE(CAST(base_amount_minor AS TEXT), '∅') || char(31) ||
                   COALESCE(exchange_rate, '') || char(31) || COALESCE(conversion_status, '') || char(31) ||
                   COALESCE(source_record_id, '')
            FROM transactions ORDER BY id
            """)
        for row in transactionRows { hasher.combine(row) }
        let categoryRows = try String.fetchAll(db, sql: """
            SELECT COALESCE(id, '') || char(31) || COALESCE(updated_at, '') || char(31) ||
                   COALESCE(name, '') || char(31) || COALESCE(type, '') || char(31) ||
                   COALESCE(parent_id, '') || char(31) || is_active || char(31) ||
                   COALESCE(icon, '') || char(31) || COALESCE(color, '') || char(31) ||
                   COALESCE(sort_order, 0) || char(31) || is_system
            FROM categories ORDER BY id
            """)
        for row in categoryRows { hasher.combine(row) }
        let tagRows = try String.fetchAll(db, sql: """
            SELECT COALESCE(id, '') || char(31) || COALESCE(updated_at, '') || char(31) ||
                   COALESCE(name, '') || char(31) || COALESCE(color, '') || char(31) ||
                   COALESCE(sort_order, 0)
            FROM tags ORDER BY id
            """)
        for row in tagRows { hasher.combine(row) }
        let relationRows = try String.fetchAll(db, sql: """
            SELECT COALESCE(transaction_id, '') || char(31) || COALESCE(tag_id, '')
            FROM transaction_tags ORDER BY transaction_id, tag_id
            """)
        for row in relationRows { hasher.combine(row) }
        hasher.combine(try String.fetchOne(db,
                                            sql: "SELECT COALESCE(currency, '') FROM app_settings WHERE id = 1") ?? "")
        return hasher.finalize()
    }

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
        let unsupported = [
            "转账", "轉帳", "转入", "轉入", "转出", "轉出",
            "借贷", "借貸", "还款", "還款", "借入", "借出", "信用卡还款", "信用卡還款",
            "不计收支", "不計收支", "中性交易", "余额变更", "餘額變更", "报销", "報銷",
            "transfer", "loan", "repay", "borrow", "lend"
        ]
        if let match = unsupported.first(where: { value.contains($0) }) { return match }
        return nil
    }

    static func parseTags(_ raw: String) -> [String] {
        let text = raw.trimmed
        let names: [String]
        if text.hasPrefix("["),
           let data = text.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([String].self, from: data) {
            names = decoded.map { $0.trimmed }.filter { !$0.isEmpty }
        } else {
            let separators = CharacterSet(charactersIn: ",，;；|、")
            names = text.components(separatedBy: separators).map { $0.trimmed }.filter { !$0.isEmpty }
        }
        var seen = Set<String>()
        return names.filter { seen.insert($0.lowercased()).inserted }
    }

    static func fingerprint(date: String, type: String, amountMinor: Int64,
                            originalCurrency: String,
                            path: [String], merchant: String?, note: String?) -> String {
        [
            date.trimmed,
            type.lowercased(),
            String(amountMinor),
            originalCurrency.trimmed.uppercased(),
            path.map { $0.trimmed.lowercased() }.joined(separator: "/"),
            (merchant ?? "").trimmed.lowercased(),
            (note ?? "").trimmed.lowercased()
        ].joined(separator: "\u{1F}")
    }

    /// Content that must agree before an internal record ID may be treated as
    /// a certain duplicate. Source IDs are intentionally absent: they are not
    /// globally unique across providers.
    static func recordContentSignature(date: String, type: String, amountMinor: Int64,
                                       originalCurrency: String, baseCurrency: String,
                                       baseAmountMinor: Int64?, exchangeRate: String,
                                       conversionStatus: String,
                                       path: [String], merchant: String?, note: String?,
                                       tagNames: [String]) -> String {
        [
            date.trimmed,
            type.lowercased(),
            String(amountMinor),
            originalCurrency.trimmed.uppercased(),
            baseCurrency.trimmed.uppercased(),
            baseAmountMinor.map(String.init) ?? "nil",
            exchangeRate.trimmed,
            conversionStatus.lowercased(),
            path.map { $0.trimmed.lowercased() }.joined(separator: "/"),
            (merchant ?? "").trimmed.lowercased(),
            (note ?? "").trimmed.lowercased(),
            tagNames.map { $0.trimmed.lowercased() }.sorted().joined(separator: "\u{1E}")
        ].joined(separator: "\u{1F}")
    }
}
