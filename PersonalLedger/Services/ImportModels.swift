import Foundation

enum ImportField: String, CaseIterable, Identifiable {
    case date, type, amount, category, subcategory, merchant, note, tags, sourceId

    var id: String { rawValue }
    var title: String {
        switch self {
        case .date: "日期"
        case .type: "收支类型"
        case .amount: "金额"
        case .category: "一级分类"
        case .subcategory: "二级分类"
        case .merchant: "商户 / 对象"
        case .note: "备注"
        case .tags: "标签"
        case .sourceId: "来源记录 ID"
        }
    }
    var isRequired: Bool { self == .date || self == .type || self == .amount }
}

struct ImportColumnMapping: Equatable {
    var date: String?
    var type: String?
    var amount: String?
    var category: String?
    var subcategory: String?
    var merchant: String?
    var note: String?
    var tags: String?
    var sourceId: String?

    func column(for field: ImportField) -> String? {
        switch field {
        case .date: date
        case .type: type
        case .amount: amount
        case .category: category
        case .subcategory: subcategory
        case .merchant: merchant
        case .note: note
        case .tags: tags
        case .sourceId: sourceId
        }
    }

    mutating func setColumn(_ column: String?, for field: ImportField) {
        switch field {
        case .date: date = column
        case .type: type = column
        case .amount: amount = column
        case .category: category = column
        case .subcategory: subcategory = column
        case .merchant: merchant = column
        case .note: note = column
        case .tags: tags = column
        case .sourceId: sourceId = column
        }
    }

    var mappedColumns: [String] {
        ImportField.allCases.compactMap { column(for: $0) }
    }

    static func guessed(headers: [String]) -> ImportColumnMapping {
        let synonyms: [ImportField: Set<String>] = [
            .date: ["日期", "交易日期", "交易时间", "时间", "记账日期", "发生日期", "入账日期", "date", "transactiondate", "occurredat"],
            .type: ["类型", "收支类型", "收支", "交易类型", "方向", "收支方向", "type", "inouttype"],
            .amount: ["金额", "交易金额", "金额元", "金额人民币", "发生额", "amount", "money"],
            .category: ["一级分类", "分类", "类别", "账目分类", "父分类", "category", "parentcategory"],
            .subcategory: ["二级分类", "子分类", "子类别", "细分类", "subcategory"],
            .merchant: ["商户", "商家", "交易对方", "交易对象", "对方", "商户对象", "merchant", "payee", "counterparty"],
            .note: ["备注", "说明", "描述", "note", "description", "memo", "remark"],
            .tags: ["标签", "标记", "tags", "tag"],
            .sourceId: ["记录id", "来源id", "原始id", "来源唯一id", "交易单号", "订单号", "原记录id", "sourceid", "id", "transactionid", "externalid"]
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
    var isDuplicate: Bool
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

    var invalidCount: Int { issues.count }
    var duplicateCount: Int { validRows.filter(\.isDuplicate).count }
    var newCategoryCount: Int { categoriesToCreate.count }
    var validCount: Int { validRows.count }

    func importableCount(skippingDuplicates: Bool) -> Int {
        validRows.filter { !skippingDuplicates || !$0.isDuplicate }.count
    }

    func skippedDuplicateCount(skippingDuplicates: Bool) -> Int {
        skippingDuplicates ? duplicateCount : 0
    }
}

struct ImportReport: Equatable {
    let batchId: String
    let totalRowCount: Int
    let importedCount: Int
    let skippedDuplicateCount: Int
    let invalidCount: Int
    let createdCategoryCount: Int
    let createdTagCount: Int
    let issues: [ImportIssue]
    let fileName: String
}
