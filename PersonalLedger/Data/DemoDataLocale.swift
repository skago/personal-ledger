import Foundation

/// Localized copy for the DEBUG-only demo / screenshot data set. This is data,
/// not UI localization: the seeder writes the chosen language's words into
/// the isolated database so English screenshots contain no Chinese merchant or
/// note text. Real user data is never passed through this table.
enum DemoDataLocale: Equatable {
    case simplifiedChinese
    case traditionalChinese
    case english

    static var current: Self {
        let preferred = Locale.preferredLanguages.first ?? Locale.current.identifier
        return forLanguage(preferred)
    }

    static func forLanguage(_ identifier: String) -> Self {
        let value = identifier.lowercased()
        if value.contains("hant") || value.contains("-tw") || value.contains("_tw")
            || value.contains("-hk") || value.contains("_hk")
            || value.contains("-mo") || value.contains("_mo") {
            return .traditionalChinese
        }
        if value.hasPrefix("zh") { return .simplifiedChinese }
        return .english
    }

    private func pick(_ hans: String, _ hant: String, _ english: String) -> String {
        switch self {
        case .simplifiedChinese: return hans
        case .traditionalChinese: return hant
        case .english: return english
        }
    }

    func note(_ source: String) -> String {
        switch self {
        case .simplifiedChinese:
            return source
        case .traditionalChinese:
            return Self.traditionalNotes[source] ?? source
        case .english:
            return Self.englishNotes[source] ?? source
        }
    }

    func merchant(_ source: String?) -> String? {
        guard let source else { return nil }
        switch self {
        case .simplifiedChinese:
            return source
        case .traditionalChinese:
            return Self.traditionalMerchants[source] ?? source
        case .english:
            return Self.englishMerchants[source] ?? source
        }
    }

    /// Stable IDs from SeedData. Only the isolated demo database is changed.
    func tagName(id: String, original: String) -> String {
        guard let pair = Self.tagNames[id] else { return original }
        return pick(pair.0, pair.1, pair.2)
    }

    func merchantPreset(index: Int, original: String) -> String {
        guard Self.merchantPresets.indices.contains(index) else { return original }
        let value = Self.merchantPresets[index]
        return pick(value.0, value.1, value.2)
    }

    func fixtureNotes(_ source: String) -> String { note(source) }

    private static let tagNames: [String: (String, String, String)] = [
        "tag-family": ("家庭", "家庭", "Family"),
        "tag-work": ("工作", "工作", "Work"),
        "tag-child": ("孩子", "孩子", "Kids"),
        "tag-travel": ("旅游", "旅遊", "Travel"),
        "tag-fixed": ("固定支出", "固定支出", "Fixed costs"),
        "tag-temp": ("临时支出", "臨時支出", "One-off")
    ]

    private static let merchantPresets: [(String, String, String)] = [
        ("超市", "超市", "Supermarket"),
        ("餐厅", "餐廳", "Restaurant"),
        ("公司", "公司", "Company"),
        ("地铁", "捷運", "Metro"),
        ("打车", "計程車", "Taxi")
    ]

    private static let englishMerchants: [String: String] = [
        "食堂": "Canteen", "回家": "Home", "小馆": "Corner bistro", "超市": "Supermarket",
        "公司": "Company", "咖啡店": "Cafe", "电影院": "Cinema", "房东": "Landlord",
        "书店": "Bookstore", "药房": "Pharmacy", "苹果": "Apple Store", "火锅店": "Hot pot restaurant",
        "便利店": "Convenience store", "餐厅": "Restaurant"
    ]

    private static let traditionalMerchants: [String: String] = [
        "食堂": "員工餐廳", "小馆": "小館", "咖啡店": "咖啡店", "电影院": "電影院",
        "房东": "房東", "书店": "書店", "药房": "藥局", "苹果": "Apple 專賣店",
        "火锅店": "火鍋店", "便利店": "便利商店", "餐厅": "餐廳"
    ]

    private static let englishNotes: [String: String] = [
        "豆浆和包子": "Soy milk and buns", "临时打车": "Unscheduled taxi",
        "朋友聚餐": "Dinner with friends", "家庭日用品": "Household supplies",
        "本月工资": "This month's pay", "通勤": "Commute",
        "和朋友喝咖啡": "Coffee with friends", "周末电影": "Weekend movie",
        "十二月房租": "December rent", "电费": "Electricity",
        "学习用书": "Study books", "冬季外套": "Winter coat",
        "季度奖金": "Quarterly bonus", "常备药": "Everyday medicine",
        "周末零食": "Weekend snacks", "上月工资": "Last month's pay",
        "上月房租": "Last month's rent", "无线耳机": "Wireless earbuds",
        "朋友聚会": "Meetup with friends", "工资": "Salary", "房租": "Rent",
        "家庭晚餐": "Family dinner", "来源锚点": "Source anchor",
        "原冲突保留": "Original conflict retained", "普通新增": "Ordinary new entry",
        "疑似默认保留": "Possible duplicate, kept by default", "冲突新增记录": "New conflict entry",
        "第二条普通新增": "Second ordinary new entry",
        "疑似2": "Possible 2", "疑似3": "Possible 3", "疑似4": "Possible 4",
        "疑似5": "Possible 5", "疑似6": "Possible 6", "疑似7": "Possible 7"
    ]

    private static let traditionalNotes: [String: String] = [
        "豆浆和包子": "豆漿和包子", "临时打车": "臨時計程車", "朋友聚餐": "朋友聚餐",
        "家庭日用品": "家庭日用品", "本月工资": "本月薪資", "通勤": "通勤",
        "和朋友喝咖啡": "和朋友喝咖啡", "周末电影": "週末電影", "十二月房租": "十二月房租",
        "电费": "電費", "学习用书": "學習用書", "冬季外套": "冬季外套",
        "季度奖金": "季度獎金", "常备药": "常備藥", "周末零食": "週末零食",
        "上月工资": "上月薪資", "上月房租": "上月房租", "无线耳机": "無線耳機",
        "朋友聚会": "朋友聚會", "工资": "薪資", "房租": "房租", "家庭晚餐": "家庭晚餐",
        "来源锚点": "來源錨點", "原冲突保留": "原衝突保留", "普通新增": "一般新增",
        "疑似默认保留": "疑似重複，預設保留", "冲突新增记录": "衝突新增記錄",
        "第二条普通新增": "第二筆一般新增",
        "疑似2": "疑似2", "疑似3": "疑似3", "疑似4": "疑似4",
        "疑似5": "疑似5", "疑似6": "疑似6", "疑似7": "疑似7"
    ]
}
