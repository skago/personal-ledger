import XCTest

/// Real iOS Simulator screenshot tour for P4.1.2. Every image is captured from
/// the shipped SwiftUI view (never the HTML prototype) against the DEBUG
/// deterministic review scenario. Attachments are exported with
/// xcresulttool and stored under docs/screenshots/v1.8.8/p4.1.2/.
final class P412FinancialReviewScreenshotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(scenario: String = "standard",
                        asOf: String = "2026-12-21",
                        language: String = "zh-Hans",
                        appleLocale: String = "zh_CN",
                        extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = [
            "-uiTesting", "YES",
            "-resetStore", "YES",
            "-reviewScenario", scenario,
            "-uiTestReviewToday", asOf,
            "-AppleLanguages", "(\(language))",
            "-AppleLocale", appleLocale
        ]
        arguments += extraArguments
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

    private func any(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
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
    }

    private func goBack(_ app: XCUIApplication) {
        let button = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
        Thread.sleep(forTimeInterval: 0.6)
    }

    private func scrollToHittable(_ element: XCUIElement, app: XCUIApplication,
                                  maxSwipes: Int = 16) {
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
        while !(title.exists && title.isHittable) && count < 18 {
            app.swipeDown()
            count += 1
        }
        XCTAssertTrue(title.exists && title.isHittable)
    }

    // MARK: - Main standard tour (01, 03-10, 16-18, 02)

    func testStandardChineseReviewTour() {
        let app = launch()
        tab(app, 1)
        let entry = app.buttons["analytics.financialReview"]
        XCTAssertTrue(entry.waitForExistence(timeout: 20))
        shot("p412-01-stats-entry")
        scrollToHittable(entry, app: app)
        entry.tap()
        XCTAssertTrue(app.buttons["review.monthTitle"].waitForExistence(timeout: 20))
        XCTAssertTrue(any("review.insight.headline", in: app).waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.4)
        shot("p412-03-month-home")

        let evidenceToggle = app.buttons["review.main.evidenceToggle"]
        scrollToHittable(evidenceToggle, app: app)
        evidenceToggle.tap()
        XCTAssertTrue(any("review.basis.total", in: app).waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.3)
        shot("p412-04-basis-expanded")

        // Back to the change-source list after collapsing the basis.
        scrollToTop(app)
        let sourcesTitle = app.staticTexts["变化来源"]
        scrollToHittable(sourcesTitle, app: app)
        shot("p412-05-change-sources")

        let streakHeadline = any("review.streak.headline", in: app)
        scrollToHittable(streakHeadline, app: app)
        shot("p412-06-streak")

        // Shopping current / previous related bills.
        let shoppingSource = app.buttons["review.source.bills.cat-expense-shopping"]
        scrollToHittable(shoppingSource, app: app)
        shoppingSource.tap()
        XCTAssertTrue(any("review.bills.totalAmount", in: app).waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 0.4)
        shot("p412-07-shopping-current-bills")
        app.buttons["review.bills.tab.1"].tap()
        Thread.sleep(forTimeInterval: 0.8)
        shot("p412-08-shopping-previous-bills")

        goBack(app)
        let august = any("review.streak.month.0", in: app)
        scrollToHittable(august, app: app)
        august.tap()
        XCTAssertTrue(any("review.bills.totalAmount", in: app).waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 0.4)
        shot("p412-09-streak-month-bills")

        goBack(app)
        scrollToTop(app)
        app.buttons["review.nextMonth"].tap()
        XCTAssertTrue(any("review.incompleteNotice", in: app).waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 0.4)
        shot("p412-10-current-incomplete-month")

        // Go back to November and turn on the report-level privacy switch.
        scrollToTop(app)
        app.buttons["review.previousMonth"].tap()
        XCTAssertTrue(any("review.insight.headline", in: app).waitForExistence(timeout: 15))
        scrollToTop(app)
        app.buttons["review.privacy.toggle"].tap()
        XCTAssertTrue(any("review.privacy.banner", in: app).waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.3)
        shot("p412-16-hidden-home")

        let hiddenEvidence = app.buttons["review.main.evidenceToggle"]
        scrollToHittable(hiddenEvidence, app: app)
        hiddenEvidence.tap()
        XCTAssertTrue(any("review.basis.total", in: app).waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.3)
        shot("p412-17-hidden-basis")

        scrollToTop(app)
        let related = app.buttons["review.insight.relatedBills"]
        scrollToHittable(related, app: app)
        related.tap()
        XCTAssertTrue(any("review.bills.totalAmount", in: app).waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 0.4)
        shot("p412-18-hidden-related-bills")

        // Manage entry (02).
        app.terminate()
        let manageApp = launch()
        tab(manageApp, 3)
        let manageEntry = manageApp.buttons["manage.financialReview"]
        XCTAssertTrue(manageEntry.waitForExistence(timeout: 20))
        scrollToHittable(manageEntry, app: manageApp)
        Thread.sleep(forTimeInterval: 0.3)
        shot("p412-02-manage-entry")
    }

    // MARK: - Boundary tour (11-15)

    func testBoundaryStateScreenshots() {
        var app = launch(scenario: "empty")
        openFromStats(app)
        XCTAssertTrue(app.staticTexts["还没有账单"].waitForExistence(timeout: 15))
        shot("p412-11-empty-ledger")
        app.terminate()

        app = launch(scenario: "sparse")
        openFromStats(app)
        XCTAssertTrue(app.staticTexts["2026年11月 还没有账单"].waitForExistence(timeout: 15))
        app.buttons["review.noRecords.viewCurrentMonth"].tap()
        XCTAssertTrue(any("review.incompleteNotice", in: app).waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 0.4)
        shot("p412-12-single-transaction")
        app.terminate()

        app = launch(scenario: "unconverted")
        openFromStats(app)
        XCTAssertTrue(app.staticTexts["本月未换算账单"].waitForExistence(timeout: 10))
        scrollToHittable(app.staticTexts["本月未换算账单"], app: app)
        shot("p412-13-partial-unconverted")
        app.terminate()

        app = launch(scenario: "unconvertedOnly")
        openFromStats(app)
        XCTAssertTrue(app.staticTexts["本月账单均未完成货币换算"].waitForExistence(timeout: 15))
        shot("p412-14-all-unconverted")
        app.terminate()

        app = launch(scenario: "previousUnconvertedOnly")
        openFromStats(app)
        XCTAssertTrue(any("review.insight.unavailable", in: app).waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 0.3)
        shot("p412-15-previous-unconverted-only")
    }

    // MARK: - Localization / Dynamic Type

    func testEnglishReviewScreens() {
        let app = launch(language: "en", appleLocale: "en_US")
        openFromStats(app)
        XCTAssertTrue(any("review.insight.headline", in: app).waitForExistence(timeout: 15))
        shot("p412-19-english-monthly-review")
        let toggle = app.buttons["review.main.evidenceToggle"]
        scrollToHittable(toggle, app: app)
        toggle.tap()
        XCTAssertTrue(any("review.basis.total", in: app).waitForExistence(timeout: 10))
        shot("p412-19b-english-basis")
    }

    func testTraditionalChineseReviewScreens() {
        let app = launch(language: "zh-Hant", appleLocale: "zh_TW")
        openFromStats(app)
        XCTAssertTrue(any("review.insight.headline", in: app).waitForExistence(timeout: 15))
        shot("p412-20-traditional-chinese-monthly-review")
    }

    func testAccessibilityLargeTextReviewScreens() {
        let app = launch(extraArguments: ["-UIPreferredContentSizeCategoryName",
                                          "UICTContentSizeCategoryAccessibilityXL"])
        openFromStats(app)
        XCTAssertTrue(any("review.insight.headline", in: app).waitForExistence(timeout: 15))
        shot("p412-22-large-text-monthly-review")
        let toggle = app.buttons["review.main.evidenceToggle"]
        scrollToHittable(toggle, app: app)
        toggle.tap()
        XCTAssertTrue(any("review.basis.total", in: app).waitForExistence(timeout: 10))
        shot("p412-22b-large-text-basis")
    }

    // MARK: - Device-size / appearance shots (launched per simulator)

    func testDeviceHomeAndBasis() {
        let app = launch()
        openFromStats(app)
        XCTAssertTrue(any("review.insight.headline", in: app).waitForExistence(timeout: 15))
        shot("p412-device-home")
        let toggle = app.buttons["review.main.evidenceToggle"]
        scrollToHittable(toggle, app: app)
        toggle.tap()
        XCTAssertTrue(any("review.basis.total", in: app).waitForExistence(timeout: 10))
        shot("p412-device-basis")
    }

    /// Run after `xcrun simctl ui <device> appearance dark`. Capture the
    /// standard review plus the expanded basis to check dark-theme surfaces.
    func testDarkModeHomeAndBasis() {
        let app = launch()
        openFromStats(app)
        XCTAssertTrue(any("review.insight.headline", in: app).waitForExistence(timeout: 15))
        shot("p412-21-dark-monthly-review")
        let toggle = app.buttons["review.main.evidenceToggle"]
        scrollToHittable(toggle, app: app)
        toggle.tap()
        XCTAssertTrue(any("review.basis.total", in: app).waitForExistence(timeout: 10))
        shot("p412-21b-dark-basis")
    }
}
