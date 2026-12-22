import XCTest

/// P4.1.3 screenshot evidence: natural copy, statistics help, large amounts
/// across currencies, and adaptive reflow at AccessibilityXL/XXXL. Every image
/// is an XCUIScreen capture from the real SwiftUI page in the iOS Simulator.
final class P413ReviewScreenshotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(scenario: String, language: String = "zh-Hans",
                        locale: String = "zh_CN", extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = [
            "-uiTesting", "YES",
            "-resetStore", "YES",
            "-reviewScenario", scenario,
            "-uiTestReviewToday", "2026-12-21",
            "-AppleLanguages", "(\(language))",
            "-AppleLocale", locale
        ]
        arguments += extra
        app.launchArguments = arguments
        app.launch()
        return app
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func any(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[id]
    }

    private func tab(_ app: XCUIApplication, _ index: Int) {
        let button = app.tabBars.buttons.element(boundBy: index)
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
    }

    private func openFromStats(_ app: XCUIApplication) {
        tab(app, 1)
        let entry = app.buttons["analytics.financialReview"]
        XCTAssertTrue(entry.waitForExistence(timeout: 20))
        scrollToHittable(entry, app: app)
        entry.tap()
        XCTAssertTrue(app.buttons["review.monthTitle"].waitForExistence(timeout: 20))
        XCTAssertTrue(any("review.insight.headline", in: app).waitForExistence(timeout: 15))
    }

    private func scrollToHittable(_ element: XCUIElement, app: XCUIApplication,
                                  maxSwipes: Int = 24) {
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

    private func scrollToTop(_ app: XCUIApplication) {
        let title = app.buttons["review.monthTitle"]
        var count = 0
        while !(title.exists && title.isHittable) && count < 22 {
            app.swipeDown()
            count += 1
        }
    }

    private func expandBasis(_ app: XCUIApplication) {
        let toggle = app.buttons["review.main.evidenceToggle"]
        scrollToHittable(toggle, app: app)
        toggle.tap()
        XCTAssertTrue(any("review.basis.title", in: app).waitForExistence(timeout: 10))
    }

    private func openRelatedBills(_ app: XCUIApplication) {
        scrollToTop(app)
        let related = app.buttons["review.insight.relatedBills"]
        scrollToHittable(related, app: app)
        related.tap()
        XCTAssertTrue(any("review.bills.totalAmount", in: app).waitForExistence(timeout: 20))
    }

    private func captureHomeBasisBills(tag: String, app: XCUIApplication) {
        shot(tag + "-home")
        if tag.contains("AXL") || tag.contains("XXXL") {
            app.swipeUp()
            shot(tag + "-home-summary")
        }
        expandBasis(app)
        shot(tag + "-basis")
        if tag.contains("AXL") || tag.contains("XXXL") {
            app.swipeUp()
            shot(tag + "-basis-detail")
        }
        openRelatedBills(app)
        shot(tag + "-bills")
        if tag.contains("AXL") || tag.contains("XXXL") {
            // The stacked accessibility row is below the large summary; scroll
            // once and capture the actual amount column as evidence.
            app.swipeUp()
            shot(tag + "-bills-row")
        }
    }

    func testLargeAmountCurrenciesAndEnglishLongLabels() {
        let cases: [(scenario: String, lang: String, locale: String, tag: String)] = [
            ("largeCNY", "zh-Hans", "zh_CN", "p413-large-cny-zh-Hans"),
            ("largeCNY", "en", "en_US", "p413-large-cny-en-long-symbol"),
            ("largeUSD", "en", "en_US", "p413-large-usd-en"),
            ("largeJPY", "en", "en_US", "p413-large-jpy-en"),
            ("largeKRW", "en", "en_US", "p413-large-krw-en"),
            ("largeKWD", "en", "en_US", "p413-large-kwd-en")
        ]
        for item in cases {
            let app = launch(scenario: item.scenario, language: item.lang, locale: item.locale)
            openFromStats(app)
            captureHomeBasisBills(tag: item.tag, app: app)
            app.terminate()
        }
    }

    func testLargeAmountsAccessibilityXLAndXXXL() {
        for (size, tag) in [
            ("UICTContentSizeCategoryAccessibilityXL", "AXL"),
            ("UICTContentSizeCategoryAccessibilityXXXL", "XXXL")
        ] {
            let app = launch(scenario: "largeCNY",
                             extra: ["-UIPreferredContentSizeCategoryName", size])
            openFromStats(app)
            captureHomeBasisBills(tag: "p413-large-cny-\(tag)", app: app)
            app.terminate()
        }
    }

    func testNaturalCopyAndOfflineStatisticsHelp() {
        let app = launch(scenario: "standard")
        openFromStats(app)
        shot("p413-copy-review-home")
        expandBasis(app)
        shot("p413-copy-review-basis")
        let help = app.buttons["review.help.statistics"]
        scrollToHittable(help, app: app)
        help.tap()
        XCTAssertTrue(app.buttons["review.help.close"].waitForExistence(timeout: 15))
        shot("p413-help-statistics-list")
        let topic = app.buttons["help.topic.monthly-review"]
        scrollToHittable(topic, app: app)
        topic.tap()
        XCTAssertTrue(app.staticTexts["月度回顾怎样统计？"].waitForExistence(timeout: 10))
        shot("p413-help-statistics-article")
    }
    func testAccessibilityStreakReflow() {
        for (size, tag) in [
            ("UICTContentSizeCategoryAccessibilityXL", "AXL"),
            ("UICTContentSizeCategoryAccessibilityXXXL", "XXXL")
        ] {
            let app = launch(scenario: "standard",
                             extra: ["-UIPreferredContentSizeCategoryName", size])
            openFromStats(app)
            let streak = any("review.streak.headline", in: app)
            scrollToHittable(streak, app: app)
            shot("p413-streak-\(tag)-headline")
            let month = app.buttons["review.streak.month.0"]
            scrollToHittable(month, app: app)
            shot("p413-streak-\(tag)-months")
            app.terminate()
        }
    }
    /// Runs on the small-screen / large-screen device condition passes; it is
    /// not part of the standard-device run. Verifies the 12,345,678.90 layout
    /// within the smaller 375-point-class viewport.
    func testLargeAmountOnCurrentDevice() {
        let app = launch(scenario: "largeCNY")
        openFromStats(app)
        captureHomeBasisBills(tag: "p413-large-cny-device", app: app)
    }
}
