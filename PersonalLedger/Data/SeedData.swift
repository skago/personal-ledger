import Foundation
import GRDB

enum SeedData {
    static let systemExpenseCategoryId = "system-category-expense-uncategorized"
    static let systemIncomeCategoryId = "system-category-income-uncategorized"
    static let systemCategoryIds: Set<String> = [systemExpenseCategoryId, systemIncomeCategoryId]

    static let categoryColors = [
        "#D97757", "#5D8AA8", "#6B9B7D", "#9B7CB1", "#D6A352",
        "#B46A7A", "#4F8D88", "#8D8A67", "#6E85B7", "#B16A5A"
    ]
    static let tagColors = ["#B46A7A", "#5D8AA8", "#6B9B7D", "#D6A352", "#9B7CB1", "#4F8D88"]
    static let defaultMerchants = ["超市", "餐厅", "公司", "地铁", "打车"]
    static let iconChoices = [
        "fork.knife", "cup.and.saucer.fill", "bus.fill", "tram.fill", "car.fill",
        "bag.fill", "cart.fill", "tshirt.fill", "house.fill", "bolt.fill", "drop.fill",
        "gamecontroller.fill", "film.fill", "cross.case.fill", "pills.fill", "stethoscope",
        "moon.fill", "birthday.cake.fill", "laptopcomputer",
        "book.fill", "graduationcap.fill", "briefcase.fill", "banknote.fill", "gift.fill",
        "chart.line.uptrend.xyaxis", "heart.fill", "pawprint.fill", "airplane", "ticket.fill",
        "wrench.and.screwdriver.fill", "ellipsis.circle.fill", "tray.fill", "star.fill"
    ]

    static func seedIfNeeded(_ db: Database) throws {
        let now = LedgerDateFormat.now()
        try ensureSettings(db: db, now: now)
        try seedDefaultMerchantsIfNeeded(db: db)
        let categoryCount = try CategoryRecord.fetchCount(db)
        guard categoryCount == 0 else { return }

        var categories: [CategoryRecord] = []
        var order = 0

        func root(_ id: String, _ name: String, _ type: TransactionType, _ icon: String,
                  _ color: String, system: Bool = false) -> CategoryRecord {
            defer { order += 1 }
            return CategoryRecord(id: id, name: name, type: type, parentId: nil, icon: icon,
                                  color: color, sortOrder: order, isActive: true,
                                  isSystem: system, createdAt: now, updatedAt: now)
        }
        func child(_ id: String, _ name: String, parent: String, _ icon: String, _ color: String) -> CategoryRecord {
            defer { order += 1 }
            return CategoryRecord(id: id, name: name, type: .expense, parentId: parent, icon: icon,
                                  color: color, sortOrder: order, isActive: true,
                                  isSystem: false, createdAt: now, updatedAt: now)
        }

        // Expense categories. A parent with children is intentionally not
        // selectable for a transaction.
        categories.append(root("cat-expense-dining", "餐饮", .expense, "fork.knife", "#D97757"))
        categories.append(child("cat-expense-breakfast", "早餐", parent: "cat-expense-dining", "cup.and.saucer.fill", "#D97757"))
        categories.append(child("cat-expense-lunch", "午餐", parent: "cat-expense-dining", "fork.knife", "#D97757"))
        categories.append(child("cat-expense-dinner", "晚餐", parent: "cat-expense-dining", "moon.fill", "#D97757"))
        categories.append(child("cat-expense-snack", "零食", parent: "cat-expense-dining", "birthday.cake.fill", "#D97757"))

        categories.append(child("cat-expense-takeout", "外卖", parent: "cat-expense-dining", "bag.fill", "#D97757"))
        categories.append(child("cat-expense-beverages", "饮品", parent: "cat-expense-dining", "cup.and.saucer.fill", "#D97757"))
        categories.append(child("cat-expense-groceries", "买菜", parent: "cat-expense-dining", "cart.fill", "#D97757"))
        categories.append(root("cat-expense-transport", "交通", .expense, "bus.fill", "#5D8AA8"))
        categories.append(child("cat-expense-bus", "公交", parent: "cat-expense-transport", "bus.fill", "#5D8AA8"))
        categories.append(child("cat-expense-metro", "地铁", parent: "cat-expense-transport", "tram.fill", "#5D8AA8"))
        categories.append(child("cat-expense-taxi", "打车", parent: "cat-expense-transport", "car.fill", "#5D8AA8"))

        categories.append(child("cat-expense-fuel", "加油", parent: "cat-expense-transport", "fuelpump.fill", "#5D8AA8"))
        categories.append(child("cat-expense-parking", "停车", parent: "cat-expense-transport", "parkingsign.circle.fill", "#5D8AA8"))
        categories.append(root("cat-expense-shopping", "购物", .expense, "bag.fill", "#6B9B7D"))
        categories.append(child("cat-expense-daily", "日用品", parent: "cat-expense-shopping", "cart.fill", "#6B9B7D"))
        categories.append(child("cat-expense-clothes", "服饰", parent: "cat-expense-shopping", "tshirt.fill", "#6B9B7D"))
        categories.append(child("cat-expense-digital", "数码", parent: "cat-expense-shopping", "laptopcomputer", "#6B9B7D"))
        categories.append(root("cat-expense-home", "居家", .expense, "house.fill", "#9B7CB1"))
        categories.append(child("cat-expense-rent", "房租", parent: "cat-expense-home", "house.fill", "#9B7CB1"))
        categories.append(child("cat-expense-utilities", "水电", parent: "cat-expense-home", "bolt.fill", "#9B7CB1"))

        categories.append(child("cat-expense-property", "物业", parent: "cat-expense-home", "building.2.fill", "#9B7CB1"))
        categories.append(root("cat-expense-fun", "娱乐", .expense, "gamecontroller.fill", "#D6A352"))
        categories.append(root("cat-expense-health", "医疗", .expense, "cross.case.fill", "#B46A7A"))
        categories.append(root("cat-expense-education", "教育", .expense, "book.fill", "#4F8D88"))
        categories.append(root("cat-expense-communication", "通讯", .expense, "phone.fill", "#5D8AA8"))
        categories.append(root("cat-expense-social", "人情", .expense, "gift.fill", "#B46A7A"))
        categories.append(root("cat-expense-other", "其他支出", .expense, "ellipsis.circle.fill", "#8D8A67"))
        categories.append(root(systemExpenseCategoryId, "待分类", .expense, "tray.fill", "#8D8A67", system: true))

        // Income categories.
        categories.append(root("cat-income-salary", "工资", .income, "briefcase.fill", "#6B9B7D"))
        categories.append(root("cat-income-bonus", "奖金", .income, "gift.fill", "#D6A352"))
        categories.append(root("cat-income-investment", "投资收益", .income, "chart.line.uptrend.xyaxis", "#5D8AA8"))
        categories.append(root("cat-income-side", "兼职", .income, "banknote.fill", "#9B7CB1"))
        categories.append(root("cat-income-gifts", "礼金", .income, "gift.fill", "#B46A7A"))
        categories.append(root("cat-income-other", "其他收入", .income, "ellipsis.circle.fill", "#8D8A67"))
        categories.append(root(systemIncomeCategoryId, "待分类", .income, "tray.fill", "#8D8A67", system: true))
        for category in categories { try category.insert(db) }

        let nowTags: [(String, String, String)] = [
            ("tag-family", "家庭", "#B46A7A"),
            ("tag-work", "工作", "#5D8AA8"),
            ("tag-child", "孩子", "#6B9B7D"),
            ("tag-travel", "旅游", "#D6A352"),
            ("tag-fixed", "固定支出", "#9B7CB1"),
            ("tag-temp", "临时支出", "#4F8D88")
        ]
        for (index, item) in nowTags.enumerated() {
            let tag = TagRecord(id: item.0, name: item.1, color: item.2, sortOrder: index,
                                createdAt: now, updatedAt: now)
            try tag.insert(db)
        }

        // Templates are user-created in v3; no accounts/templates are seeded.
    }

    /// Seeds a small set of generic quick-pick merchants once. Called from the
    /// v2 migration and safe to call on an empty/new database.
    static func seedDefaultMerchantsIfNeeded(db: Database) throws {
        let count = try MerchantPresetRecord.fetchCount(db)
        guard count == 0 else { return }
        let now = LedgerDateFormat.now()
        for (index, name) in defaultMerchants.enumerated() {
            let preset = MerchantPresetRecord(
                id: "merchant-preset-\(index + 1)", name: name, sortOrder: index,
                createdAt: now, updatedAt: now
            )
            try preset.insert(db)
        }
    }

    static func ensureSettings(db: Database, now: String = LedgerDateFormat.now()) throws {
        if try AppSettingsRecord.fetchOne(db, key: 1) == nil {
            let baseCurrency = CurrencyCatalog.recommendedBaseCurrency()
            try AppSettingsRecord(id: 1, currency: baseCurrency, appearance: AppearanceMode.system.rawValue,
                                  defaultType: .expense, backupReminderDays: 30,
                                  createdAt: now, updatedAt: now).insert(db)
        }
    }
}
