import XCTest

/// P4.1.3: automated 3 language × 3 Dynamic Type size matrix. It is executed
/// once with the simulator in light appearance and once in dark appearance,
/// together covering the 18 base combinations. It navigates real pages and
/// waits for their actual content anchors (not just tab selection).
final class P413ReviewMatrixUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private struct Combo {
        let language: String
        let locale: String
        let tag: String
        let sizeArgument: String?
        let sizeTag: String
    }

    private let languages: [(String, String, String)] = [
        ("zh-Hans", "zh_CN", "zh-Hans"),
        ("zh-Hant", "zh_TW", "zh-Hant"),
        ("en", "en_US", "en")
    ]

    private let sizes: [(String?, String)] = [
        (nil, "standard"),
        ("UICTContentSizeCategoryAccessibilityXL", "AXL"),
        ("UICTContentSizeCategoryAccessibilityXXXL", "AXXXL")
    ]

    private func launch(_ combo: Combo, reset: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = [
            "-uiTesting", "YES",
            "-resetStore", reset ? "YES" : "NO",
            "-reviewScenario", "standard",
            "-uiTestReviewToday", "2026-12-21",
            "-AppleLanguages", "(\(combo.language))",
            "-AppleLocale", combo.locale
        ]
        if let size=combo.sizeArgument {
            arguments += ["-UIPreferredContentSizeCategoryName", size]
        }
        app.launchArguments = arguments
        app.launch()
        return app
    }

    private func any(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    private func tab(_ app: XCUIApplication, _ index: Int) {
        let button = app.tabBars.buttons.element(boundBy: index)
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
    }

    private func back(_ app: XCUIApplication) {
        let button = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
        Thread.sleep(forTimeInterval: 0.3)
    }

    private func scrollToHittable(_ element: XCUIElement, app: XCUIApplication,
                                  maxSwipes: Int = 22) {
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
                      "Element \(element.identifier) should be reachable at this size")
    }

    private func exerciseKeyPages(_ app: XCUIApplication, tag: String) {
        // 首页
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 25), tag)

        // 记一笔
        tab(app, 2)
        XCTAssertTrue(app.buttons["quickEntry.category"].waitForExistence(timeout: 15), tag)

        // 搜索
        tab(app, 0)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 15), tag)
        XCTAssertTrue(app.buttons["home.search"].waitForExistence(timeout: 10), tag)
        app.buttons["home.search"].tap()
        XCTAssertTrue(app.buttons["search.timeRange"].waitForExistence(timeout: 15), tag)
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 10), tag)
        back(app)

        // 统计
        tab(app, 1)
        XCTAssertTrue(app.buttons["analytics.periodTitle"].waitForExistence(timeout: 25), tag)
        let entry = app.buttons["analytics.financialReview"]
        XCTAssertTrue(entry.waitForExistence(timeout: 15), tag)
        scrollToHittable(entry, app: app)
        entry.tap()

        // 月度回顾 + 展开计算依据
        XCTAssertTrue(app.buttons["review.monthTitle"].waitForExistence(timeout: 25), tag)
        XCTAssertTrue(any("review.insight.headline", in: app).waitForExistence(timeout: 15), tag)
        let toggle = app.buttons["review.main.evidenceToggle"]
        scrollToHittable(toggle, app: app)
        toggle.tap()
        XCTAssertTrue(any("review.basis.title", in: app).waitForExistence(timeout: 15), tag)
        XCTAssertTrue(any("review.basis.total", in: app).waitForExistence(timeout: 15), tag)

        // 相关账单
        let related = app.buttons["review.insight.relatedBills"]
        scrollToHittable(related, app: app)
        related.tap()
        XCTAssertTrue(any("review.bills.totalAmount", in: app).waitForExistence(timeout: 25), tag)
        XCTAssertTrue(app.buttons["review.bills.tab.0"].exists, tag)
        back(app)
        XCTAssertTrue(app.buttons["review.monthTitle"].waitForExistence(timeout: 15), tag)
        back(app)
        XCTAssertTrue(app.buttons["analytics.periodTitle"].waitForExistence(timeout: 15), tag)

        // 我的 + 数据管理 + 备份恢复入口
        tab(app, 3)
        XCTAssertTrue(app.buttons["manage.metric.transactions"].waitForExistence(timeout: 20), tag)
        let data = app.buttons["manage.data"]
        scrollToHittable(data, app: app)
        data.tap()
        // The data-management List is lazy: at AccessibilityXL the first
        // section fills the screen, so scroll to the actual export action
        // rather than expecting it to have an accessibility node immediately.
        let backup = app.buttons["data.backupJSON"]
        scrollToHittable(backup, app: app, maxSwipes: 30)
        XCTAssertTrue(backup.exists, tag)
        let restore = app.buttons["data.restoreJSON"]
        scrollToHittable(restore, app: app)
        XCTAssertTrue(restore.exists, tag)
        let safety = app.buttons["data.safetyBackups"]
        scrollToHittable(safety, app: app)
        XCTAssertTrue(safety.exists, tag)
    }

    private func runMatrix(on deviceTag: String) {
        for language in languages {
            for size in sizes {
                let combo = Combo(language: language.0, locale: language.1, tag: language.2,
                                  sizeArgument: size.0, sizeTag: size.1)
                var succeeded = false
                for attempt in 0..<2 where !succeeded {
                    let app = launch(combo, reset: true)
                    exerciseKeyPages(app, tag: "\(deviceTag) \(combo.tag) \(size.1) attempt \(attempt)")
                    succeeded = true
                    app.terminate()
                }
                print("P413-MATRIX PASS \(deviceTag) \(combo.tag) \(size.1)")
            }
        }
    }

    /// Run on iPhone 17 with light appearance, then again after
    /// `xcrun simctl ui <id> appearance dark`.
    func testLocaleAndDynamicTypeMatrix() {
        runMatrix(on: "standard-device")
    }

    /// Run on iPhone 16e and iPhone 17 Pro Max; each invocation loops all
    /// languages at standard and AccessibilityXL sizes.
    func testSmallAndLargeDeviceSmoke() {
        for language in languages {
            for size in [sizes[0], sizes[1]] {
                let combo = Combo(language: language.0, locale: language.1, tag: language.2,
                                  sizeArgument: size.0, sizeTag: size.1)
                let app = launch(combo, reset: true)
                exerciseKeyPages(app, tag: "device \(combo.tag) \(size.1)")
                app.terminate()
                print("P413-DEVICE PASS \(combo.tag) \(size.1)")
            }
        }
    }
}
