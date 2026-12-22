import XCTest
@testable import PersonalLedger

final class P3LocalizationTests: XCTestCase {
    override func tearDown() {
        L10n.locale = Locale(identifier: "zh-Hans")
        super.tearDown()
    }

    func testTraditionalChineseIsAnExplicitLanguageAndSystemTraditionalVariantsResolveToIt() {
        XCTAssertEqual(AppLanguage.normalize("zh-Hant"), .traditionalChinese)
        XCTAssertEqual(AppLanguage.resolvedLocale(stored: "zh-Hant").identifier, "zh-Hant")
        XCTAssertTrue(AppLanguage.allCases.contains(.traditionalChinese))
        XCTAssertEqual(AppLanguage.allCases.count, 4)
        XCTAssertNotEqual(AppLanguage.resolvedLocale(stored: "zh-Hans").identifier,
                          AppLanguage.resolvedLocale(stored: "zh-Hant").identifier)
    }

    func testAllCatalogFallbackEntriesHaveAllThreeLanguagesAndHantRuntimeLooksUpTemplateStrings() throws {
        let english = try XCTUnwrap(bundleJSON("LocalizationFallback"))
        let hant = try XCTUnwrap(bundleJSON("LocalizationFallback.zh-Hant"))
        XCTAssertEqual(Set(english.keys), Set(hant.keys))
        XCTAssertGreaterThanOrEqual(english.count, 1513)
        XCTAssertFalse(english.values.contains { $0.isEmpty })
        XCTAssertFalse(hant.values.contains { $0.isEmpty })
        XCTAssertEqual(english["帮助与反馈"], "Help & feedback")
        XCTAssertEqual(hant["待分类"], "待分類")

        L10n.locale = Locale(identifier: "zh-Hant")
        XCTAssertEqual(L10n.localized("已选 2 个分类"), "已選 2 個分類",
                       "runtime templates use Hant placeholders rather than returning the source key")
        XCTAssertEqual(L10n.localized("保存语言失败：磁碟已滿"), "儲存語言失敗：磁碟已滿")
        XCTAssertEqual(L10n.localized("早餐"), "早餐")
        L10n.locale = Locale(identifier: "en")
        XCTAssertEqual(L10n.localized("帮助与反馈"), "Help & feedback")
        XCTAssertEqual(L10n.localized("待分类"), "Uncategorized")
        // Specific templates must win over a generic "%arg %arg" candidate.
        XCTAssertEqual(L10n.localized("3 个子分类"), "Subcategories: 3")
        XCTAssertEqual(L10n.localized("4 个子分类"), "Subcategories: 4")
        XCTAssertEqual(L10n.localized("共 18 笔"), "Entries: 18")
        XCTAssertEqual(L10n.localized("共 2 笔"), "Entries: 2")
    }

    func testPresetCategoryLocalizationIsStableIDBasedAndConservative() {
        let dining = category("cat-expense-dining", "餐饮")
        let rerendered = category("cat-expense-dining", "我的餐饮")
        let userCreatedSameName = category("6A847E9A-C1D8-4674-98C1-CC29FE58D76C", "餐饮")
        let presetWithChangedName = category("cat-expense-breakfast", "早餐")
        let wrongIDName = category("cat-expense-breakfast", "午餐")
        let system = category(SeedData.systemExpenseCategoryId, "待分类")

        L10n.locale = Locale(identifier: "en")
        XCTAssertEqual(dining.displayName, "Dining")
        XCTAssertEqual(rerendered.displayName, "我的餐饮", "a renamed preset keeps the user's text")
        XCTAssertEqual(userCreatedSameName.displayName, "餐饮", "same Chinese name without the preset ID is never translated")
        XCTAssertEqual(presetWithChangedName.displayName, "Breakfast")
        XCTAssertEqual(wrongIDName.displayName, "午餐", "a preset ID plus a non-default stored name stays verbatim")
        XCTAssertEqual(system.displayName, "Uncategorized")

        L10n.locale = Locale(identifier: "zh-Hant")
        XCTAssertEqual(dining.displayName, "餐飲")
        XCTAssertEqual(rerendered.displayName, "我的餐饮")
        XCTAssertEqual(userCreatedSameName.displayName, "餐饮")
        XCTAssertEqual(system.displayName, "待分類")
        L10n.locale = Locale(identifier: "zh-Hans")
        XCTAssertEqual(dining.displayName, "餐饮")
    }

    func testLanguageSwitchDoesNotRewriteStoredCategoryNamesAndCSVKeepsCanonicalNames() throws {
        let manager = try TestSupport.manager()
        try TestSupport.addTransaction(manager: manager, categoryId: "cat-expense-clothes",
                                       merchant: "原商户", note: "原备注")
        let repo = TransactionRepository(manager: manager)
        let before = try XCTUnwrap(try repo.allDetails(matching: SearchFilter()).first)
        let beforeNames = try manager.read { try CategoryRecord.fetchAll($0) }
            .map { "\($0.id)=\($0.name)" }.sorted()

        for identifier in ["en", "zh-Hant", "zh-Hans"] {
            L10n.locale = Locale(identifier: identifier)
            let after = try XCTUnwrap(try repo.allDetails(matching: SearchFilter()).first)
            XCTAssertEqual(after.category.id, "cat-expense-clothes")
            XCTAssertEqual(after.category.name, "服饰")
            XCTAssertEqual(CategoryDisplay.name(id: after.category.id, storedName: after.category.name),
                           after.category.displayName)
            let row = CSVExportService.row(for: after)
            XCTAssertEqual(row[9], "购物", "CSV keeps the durable stored parent name in every interface language")
            XCTAssertEqual(row[10], "服饰", "CSV keeps the durable stored category name in every interface language")
            XCTAssertEqual(row[12], "原商户")
            XCTAssertEqual(row[13], "原备注")
        }
        let afterNames = try manager.read { try CategoryRecord.fetchAll($0) }
            .map { "\($0.id)=\($0.name)" }.sorted()
        XCTAssertEqual(beforeNames, afterNames, "language switching is presentation-only")
        XCTAssertEqual(before.category.id, "cat-expense-clothes")
    }

    func testKeywordSearchFindsLocalizedPresetCategoryWithoutChangingStoredName() throws {
        let manager = try TestSupport.manager()
        try TestSupport.addTransaction(manager: manager, categoryId: "cat-expense-clothes",
                                       note: "localization search fixture")
        let repo = TransactionRepository(manager: manager)

        L10n.locale = Locale(identifier: "en")
        let english = try repo.search(filter: SearchFilter(keyword: "Clothing"))
        XCTAssertEqual(english.totalCount, 1, "an English keyword should find the preset by stable ID")
        XCTAssertEqual(english.items.first?.category.name, "服饰")
        XCTAssertTrue(try repo.search(filter: SearchFilter(keyword: "服饰")).totalCount >= 1)

        L10n.locale = Locale(identifier: "zh-Hant")
        XCTAssertEqual(try repo.search(filter: SearchFilter(keyword: "服飾")).totalCount, 1)
        XCTAssertTrue(try repo.search(filter: SearchFilter(keyword: "服饰")).totalCount >= 1)
    }

    func testLanguageAndRegionComposeIndependentlyAcrossLocaleMatrix() {
        let regions = ["US", "GB", "DE", "FR", "JP", "CN", "TW", "HK", "AU", "CA"]
        for region in regions {
            let locale = AppLanguage.resolvedLocale(stored: "en", regionIdentifier: region)
            XCTAssertEqual(locale.region?.identifier, region)
            XCTAssertEqual(locale.language.languageCode?.identifier, "en")
            XCTAssertEqual(locale.identifier, "en-\(region)")
        }
        XCTAssertEqual(AppLanguage.resolvedLocale(stored: "zh-Hant", regionIdentifier: "TW").identifier, "zh-Hant-TW")
        XCTAssertEqual(AppLanguage.resolvedLocale(stored: "zh-Hans", regionIdentifier: "US").identifier, "zh-Hans-US")
        XCTAssertEqual(AppLanguage.resolvedLocale(stored: "zh-Hans", regionIdentifier: "US").language.languageCode?.identifier, "zh")

        L10n.locale = Locale(identifier: "en-US")
        let usMoney = CurrencyDisplay.money(minor: 123_456, currencyCode: "USD")
        L10n.locale = Locale(identifier: "en-DE")
        let deMoney = CurrencyDisplay.money(minor: 123_456, currencyCode: "USD")
        XCTAssertNotEqual(usMoney, deMoney, "decimal separators follow the region, not just the English language")

        let date = DateOnly(year: 2026, month: 3, day: 1)!
        L10n.locale = Locale(identifier: "en-US")
        let usDate = DateDisplay.shortDay(date)
        L10n.locale = Locale(identifier: "en-GB")
        let gbDate = DateDisplay.shortDay(date)
        XCTAssertNotEqual(usDate, gbDate, "day/month order follows the region-specific locale")
        L10n.locale = Locale(identifier: "zh-Hans-CN")
        XCTAssertTrue(DateDisplay.weekday(date).hasPrefix("周"))
        L10n.locale = Locale(identifier: "zh-Hant-TW")
        XCTAssertTrue(DateDisplay.weekday(date).hasPrefix("週"))
    }

    func testBackupMadeInOneLanguageRestoresCanonicalCategoryIdentityInAnotherLanguage() throws {
        let directory = try TestSupport.makeTemporaryDirectory(prefix: "PLP3BackupLocale")
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = try DatabaseManager(url: directory.appendingPathComponent("source.sqlite"))
        try TestSupport.addTransaction(manager: source, categoryId: "cat-expense-clothes",
                                       merchant: "商户原名", note: "备注原名")
        let data = try BackupService.encode(try BackupService.makeBackup(manager: source))

        L10n.locale = Locale(identifier: "en-US")
        let decoded = try BackupService.decode(data: data)
        XCTAssertEqual(decoded.categories.first(where: { $0.id == "cat-expense-clothes" })?.name, "服饰")

        let target = try DatabaseManager(url: directory.appendingPathComponent("target.sqlite"))
        L10n.locale = Locale(identifier: "zh-Hant-TW")
        _ = try BackupService.restore(data: data, manager: target)
        let category = try target.read {
            try CategoryRecord.fetchOne($0, key: "cat-expense-clothes")
        }
        XCTAssertEqual(category?.id, "cat-expense-clothes")
        XCTAssertEqual(category?.name, "服饰", "backup text stays language-neutral; display translation is by stable ID")
        XCTAssertEqual(category?.displayName, "服飾")
        let detail = try XCTUnwrap(try TransactionRepository(manager: target)
            .allDetails(matching: SearchFilter()).first)
        XCTAssertEqual(detail.transaction.categoryId, "cat-expense-clothes")
        XCTAssertEqual(detail.transaction.note, "备注原名")
        XCTAssertEqual(detail.transaction.merchant, "商户原名")
    }

    private func category(_ id: String, _ name: String) -> CategoryRecord {
        CategoryRecord(id: id, name: name, type: .expense, parentId: nil, icon: "tag.fill",
                       color: "#5D8AA8", sortOrder: 0, isActive: true, isSystem: false,
                       createdAt: "", updatedAt: "")
    }

    private func bundleJSON(_ name: String) -> [String: String]? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode([String: String].self, from: data)
    }
}

final class P3SupportTests: XCTestCase {
    override func tearDown() {
        L10n.locale = Locale(identifier: "zh-Hans")
        super.tearDown()
    }

    func testHelpCatalogHasFourteenDistinctOfflineTopics() {
        let topics = HelpContent.faq + HelpContent.backup + HelpContent.importExport
        XCTAssertEqual(topics.count, 14)
        XCTAssertEqual(HelpContent.totalTopics, 14)
        XCTAssertEqual(Set(topics.map(\.id)).count, 14)
        XCTAssertTrue(topics.allSatisfy { !$0.title.trimmed.isEmpty && $0.body.count > 20 })
        XCTAssertFalse(HelpContent.faq.contains { $0.body.contains("http") })
    }

    func testSupportConfigurationHasNoInventedEmailAndHasRealHTTPSDestinations() throws {
        let current = SupportConfiguration.current
        XCTAssertNil(current.supportEmail, "D-10 is unresolved; a fake support address must not ship")
        XCTAssertNil(current.configuredSupportEmail)
        XCTAssertFalse(current.hasSupportEmail)
        for url in [current.repositoryURL, current.issuesURL, current.discussionsURL,
                    current.securityAdvisoryURL, current.privacyURL(for: Locale(identifier: "en")),
                    current.supportPageURL(for: Locale(identifier: "zh-Hans"))] {
            XCTAssertEqual(url.scheme, "https")
        }
        XCTAssertTrue(current.privacyURL(for: Locale(identifier: "en")).absoluteString.hasSuffix("/privacy/"))
        XCTAssertTrue(current.privacyURL(for: Locale(identifier: "zh-Hans")).absoluteString.hasSuffix("/privacy/zh-Hans/"))
        XCTAssertTrue(current.privacyURL(for: Locale(identifier: "zh-Hant")).absoluteString.hasSuffix("/privacy/zh-Hant/"))
        XCTAssertTrue(current.supportPageURL(for: Locale(identifier: "zh-Hant")).absoluteString.hasSuffix("/support/zh-Hant/"))

        let configured = SupportConfiguration(supportEmail: " support@example.invalid ")
        XCTAssertTrue(configured.hasSupportEmail)
        XCTAssertEqual(configured.configuredSupportEmail, "support@example.invalid")
    }

    func testFeedbackTemplateOnlyUsesFieldsAndNonIdentifyingEnvironmentData() {
        L10n.locale = Locale(identifier: "en")
        let environment = FeedbackEnvironment(appVersion: "9.9.9 (99)", iosVersion: "iOS 26.5",
                                               deviceModel: "iPhone17,1", interfaceLanguage: "English",
                                               region: "TW")
        let draft = FeedbackDraft(kind: .problem, environment: environment,
                                  summary: "Test summary", details: "Test details",
                                  steps: "1. A step", expected: "Expected A", actual: "Actual B",
                                  reproducibility: .yes)
        XCTAssertTrue(draft.canPreview)
        let text = draft.renderedText
        XCTAssertTrue(text.contains("Feedback type: Problem"))
        XCTAssertTrue(text.contains("Summary: Test summary"))
        XCTAssertTrue(text.contains("Details: Test details"))
        XCTAssertTrue(text.contains("App version: 9.9.9 (99)"))
        XCTAssertTrue(text.contains("iOS version: iOS 26.5"))
        XCTAssertTrue(text.contains("Device model: iPhone17,1"))
        XCTAssertTrue(text.contains("Interface language: English"))
        XCTAssertTrue(text.contains("Region: TW"))
        XCTAssertFalse(text.contains("ledger.sqlite"))
        XCTAssertFalse(text.contains("Transaction"))
        XCTAssertFalse(FeedbackDraft(environment: environment).canPreview)
    }

    func testFeedbackKindsAndReproducibilityAllHaveBothRuntimeLanguages() {
        for language in ["en", "zh-Hant"] {
            L10n.locale = Locale(identifier: language)
            for kind in FeedbackKind.allCases { XCTAssertFalse(L10n.localized(kind.titleKey).isEmpty) }
            for value in FeedbackReproducibility.allCases { XCTAssertFalse(L10n.localized(value.titleKey).isEmpty) }
            XCTAssertNotEqual(L10n.localized("反馈类型"), "反馈类型")
        }
    }
}
