import Foundation

enum ImportField: String, CaseIterable, Identifiable {
    case date, type, amount, currency, baseCurrency, baseAmount, exchangeRate,
         conversionStatus, category, subcategory, merchant, note, tags, recordId, sourceId

    var id: String { rawValue }
    var title: String {
        switch self {
        case .date: "日期"
        case .type: "收支类型"
        case .amount: "原始金额"
        case .currency: "原始币种"
        case .baseCurrency: "基准币种"
        case .baseAmount: "基准金额"
        case .exchangeRate: "汇率"
        case .conversionStatus: "换算状态"
        case .category: "一级分类"
        case .subcategory: "二级分类"
        case .merchant: "商户 / 对象"
        case .note: "备注"
        case .tags: "标签"
        case .recordId: "记录 ID"
        case .sourceId: "来源记录 ID"
        }
    }
    var isRequired: Bool { self == .date || self == .type || self == .amount }
}

struct ImportColumnMapping: Equatable {
    var date: String?
    var type: String?
    var amount: String?
    var currency: String?
    var baseCurrency: String?
    var baseAmount: String?
    var exchangeRate: String?
    var conversionStatus: String?
    var category: String?
    var subcategory: String?
    var merchant: String?
    var note: String?
    var tags: String?
    var recordId: String?
    var sourceId: String?

    func column(for field: ImportField) -> String? {
        switch field {
        case .date: date
        case .type: type
        case .amount: amount
        case .currency: currency
        case .baseCurrency: baseCurrency
        case .baseAmount: baseAmount
        case .exchangeRate: exchangeRate
        case .conversionStatus: conversionStatus
        case .category: category
        case .subcategory: subcategory
        case .merchant: merchant
        case .note: note
        case .tags: tags
        case .recordId: recordId
        case .sourceId: sourceId
        }
    }

    mutating func setColumn(_ column: String?, for field: ImportField) {
        switch field {
        case .date: date = column
        case .type: type = column
        case .amount: amount = column
        case .currency: currency = column
        case .baseCurrency: baseCurrency = column
        case .baseAmount: baseAmount = column
        case .exchangeRate: exchangeRate = column
        case .conversionStatus: conversionStatus = column
        case .category: category = column
        case .subcategory: subcategory = column
        case .merchant: merchant = column
        case .note: note = column
        case .tags: tags = column
        case .recordId: recordId = column
        case .sourceId: sourceId = column
        }
    }

    var mappedColumns: [String] {
        ImportField.allCases.compactMap { column(for: $0) }
    }

    static func guessed(headers: [String]) -> ImportColumnMapping {
        let synonyms: [ImportField: Set<String>] = [
            .date: ["日期", "交易日期", "交易时间", "时间", "记账日期", "发生日期", "入账日期", "交易時間", "記帳日期", "發生日期", "入帳日期", "date", "transactiondate", "occurredat"],
            .type: ["类型", "收支类型", "收支", "交易类型", "方向", "收支方向", "類型", "收支類型", "交易類型", "type", "inouttype"],
            .amount: ["金额", "原始金额", "交易金额", "金额元", "金额人民币", "发生额", "金額", "原始金額", "交易金額", "金額元", "金額人民幣", "發生額", "amount", "money", "originalamount"],
            .currency: ["原始币种", "交易币种", "账户币种", "结算币种", "币种", "货币", "货币类型", "币别", "原始幣種", "交易幣種", "帳戶幣種", "結算幣種", "幣種", "貨幣", "貨幣類型", "幣別", "currency", "originalcurrency", "transactioncurrency", "accountcurrency"],
            .baseCurrency: ["基准币种", "基准货币", "本币", "基準幣種", "基準貨幣", "本幣", "basecurrency", "homecurrency"],
            .baseAmount: ["基准金额", "基准货币金额", "换算金额", "折算金额", "基準金額", "基準貨幣金額", "換算金額", "折算金額", "baseamount", "convertedamount", "basecurrencyamount"],
            .exchangeRate: ["汇率", "交易汇率", "汇率快照", "匯率", "交易匯率", "匯率快照", "exchangerate", "rate", "fxrate"],
            .conversionStatus: ["换算状态", "转换状态", "換算狀態", "轉換狀態", "conversionstatus"],
            .category: ["一级分类", "分类", "类别", "账目分类", "父分类", "一級分類", "分類", "類別", "帳目分類", "父分類", "category", "parentcategory"],
            .subcategory: ["二级分类", "子分类", "子类别", "细分类", "二級分類", "子分類", "子類別", "細分類", "subcategory"],
            .merchant: ["商户", "商家", "交易对方", "交易对象", "对方", "商户对象", "商戶", "交易對方", "交易對象", "對方", "商戶對象", "merchant", "payee", "counterparty"],
            .note: ["备注", "说明", "描述", "備註", "說明", "note", "description", "memo", "remark"],
            .tags: ["标签", "标记", "標籤", "標記", "tags", "tag"],
            .recordId: ["记录id", "交易id", "交易记录id", "記錄id", "交易記錄id", "transactionid", "recordid", "ledgerid", "uuid"],
            .sourceId: ["来源id", "来源记录id", "原始id", "来源唯一id", "交易单号", "商户单号", "订单号", "原记录id", "关联id", "來源id", "來源記錄id", "來源唯一id", "交易單號", "商戶單號", "訂單號", "原記錄id", "關聯id", "sourceid", "id", "externalid", "relatedid"]
        ]
        var mapping = ImportColumnMapping()
        var used = Set<String>()
        for field in ImportField.allCases {
            guard let match = headers.first(where: { header in
                !used.contains(header) && (synonyms[field]?.contains(Self.normalize(header)) ?? false)
            }) else { continue }
            mapping.setColumn(match, for: field)
            used.insert(match)
        }
        return mapping
    }

    private static func normalize(_ raw: String) -> String {
        raw.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }
            .map(String.init).joined()
    }
}

enum ImportCategoryChoice: Equatable {
    case auto
    case create
    case uncategorized
    case existing(String)
}

struct ImportIssue: Identifiable, Equatable {
    var id: Int { rowNumber }
    let rowNumber: Int
    let kind: String
    let message: String
    let rawValue: String?
    /// Import field this issue belongs to (for example 原始金额 / 基准金额).
    /// Existing row-level issues from legacy import paths may leave it nil.
    let field: String?

    init(rowNumber: Int, kind: String, message: String, rawValue: String?,
         field: String? = nil) {
        self.rowNumber = rowNumber
        self.kind = kind
        self.message = message
        self.rawValue = rawValue
        self.field = field
    }
}

struct ImportCandidate: Identifiable, Equatable {
    var id: Int { rowNumber }
    let rowNumber: Int
    var type: TransactionType
    var amountMinor: Int64
    var transactionDate: String
    var pathNames: [String]
    var categoryKey: String
    var merchant: String?
    var note: String?
    var tagNames: [String]
    var sourceRecordId: String?
    var recordId: String?
    var originalCurrency: String
    var baseCurrency: String
    var baseAmountMinor: Int64?
    var exchangeRate: String?
    var conversionStatus: String
    var isDuplicate: Bool
    var isCertainDuplicate: Bool
    /// Same internal record ID but different key content (or same ID twice in
    /// the file with different content): surface as a conflict, never a
    /// silent skip. Source IDs alone never produce this state.
    var isConflict: Bool
    var duplicateReason: String?
    var categoryChoice: ImportCategoryChoice

    var categoryPathLabel: String {
        pathNames.isEmpty ? "未填写分类" : pathNames.joined(separator: " / ")
    }
}

struct ImportCategoryPrompt: Identifiable, Equatable {
    var id: String { key }
    let key: String
    let type: TransactionType
    let pathNames: [String]
    let count: Int
    let choice: ImportCategoryChoice
    let resolutionLabel: String

    var displayName: String {
        (pathNames.isEmpty ? "未填写分类" : pathNames.joined(separator: " / ")) + " · " + type.title
    }
    var canCustomize: Bool { !pathNames.isEmpty }
}

struct ImportAnalysis: Equatable {
    let table: TabularFile
    let mapping: ImportColumnMapping
    let totalRowCount: Int
    let validRows: [ImportCandidate]
    let issues: [ImportIssue]
    let prompts: [ImportCategoryPrompt]
    let categoriesToCreate: [CategoryRecord]
    let categoryTargetByKey: [String: String]
    let newTagNames: [String]
    let baseCurrency: String
    /// Opaque snapshot of the relevant ledger state at preview time. Execute
    /// compares it inside its write transaction and refuses a stale preview.
    let ledgerStateToken: Int

    var invalidCount: Int { issues.count }
    var duplicateCount: Int { validRows.filter(\.isDuplicate).count }
    var certainDuplicateCount: Int { validRows.filter { $0.isDuplicate && $0.isCertainDuplicate }.count }
    var conflictCount: Int { validRows.filter(\.isConflict).count }
    var possibleDuplicateCount: Int {
        validRows.filter { $0.isDuplicate && !$0.isCertainDuplicate && !$0.isConflict }.count
    }
    var unconvertedCount: Int { validRows.filter { $0.conversionStatus == "unconverted" }.count }
    var newCategoryCount: Int { categoriesToCreate.count }
    var validCount: Int { validRows.count }

    /// Certain duplicate IDs are always skipped. Content-only suspects are
    /// skipped only by explicit user choice; identical real purchases remain
    /// importable.
    func importableCount(skippingPossibleDuplicates: Bool) -> Int {
        importableCount(skippingPossibleDuplicates: skippingPossibleDuplicates, rowDecisions: [:])
    }

    /// Explicit per-row decisions override the global suspected-duplicate
    /// switch. Certain duplicates always stay excluded.
    func importableCount(skippingPossibleDuplicates: Bool,
                         rowDecisions: [Int: Bool]) -> Int {
        validRows.filter { row in
            if row.isDuplicate && row.isCertainDuplicate { return false }
            if let decision = rowDecisions[row.rowNumber] { return decision }
            if row.isConflict { return false }
            if row.isDuplicate && skippingPossibleDuplicates { return false }
            return true
        }.count
    }

    func skippedDuplicateCount(skippingPossibleDuplicates: Bool) -> Int {
        validRows.count - importableCount(skippingPossibleDuplicates: skippingPossibleDuplicates)
    }

    func skippedDuplicateCount(skippingPossibleDuplicates: Bool,
                               rowDecisions: [Int: Bool]) -> Int {
        validRows.count - importableCount(skippingPossibleDuplicates: skippingPossibleDuplicates,
                                          rowDecisions: rowDecisions)
    }
}

struct ImportReport: Equatable {
    let batchId: String
    let totalRowCount: Int
    let importedCount: Int
    let skippedDuplicateCount: Int
    let skippedCertainDuplicateCount: Int
    let skippedPossibleDuplicateCount: Int
    let skippedConflictDuplicateCount: Int
    let invalidCount: Int
    let createdCategoryCount: Int
    let createdTagCount: Int
    let issues: [ImportIssue]
    let fileName: String
    let safetyBackupURL: URL?
}
