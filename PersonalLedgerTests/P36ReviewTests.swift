import XCTest
@testable import PersonalLedger

final class P36CategoryEditorLocalizationTests: XCTestCase {
    override func tearDown() {
        L10n.locale = Locale(identifier: "zh-Hans")
        super.tearDown()
    }

    func testUnmodifiedPresetEditorShowsLocalizedNameButSavesStoredName() throws {
        let dining = category("cat-expense-dining", "餐饮")
        let cases: [(String, String)] = [
            ("zh-Hans", "餐饮"), ("zh-Hant", "餐飲"), ("en", "Dining")
        ]
        for (identifier, expected) in cases {
            L10n.locale = Locale(identifier: identifier)
            XCTAssertEqual(CategoryEditorNamePolicy.initialName(for: dining), expected,
                           "the editor should use the same preset display name as the list")
            XCTAssertEqual(CategoryEditorNamePolicy.resolvedName(entered: expected, original: dining),
                           "餐饮", "icon/color-only saves must keep the stored canonical name")
            XCTAssertEqual(CategoryEditorNamePolicy.resolvedName(entered: "我的餐飲", original: dining),
                           "我的餐飲", "an actual text edit becomes the user's custom name")
        }
    }

    func testCategoryEditorTranslatesKnownNamesAndPreservesPersonalNames() {
        let custom = category("12345678-1234-1234-1234-123456789ABC", "餐饮")
        let renamed = category("cat-expense-dining", "我的餐饮")
        let system = category(SeedData.systemExpenseCategoryId, "待分类")
        for identifier in ["zh-Hans", "zh-Hant", "en"] {
            L10n.locale = Locale(identifier: identifier)
            XCTAssertEqual(CategoryEditorNamePolicy.initialName(for: custom), L10n.localized("餐饮"))
            XCTAssertEqual(CategoryEditorNamePolicy.initialName(for: renamed), "我的餐饮")
            XCTAssertEqual(CategoryEditorNamePolicy.resolvedName(entered: "我的餐饮", original: renamed),
                           "我的餐饮")
        }
        L10n.locale = Locale(identifier: "en")
        XCTAssertEqual(CategoryEditorNamePolicy.initialName(for: system), "Uncategorized")
        XCTAssertEqual(CategoryEditorNamePolicy.resolvedName(entered: "Uncategorized", original: system),
                       "待分类", "an untouched fixed system category must keep its canonical stored name")
    }

    private func category(_ id: String, _ name: String) -> CategoryRecord {
        CategoryRecord(id: id, name: name, type: .expense, parentId: nil, icon: "tag.fill",
                       color: "#5D8AA8", sortOrder: 0, isActive: true, isSystem: false,
                       createdAt: "", updatedAt: "")
    }
}

final class P36DemoDataLocalizationTests: XCTestCase {
    override func tearDown() {
        L10n.locale = Locale(identifier: "zh-Hans")
        super.tearDown()
    }

    func testDemoSeederUsesNaturalLocalizedNotesTagsAndMerchantsInAllThreeLanguages() throws {
        for (language, expectedTags, expectedPresets) in expectations {
            let manager = try TestSupport.manager()
            try DemoDataSeeder.seedIfEmpty(manager: manager, language: language)
            let transactions = try manager.read { try LedgerTransaction.fetchAll($0) }
            XCTAssertEqual(transactions.count, 28)
            XCTAssertEqual(Set(transactions.compactMap(\.note)).contains(language.note("豆浆和包子")), true)
            XCTAssertEqual(Set(transactions.compactMap(\.merchant)).contains("超市".demo(language)), true)

            let tags = try manager.read { try TagRecord.fetchAll($0) }
            for (id, expected) in expectedTags {
                XCTAssertEqual(tags.first(where: { $0.id == id })?.name, expected, "tag \(id)")
            }
            let presets = try manager.read { try MerchantPresetRecord.fetchAll($0) }
            for (id, expected) in expectedPresets {
                XCTAssertEqual(presets.first(where: { $0.id == id })?.name, expected, "preset \(id)")
            }
            // Categories remain canonical in storage; presentation uses stable IDs.
            let category = try manager.read {
                try CategoryRecord.fetchOne($0, key: "cat-expense-dining")
            }
            XCTAssertEqual(category?.name, "餐饮")
            if language == .english {
                let copy = transactions.compactMap(\.merchant) + transactions.compactMap(\.note)
                    + tags.map(\.name) + presets.map(\.name)
                XCTAssertFalse(copy.contains { $0.hasCJK }, "English demo data leaked Chinese: \(copy.filter(\.hasCJK))")
            }
        }
    }

    func testDemoSeederNeverAddsAnythingToAnExistingUserLedger() throws {
        let manager = try TestSupport.manager()
        let original = try TestSupport.addTransaction(manager: manager, merchant: "我的商户", note: "我的备注")
        try DemoDataSeeder.seedIfEmpty(manager: manager, language: .english)
        let transactions = try manager.read { try LedgerTransaction.fetchAll($0) }
        XCTAssertEqual(transactions.map(\.id), [original.id])
        XCTAssertEqual(transactions.first?.merchant, "我的商户")
        XCTAssertEqual(transactions.first?.note, "我的备注")
    }

    func testDemoDataLocaleDerivesFromSystemLanguage() {
        XCTAssertEqual(DemoDataLocale.forLanguage("zh-Hans"), .simplifiedChinese)
        XCTAssertEqual(DemoDataLocale.forLanguage("zh-Hant-TW"), .traditionalChinese)
        XCTAssertEqual(DemoDataLocale.forLanguage("zh-HK"), .traditionalChinese)
        XCTAssertEqual(DemoDataLocale.forLanguage("en-US"), .english)
        XCTAssertEqual(DemoDataLocale.forLanguage("en"), .english)
    }

    private var expectations: [(DemoDataLocale, [String: String], [String: String])] {
        [
            (.simplifiedChinese,
             ["tag-family": "家庭", "tag-work": "工作", "tag-travel": "旅游"],
             ["merchant-preset-1": "超市", "merchant-preset-2": "餐厅", "merchant-preset-4": "地铁"]),
            (.traditionalChinese,
             ["tag-family": "家庭", "tag-work": "工作", "tag-travel": "旅遊"],
             ["merchant-preset-1": "超市", "merchant-preset-2": "餐廳", "merchant-preset-4": "捷運"]),
            (.english,
             ["tag-family": "Family", "tag-work": "Work", "tag-travel": "Travel"],
             ["merchant-preset-1": "Supermarket", "merchant-preset-2": "Restaurant", "merchant-preset-4": "Metro"])
        ]
    }
}

private extension String {
    var hasCJK: Bool {
        unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
    }

    func demo(_ language: DemoDataLocale) -> String {
        language.merchant(self) ?? self
    }
}

final class P36LocalizationAuditTests: XCTestCase {
    override func tearDown() {
        L10n.locale = Locale(identifier: "zh-Hans")
        super.tearDown()
    }

    func testEveryCatalogValueMatchesSourcePlaceholderCountAndOrdinalSuffixIsGone() throws {
        let en = try XCTUnwrap(bundleJSON("LocalizationFallback"))
        let hant = try XCTUnwrap(bundleJSON("LocalizationFallback.zh-Hant"))
        XCTAssertEqual(Set(en.keys), Set(hant.keys))
        XCTAssertEqual(en["社区记账"], "Community Ledger")
        XCTAssertEqual(hant["社区记账"], "社群記帳")
        XCTAssertEqual(en["显示分类名称"], "Show category names")
        for (key, value) in en {
            XCTAssertEqual(value.components(separatedBy: "%arg").count,
                           key.components(separatedBy: "%arg").count,
                           "en placeholder count differs: \(key)")
        }
        for (key, value) in hant {
            XCTAssertEqual(value.components(separatedBy: "%arg").count,
                           key.components(separatedBy: "%arg").count,
                           "zh-Hant placeholder count differs: \(key)")
        }
        XCTAssertFalse(en.values.contains { $0.contains("%argth") || $0.contains("%argst") })
        XCTAssertEqual(en["反馈"], "Feedback")
        XCTAssertEqual(en["隐私政策"], "Privacy Policy")
        XCTAssertEqual(en["交易时间"], "Transaction time")
        XCTAssertEqual(en["交易货币"], "Transaction currency")
    }

    func testRuntimeTemplatesFillNewCsvCopyInSourceOrder() {
        let template = "CSV 第 %arg 条记录（从文件第 %arg 行开始）有 %arg 列，但表头有 %arg 列。列数不一致可能让金额、币种或备注错位；请给包含逗号的字段加双引号，或修正分隔符。已停止导入，未写入任何账单。"
        let filled = Self.fill(template, ["3", "4", "6", "5"])
        L10n.locale = Locale(identifier: "en")
        XCTAssertEqual(L10n.localized(filled),
                       "CSV record 3 (starting on file line 4) has 6 columns, but the header has 5. Mismatched columns can shift amounts, currencies or notes; put fields containing commas in double quotes or fix the delimiter. Import stopped; no transactions were written.")
        L10n.locale = Locale(identifier: "zh-Hant")
        XCTAssertEqual(L10n.localized(filled),
                       "CSV 第 3 條記錄（從檔案第 4 行開始）有 6 欄，但表頭有 5 欄。欄數不一致可能讓金額、幣種或備註錯位；請為包含逗號的欄位加上雙引號，或修正分隔符。已停止匯入，未寫入任何帳單。")
        L10n.locale = Locale(identifier: "en")
        XCTAssertFalse(L10n.localized(filled).contains("logical record"))
        XCTAssertFalse(L10n.localized(filled).contains("physical line"))

        let mergeTemplate = "将把「%arg」的 %arg 笔账单迁移到「%arg」，然后删除「%arg」。原账单金额、日期、标签与备注均不变。"
        let filledMerge = Self.fill(mergeTemplate, ["餐饮 / 娱乐", "3", "娱乐（一级）", "餐饮 / 娱乐"])
        L10n.locale = Locale(identifier: "en")
        XCTAssertEqual(
            L10n.localized(filledMerge),
            "\"餐饮 / 娱乐\" (3 bills) will be migrated to \"娱乐（一级）\", then \"餐饮 / 娱乐\" will be deleted. Amounts, dates, tags, and notes stay unchanged."
        )
        L10n.locale = Locale(identifier: "zh-Hant")
        XCTAssertEqual(
            L10n.localized(filledMerge),
            "將把「餐饮 / 娱乐」的 3 筆帳單遷移至「娱乐（一级）」，然後刪除「餐饮 / 娱乐」。原帳單金額、日期、標籤與備註均不變。"
        )

        let groupTemplate = "将把「%arg」原 %arg 笔直属账单移入新子分类「%arg」，并将所选 %arg 个分类归入「%arg」下。操作前会自动保存安全副本。"
        let filledGroup = Self.fill(groupTemplate, ["餐饮", "12", "其他餐饮", "2", "餐饮"])
        L10n.locale = Locale(identifier: "en")
        XCTAssertEqual(
            L10n.localized(filledGroup),
            "\"餐饮\" (12 direct bills) will move into new subcategory \"其他餐饮\", and the 2 selected categories will be grouped under \"餐饮\". A safety copy is saved first."
        )
        L10n.locale = Locale(identifier: "zh-Hant")
        XCTAssertEqual(
            L10n.localized(filledGroup),
            "將把「餐饮」原 12 筆直屬帳單移入新子分類「其他餐饮」，並將所選 2 個分類歸入「餐饮」下。操作前會自動儲存安全副本。"
        )
        L10n.locale = Locale(identifier: "en")
        XCTAssertEqual(L10n.localized("创建于 2026-12-25"), "Created 2026-12-25")
        XCTAssertEqual(L10n.localized("社区记账"), "Community Ledger")
        L10n.locale = Locale(identifier: "zh-Hant")
        XCTAssertEqual(L10n.localized("创建于 2026-12-25"), "建立於 2026-12-25")
        XCTAssertEqual(L10n.localized("社区记账"), "社群記帳")
    }

    func testEnglishAndTraditionalChineseHeadersAutoMapLocalizedDemoCSV() {
        let english = ImportColumnMapping.guessed(
            headers: ["Date", "Type", "Amount", "Currency", "Record ID", "Source ID", "Note"])
        XCTAssertEqual(english.date, "Date")
        XCTAssertEqual(english.type, "Type")
        XCTAssertEqual(english.amount, "Amount")
        XCTAssertEqual(english.currency, "Currency")
        XCTAssertEqual(english.recordId, "Record ID")
        XCTAssertEqual(english.sourceId, "Source ID")
        XCTAssertEqual(english.note, "Note")

        let hant = ImportColumnMapping.guessed(
            headers: ["日期", "類型", "原始金額", "原始幣種", "記錄ID", "來源ID", "備註"])
        XCTAssertEqual(hant.date, "日期")
        XCTAssertEqual(hant.type, "類型")
        XCTAssertEqual(hant.amount, "原始金額")
        XCTAssertEqual(hant.currency, "原始幣種")
        XCTAssertEqual(hant.recordId, "記錄ID")
        XCTAssertEqual(hant.sourceId, "來源ID")
        XCTAssertEqual(hant.note, "備註")
        XCTAssertNil(hant.category, "an unsupported field must stay unmapped rather than guessed")
    }

    func testBackupReminderExplanationIsInTheHelpCenter() {
        let topic = HelpContent.backup.first { $0.id == "backup-reminder" }
        XCTAssertNotNil(topic)
        XCTAssertTrue(topic?.body.contains("提醒只在数据管理页内出现") == true)
        XCTAssertFalse(HelpContent.faq.contains { $0.body.contains("http") })
    }

    private func bundleJSON(_ name: String) -> [String: String]? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode([String: String].self, from: data)
    }

    private static func fill(_ template: String, _ values: [String]) -> String {
        let parts = template.components(separatedBy: "%arg")
        var result = ""
        for (index, part) in parts.enumerated() {
            result += part
            if index < values.count { result += values[index] }
        }
        return result
    }
}
