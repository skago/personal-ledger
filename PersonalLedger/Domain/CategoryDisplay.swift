import Foundation

/// Display only. Imported rows can reference ordinary UUIDs at any depth.
/// Never use the translated label for storage, matching or merging.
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
        "cat-expense-takeout": "外卖",
        "cat-expense-beverages": "饮品",
        "cat-expense-groceries": "买菜",
        "cat-expense-fuel": "加油",
        "cat-expense-parking": "停车",
        "cat-expense-property": "物业",
        "cat-expense-communication": "通讯",
        "cat-expense-social": "人情",
        "cat-income-gifts": "礼金",
        SeedData.systemExpenseCategoryId: "待分类",
        SeedData.systemIncomeCategoryId: "待分类"
    ]

    struct Concept {
        let hans: String
        let hant: String
        let english: String
        let aliases: [String]
        init(_ hans: String, _ hant: String, _ english: String, _ aliases: String...) {
            self.hans = hans
            self.hant = hant
            self.english = english
            self.aliases = [hans, hant, english] + aliases
        }
    }

    // Only exact, unambiguous names belong here. Never share fuzzy organizer rules.
    static let concepts = [
        Concept("餐饮", "餐飲", "Dining"),
        Concept("早餐", "早餐", "Breakfast", "早饭", "早飯"),
        Concept("午餐", "午餐", "Lunch", "午饭", "午飯"),
        Concept("晚餐", "晚餐", "Dinner", "晚饭", "晚飯"),
        Concept("零食", "零食", "Snacks"),
        Concept("交通", "交通", "Transport"),
        Concept("公交", "公車", "Bus"),
        Concept("地铁", "捷運", "Subway", "捷運", "Metro"),
        Concept("打车", "計程車", "Taxi", "計程車"),
        Concept("购物", "購物", "Shopping"),
        Concept("日用品", "日用品", "Daily necessities"),
        Concept("服饰", "服飾", "Clothing"),
        Concept("数码", "數位", "Digital"),
        Concept("居家", "居家", "Home"),
        Concept("房租", "房租", "Rent"),
        Concept("水电", "水電", "Utilities"),
        Concept("娱乐", "娛樂", "Entertainment"),
        Concept("医疗", "醫療", "Health"),
        Concept("教育", "教育", "Education"),
        Concept("其他支出", "其他支出", "Other expense"),
        Concept("工资", "薪資", "Salary", "薪资"),
        Concept("奖金", "獎金", "Bonus"),
        Concept("投资收益", "投資收益", "Investment income"),
        Concept("兼职", "兼職", "Side income"),
        Concept("其他收入", "其他收入", "Other income"),
        Concept("待分类", "待分類", "Uncategorized"),
        Concept("三餐", "三餐", "Meals"),
        Concept("餐饮美食", "餐飲美食", "Dining & food"),
        Concept("食品酒水", "食品酒水", "Food & drinks"),
        Concept("吃喝", "吃喝", "Eating out"),
        Concept("外卖", "外送", "Takeout", "外賣", "Takeaway"),
        Concept("水果", "水果", "Fruit"),
        Concept("买菜", "買菜", "Groceries"),
        Concept("超市", "超市", "Supermarket"),
        Concept("饮料", "飲料", "Drinks"),
        Concept("咖啡", "咖啡", "Coffee"),
        Concept("奶茶", "奶茶", "Milk tea"),
        Concept("交通出行", "交通出行", "Transportation"),
        Concept("行车交通", "行車交通", "Driving & transit"),
        Concept("公共交通", "公共交通", "Public transit"),
        Concept("加油", "加油", "Fuel"),
        Concept("停车费", "停車費", "Parking fees"),
        Concept("出行", "出行", "Getting around"),
        Concept("旅游", "旅遊", "Tourism"),
        Concept("旅行", "旅行", "Travel"),
        Concept("高铁", "高鐵", "High-speed rail"),
        Concept("机票", "機票", "Flights"),
        Concept("居家物业", "居家物業", "Home & property"),
        Concept("住房", "住房", "Housing"),
        Concept("房贷", "房貸", "Mortgage"),
        Concept("水电煤", "水電瓦斯", "Water, power & gas"),
        Concept("水电费", "水電費", "Utility bills"),
        Concept("物业费", "物業費", "Property fees"),
        Concept("生活缴费", "生活繳費", "Household bills"),
        Concept("通讯", "通訊", "Communications"),
        Concept("话费", "電話費", "Phone bills"),
        Concept("通讯费", "通訊費", "Communication fees"),
        Concept("日常用品", "日常用品", "Everyday supplies"),
        Concept("日用百货", "日用百貨", "Daily essentials"),
        Concept("衣服饰品", "衣服飾品", "Clothing & accessories"),
        Concept("购物消费", "購物消費", "Purchases"),
        Concept("网购", "網購", "Online shopping"),
        Concept("服装", "服裝", "Apparel"),
        Concept("衣物", "衣物", "Clothes"),
        Concept("日常", "日常", "Everyday"),
        Concept("生活", "生活", "Living"),
        Concept("休闲娱乐", "休閒娛樂", "Leisure & entertainment"),
        Concept("运动", "運動", "Sports"),
        Concept("宠物", "寵物", "Pets"),
        Concept("医疗健康", "醫療健康", "Medical & health"),
        Concept("看病", "看病", "Doctor visits"),
        Concept("药品", "藥品", "Medicine"),
        Concept("学习", "學習", "Learning"),
        Concept("人情往来", "人情往來", "Social spending"),
        Concept("红包", "紅包", "Red packets"),
        Concept("礼物", "禮物", "Gifts"),
        Concept("其他", "其他", "Other"),
        Concept("其它", "其它", "Misc."),
        Concept("杂项", "雜項", "Miscellaneous"),
        Concept("理财", "理財", "Wealth management"),
        Concept("利息", "利息", "Interest"),
        Concept("退款", "退款", "Refunds"),
        Concept("报销", "報銷", "Reimbursements"),
        Concept("工资薪金", "工資薪金", "Wages"),
        Concept("投资", "投資", "Investments"),
        Concept("理财收益", "理財收益", "Investment returns"),
        Concept("转账", "轉帳", "Transfer"),
        Concept("饮品", "飲品", "Beverages"),
        Concept("停车", "停車", "Parking"),
        Concept("物业", "物業", "Property management"),
        Concept("人情", "人情", "Gifts & social"),
        Concept("礼金", "禮金", "Gifts received"),
        Concept("宽带", "寬頻", "Broadband"),
        Concept("订阅", "訂閱", "Subscriptions"),
        Concept("保险", "保險", "Insurance"),
        Concept("税费", "稅費", "Taxes"),
        Concept("手续费", "手續費", "Fees"),
        Concept("电影", "電影", "Movies"),
        Concept("游戏", "遊戲", "Games"),
        Concept("书籍", "書籍", "Books"),
        Concept("课程", "課程", "Courses"),
        Concept("培训", "培訓", "Training"),
        Concept("住宿", "住宿", "Accommodation"),
        Concept("景点", "景點", "Attractions"),
        Concept("体检", "健檢", "Checkups"),
        Concept("健身", "健身", "Fitness"),
        Concept("维修", "維修", "Repairs"),
        Concept("家具", "家具", "Furniture"),
        Concept("家电", "家電", "Appliances"),
        Concept("燃气", "瓦斯", "Gas"),
        Concept("育儿", "育兒", "Childcare"),
        Concept("宠粮", "寵物食品", "Pet food"),
        Concept("宠物医疗", "寵物醫療", "Veterinary care"),
        Concept("经营收入", "營業收入", "Business income"),
        Concept("补贴", "補貼", "Allowances"),
        Concept("股息", "股息", "Dividends"),
        Concept("租金收入", "租金收入", "Rental income"),
        Concept("工作", "工作", "Work"),
        Concept("请客", "請客", "Treating others"),
        Concept("汽车", "汽車", "Car"),
    ]

    private static let index: [String: Concept] = {
        var result: [String: Concept] = [:]
        for concept in concepts {
            for alias in concept.aliases { result[alias.lowercased()] = concept }
        }
        return result
    }()

    static func searchTerms(_ name: String) -> String {
        index[name.trimmed.lowercased()]?.aliases.joined(separator: " ") ?? name
    }

    static func translation(_ storedName: String) -> String {
        guard let concept = index[storedName.trimmed.lowercased()] else { return storedName }
        let language = L10n.locale.identifier.lowercased()
        if language.contains("hant") { return concept.hant }
        return language.hasPrefix("zh") ? concept.hans : concept.english
    }

    // Rebuild only when categories or language change. Sibling collisions
    // affect labels, never the editable name or category identity.
    private struct Sibling: Hashable {
        let type: TransactionType
        let parent: String?
        let label: String
    }
    private static let lock = NSLock()
    private static var ambiguous = Set<String>()

    static func updateDisambiguation(_ categories: [CategoryRecord]) {
        let groups = Dictionary(grouping: categories) {
            Sibling(type: $0.type, parent: $0.parentId, label: translation($0.name).lowercased())
        }
        let ids = Set(groups.values.filter { $0.count > 1 }.flatMap { $0.map(\.id) })
        lock.lock()
        ambiguous = ids
        lock.unlock()
    }

    static func name(id: String, storedName: String) -> String {
        let label = translation(storedName)
        guard label != storedName else { return label }
        lock.lock()
        defer { lock.unlock() }
        return ambiguous.contains(id) ? "\(label) (\(storedName))" : label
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


/// Editing policy for a localized category. The editor shows the localized display name, but keeping that
/// text (for example while changing only the icon or color) must save the
/// original stored value. Any actual text edit becomes the user's custom name.
enum CategoryEditorNamePolicy {
    static func initialName(for category: CategoryRecord) -> String {
        CategoryDisplay.translation(category.name)
    }

    static func resolvedName(entered: String, original: CategoryRecord?) -> String {
        let trimmed = entered.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let original, trimmed == initialName(for: original) else { return trimmed }
        return original.name
    }
}
