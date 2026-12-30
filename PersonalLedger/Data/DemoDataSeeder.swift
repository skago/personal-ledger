import Foundation
import GRDB

/// Debug/UI-test fixture only. Production builds never call this seeder.
enum DemoDataSeeder {
    static func seedIfEmpty(manager: DatabaseManager,
                            language: DemoDataLocale = .current) throws {
        try manager.write { db in
            guard try LedgerTransaction.fetchCount(db) == 0 else { return }
            let today = DateOnly.today()
            let now = LedgerDateFormat.now()
            let samples: [(Int, TransactionType, Int64, String, String?, String?, [String], String?)] = [
                (0, .expense, 1500, "cat-expense-breakfast", nil, "豆浆和包子", ["tag-family"], "demo-01"),
                (-1, .expense, 3000, "cat-expense-lunch", "食堂", nil, ["tag-work"], "demo-02"),
                (-1, .expense, 5000, "cat-expense-taxi", "回家", "临时打车", ["tag-work"], "demo-03"),
                (-2, .expense, 12800, "cat-expense-dinner", "小馆", "朋友聚餐", ["tag-family"], "demo-04"),
                (-3, .expense, 8650, "cat-expense-daily", "超市", "家庭日用品", ["tag-family"], "demo-05"),
                (-4, .income, 850000, "cat-income-salary", "公司", "本月工资", [], "demo-06"),
                (-5, .expense, 500, "cat-expense-metro", nil, "通勤", ["tag-work"], "demo-07"),
                (-6, .expense, 2800, "cat-expense-snack", "咖啡店", "和朋友喝咖啡", ["tag-work"], "demo-08"),
                (-7, .expense, 7600, "cat-expense-fun", "电影院", "周末电影", [], "demo-09"),
                (-8, .expense, 260000, "cat-expense-rent", "房东", "十二月房租", ["tag-fixed"], "demo-10"),
                (-9, .expense, 12650, "cat-expense-utilities", nil, "电费", ["tag-fixed"], "demo-11"),
                (-10, .expense, 5800, "cat-expense-education", "书店", "学习用书", ["tag-child"], "demo-12"),
                (-11, .expense, 23900, "cat-expense-clothes", nil, "冬季外套", [], "demo-13"),
                (-12, .income, 120000, "cat-income-bonus", "公司", "季度奖金", [], "demo-14"),
                (-13, .expense, 3550, "cat-expense-health", "药房", "常备药", [], "demo-15"),
                (-14, .expense, 1880, "cat-expense-snack", nil, "周末零食", [], "demo-16"),
                // Previous months make period navigation and comparisons visible.
                (-17, .expense, 3100, "cat-expense-lunch", nil, nil, [], "demo-17"),
                (-20, .income, 850000, "cat-income-salary", "公司", "上月工资", [], "demo-18"),
                (-24, .expense, 260000, "cat-expense-rent", "房东", "上月房租", ["tag-fixed"], "demo-19"),
                (-27, .expense, 399900, "cat-expense-digital", "苹果", "无线耳机", [], "demo-20"),
                (-31, .expense, 21800, "cat-expense-dinner", "火锅店", "朋友聚会", ["tag-family"], "demo-21"),
                (-35, .expense, 6400, "cat-expense-taxi", nil, nil, [], "demo-22"),
                (-40, .income, 850000, "cat-income-salary", "公司", "工资", [], "demo-23"),
                (-45, .expense, 260000, "cat-expense-rent", "房东", "房租", ["tag-fixed"], "demo-24"),
                (-47, .expense, 8800, "cat-expense-daily", "便利店", nil, [], "demo-25"),
                (-55, .income, 850000, "cat-income-salary", "公司", "工资", [], "demo-26"),
                (-60, .expense, 18000, "cat-expense-snack", "餐厅", "家庭晚餐", ["tag-family"], "demo-27"),
                (-70, .expense, 5600, "cat-expense-education", "书店", nil, [], "demo-28")
            ]
            let currency = CurrencyCatalog.normalizedCode(try AppSettingsRecord.fetchOne(db, key: 1)?.currency)
            for (offset, type, amount, categoryId, merchant, note, tagIds, sourceId) in samples {
                let date = today.adding(days: offset)
                let transaction = LedgerTransaction(
                    id: "demo-tx-\(sourceId ?? UUID().uuidString)",
                    type: type, amountMinor: amount, transactionDate: date.string,
                    categoryId: categoryId, merchant: language.merchant(merchant),
                    note: note.map { language.note($0) },
                    createdAt: now, updatedAt: now, importBatchId: nil, sourceRecordId: sourceId,
                    originalCurrency: currency, baseCurrency: currency, baseAmountMinor: amount,
                    conversionStatus: "converted"
                )
                try transaction.insert(db)
                for tagId in tagIds {
                    try TransactionTagRecord(transactionId: transaction.id, tagId: tagId).insert(db)
                }
            }

            // The default tags and merchant presets are seeded in Chinese by
            // SeedData. For this isolated DEBUG demo only, give them the
            // screenshot language's natural words. IDs, relations and every
            // normal user database stay untouched.
            for tag in try TagRecord.fetchAll(db) {
                let localized = language.tagName(id: tag.id, original: tag.name)
                if localized != tag.name {
                    try db.execute(sql: "UPDATE tags SET name = ? WHERE id = ?",
                                   arguments: [localized, tag.id])
                }
            }
            for preset in try MerchantPresetRecord.fetchAll(db) {
                guard let index = Int(preset.id.replacingOccurrences(of: "merchant-preset-", with: "")) else { continue }
                let localized = language.merchantPreset(index: index - 1, original: preset.name)
                if localized != preset.name {
                    try db.execute(sql: "UPDATE merchant_presets SET name = ? WHERE id = ?",
                                   arguments: [localized, preset.id])
                }
            }
        }
    }
}
