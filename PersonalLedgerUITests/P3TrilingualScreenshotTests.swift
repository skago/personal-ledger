import XCTest

/// Visual evidence for the P3 localization pass. These are ordinary UI tests:
/// they launch the real app with a system language + region and navigate only
/// through shipping accessibility identifiers. Nothing is produced by mockups.
final class P3TrilingualScreenshotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private struct LanguageCase {
        let tag: String
        let appleLanguage: String
        let appleLocale: String
        let searchQuery: String
    }

    private let cases: [LanguageCase] = [
        LanguageCase(tag: "zh-Hans", appleLanguage: "zh-Hans", appleLocale: "zh_CN", searchQuery: "午餐"),
        LanguageCase(tag: "zh-Hant", appleLanguage: "zh-Hant", appleLocale: "zh_TW", searchQuery: "午餐"),
        LanguageCase(tag: "en", appleLanguage: "en", appleLocale: "en_US", searchQuery: "Lunch")
    ]

    func testScreenshotsSimplifiedChinese() { capture(cases[0]) }
    func testScreenshotsTraditionalChinese() { capture(cases[1]) }
    func testScreenshotsEnglish() { capture(cases[2]) }

    /// Dark appearance plus a large accessibility Dynamic Type size. The full
    /// navigation flow is reused so clipping/truncation is exercised on every
    /// required page, not just on the home screen.
    func testScreenshotsLargeTextAccessibilitySimplifiedChinese() {
        // Run this test with the simulator's system appearance set to dark
        // (`xcrun simctl ui <id> appearance dark`) for the dark-mode evidence.
        capture(cases[0],
                extraArguments: ["-UIPreferredContentSizeCategoryName",
                                 "UICTContentSizeCategoryAccessibilityXL"],
                prefix: "a11y-large-zh-Hans")
    }

    private func capture(_ language: LanguageCase, extraArguments: [String] = [],
                         prefix: String? = nil) {
        let namePrefix = prefix ?? language.tag
        var app = launch(language, seedDemo: true, seedSafetyBackup: true,
                         extraArguments: extraArguments)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        shot("\(namePrefix)-01-home")

        // Entry and category picker.
        tab(app, 2)
        XCTAssertTrue(app.buttons["quickEntry.category"].waitForExistence(timeout: 15))
        shot("\(namePrefix)-02-entry")
        app.buttons["quickEntry.category"].tap()
        XCTAssertTrue(app.buttons["quickEntry.category.close"].waitForExistence(timeout: 10))
        shot("\(namePrefix)-03-category-picker")
        app.buttons["quickEntry.category.close"].tap()

        // Search with a localized preset name (category IDs are stable).
        tab(app, 0)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 10))
        app.buttons["home.search"].tap()
        XCTAssertTrue(app.buttons["search.timeRange"].waitForExistence(timeout: 10))
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("\(language.searchQuery)\n")
        XCTAssertTrue(app.staticTexts["search.count"].waitForExistence(timeout: 10))
        shot("\(namePrefix)-04-search")

        // Trends and the category statistics sheet.
        tab(app, 1)
        XCTAssertTrue(app.buttons["analytics.periodTitle"].waitForExistence(timeout: 15))
        shot("\(namePrefix)-05-trends")
        let openStats = app.buttons["analytics.categoryStats.open"]
        scrollToHittable(openStats, app: app, maxSwipes: 16)
        openStats.tap()
        XCTAssertTrue(app.buttons["analytics.categoryStats.close"].waitForExistence(timeout: 10))
        shot("\(namePrefix)-06-category-stats")
        app.buttons["analytics.categoryStats.close"].tap()
        XCTAssertTrue(app.buttons["analytics.periodTitle"].waitForExistence(timeout: 10))

        // Me.
        tab(app, 3)
        XCTAssertTrue(app.buttons["manage.metric.transactions"].waitForExistence(timeout: 15))
        shot("\(namePrefix)-07-me")

        // Category management (localized preset names, not rewritten data).
        let categories = app.buttons["manage.categories"]
        scrollToHittable(categories, app: app)
        categories.tap()
        XCTAssertTrue(app.buttons["categories.add"].waitForExistence(timeout: 10))
        shot("\(namePrefix)-08-categories")
        back(app)
        XCTAssertTrue(categories.waitForExistence(timeout: 10))

        // Data management → safety copies → detail.
        let data = app.buttons["manage.data"]
        scrollToHittable(data, app: app)
        data.tap()
        Thread.sleep(forTimeInterval: 1.6)
        shot("\(namePrefix)-09-data-management")
        let safety = app.buttons["data.safetyBackups"]
        scrollToHittable(safety, app: app)
        safety.tap()
        let firstSafety = app.buttons["safetyBackup.row.0"]
        XCTAssertTrue(firstSafety.waitForExistence(timeout: 15))
        shot("\(namePrefix)-10-safety-copies")
        scrollToHittable(firstSafety, app: app)
        firstSafety.tap()
        let restore = app.buttons["safetyBackup.detail.restore"]
        scrollToHittable(restore, app: app, maxSwipes: 24)
        XCTAssertTrue(restore.exists)
        shot("\(namePrefix)-11-safety-copy-detail")
        back(app)
        XCTAssertTrue(app.buttons["safetyBackup.row.0"].waitForExistence(timeout: 10))
        back(app)
        XCTAssertTrue(app.buttons["data.safetyBackups"].waitForExistence(timeout: 10))
        back(app)

        // Help → feedback composer → About.
        let help = app.buttons["manage.help"]
        scrollToHittable(help, app: app)
        help.tap()
        XCTAssertTrue(app.buttons["help.topic.first-entry"].waitForExistence(timeout: 10))
        shot("\(namePrefix)-12-help")
        let problem = app.buttons["help.feedback.problem"]
        scrollToHittable(problem, app: app)
        problem.tap()
        XCTAssertTrue(app.textFields["feedback.summary"].waitForExistence(timeout: 10))
        shot("\(namePrefix)-13-feedback-form")
        back(app)
        XCTAssertTrue(problem.waitForExistence(timeout: 10))
        back(app)

        let about = app.buttons["manage.about"]
        scrollToHittable(about, app: app)
        about.tap()
        XCTAssertTrue(app.buttons["about.privacy"].waitForExistence(timeout: 10))
        shot("\(namePrefix)-14-about")
        app.terminate()

        // A deterministic import fixture gives a real CSV mapping → preview
        // screen without automating the system Files picker.
        app = launch(language, seedDemo: false, seedImportReview: true,
                     extraArguments: extraArguments)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        tab(app, 3)
        XCTAssertTrue(app.buttons["manage.metric.transactions"].waitForExistence(timeout: 15))
        let dataAgain = app.buttons["manage.data"]
        scrollToHittable(dataAgain, app: app)
        dataAgain.tap()
        XCTAssertTrue(app.buttons["import.next"].waitForExistence(timeout: 20))
        shot("\(namePrefix)-15-import-mapping")
        app.buttons["import.next"].tap()
        XCTAssertTrue(app.buttons["import.confirm"].waitForExistence(timeout: 20))
        shot("\(namePrefix)-16-import-preview")
        app.terminate()
    }

    private func launch(_ language: LanguageCase, seedDemo: Bool,
                        seedSafetyBackup: Bool = false,
                        seedImportReview: Bool = false,
                        extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = [
            "-uiTesting", "YES", "-resetStore", "YES",
            seedDemo ? "-seedDemo" : "-seedEmpty", "YES",
            "-AppleLanguages", "(\(language.appleLanguage))",
            "-AppleLocale", language.appleLocale
        ]
        if seedSafetyBackup { arguments += ["-seedSafetyBackup", "YES"] }
        if seedImportReview { arguments += ["-seedImportReview", "YES"] }
        arguments += extraArguments
        app.launchArguments = arguments
        app.launch()
        return app
    }

    private func tab(_ app: XCUIApplication, _ index: Int) {
        let buttons = app.tabBars.buttons
        XCTAssertGreaterThan(buttons.count, index)
        let button = buttons.element(boundBy: index)
        XCTAssertTrue(button.waitForExistence(timeout: 8))
        button.tap()
    }

    private func back(_ app: XCUIApplication) {
        let button = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
    }

    private func scrollToHittable(_ element: XCUIElement, app: XCUIApplication, maxSwipes: Int = 14) {
        var count = 0
        while !(element.exists && element.isHittable) && count < maxSwipes {
            app.swipeUp()
            count += 1
        }
        count = 0
        while !(element.exists && element.isHittable) && count < maxSwipes {
            app.swipeDown()
            count += 1
        }
        XCTAssertTrue(element.exists && element.isHittable,
                      "Element \(element.identifier) should be reachable by scrolling")
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
