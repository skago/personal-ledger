import Foundation

/// Presentation-only localization for the categories shipped by the seed.
///
/// The stored category name remains the durable, cross-language value used by
/// CSV, merge, duplicate detection and backups. A preset is translated only
/// when both its stable ID and its exact original seed name still match. A
/// user-created category (random UUID), an imported category, or a renamed
/// preset keeps the stored name verbatim. In particular, a different category
/// that merely happens to share a Chinese name is never treated as a preset.
enum CategoryDisplay {
    static let canonicalNames: [String: String] = [
        "cat-expense-dining": "餐饮",
        "cat-expense-breakfast": "早餐",
        "cat-expense-lunch": "午餐",
        "cat-expense-dinner": "晚餐",
        "cat-expense-snack": "零食",
        "cat-expense-transport": "交通",
        "cat-expense-bus": "公交",
        "cat-expense-metro": "地铁",
        "cat-expense-taxi": "打车",
        "cat-expense-shopping": "购物",
        "cat-expense-daily": "日用品",
        "cat-expense-clothes": "服饰",
        "cat-expense-digital": "数码",
        "cat-expense-home": "居家",
        "cat-expense-rent": "房租",
        "cat-expense-utilities": "水电",
        "cat-expense-fun": "娱乐",
        "cat-expense-health": "医疗",
        "cat-expense-education": "教育",
        "cat-expense-other": "其他支出",
        "cat-income-salary": "工资",
        "cat-income-bonus": "奖金",
        "cat-income-investment": "投资收益",
        "cat-income-side": "兼职",
        "cat-income-other": "其他收入",
        SeedData.systemExpenseCategoryId: "待分类",
        SeedData.systemIncomeCategoryId: "待分类"
    ]

    static func name(id: String, storedName: String) -> String {
        guard let canonical = canonicalNames[id], storedName == canonical else {
            return storedName
        }
        return L10n.localized(canonical)
    }
}

extension CategoryRecord {
    var displayName: String { CategoryDisplay.name(id: id, storedName: name) }
}

extension TransactionDetails {
    var displayCategoryName: String { category.displayName }
    var displayParentCategoryName: String? {
        guard let parentId = category.parentId, let parentCategoryName else { return nil }
        return CategoryDisplay.name(id: parentId, storedName: parentCategoryName)
    }
    var displayCategoryPath: String {
        if let parent = displayParentCategoryName { return "\(parent) / \(displayCategoryName)" }
        return displayCategoryName
    }
}

extension CategoryBreakdown {
    var displayName: String { CategoryDisplay.name(id: id, storedName: name) }
}


/// Editing policy for a shipped preset category whose stored name is still the
/// seed name. The editor shows the localized display name, but keeping that
/// text (for example while changing only the icon or color) must save the
/// original stored value. Any actual text edit becomes the user's custom name.
enum CategoryEditorNamePolicy {
    static func initialName(for category: CategoryRecord) -> String {
        guard let canonical = CategoryDisplay.canonicalNames[category.id],
              category.name == canonical else { return category.name }
        return CategoryDisplay.name(id: category.id, storedName: category.name)
    }

    static func resolvedName(entered: String, original: CategoryRecord?) -> String {
        let trimmed = entered.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let original,
              let canonical = CategoryDisplay.canonicalNames[original.id],
              original.name == canonical,
              trimmed == initialName(for: original) else { return trimmed }
        return original.name
    }
}
