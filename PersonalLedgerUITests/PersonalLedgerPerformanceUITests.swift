import XCTest

/// Repeatable simulator performance checks. The Debug-only fixture is isolated
/// in the same temporary database/preferences as the functional UI tests, so a
/// real ledger is never touched. Simulator numbers are useful for relative
/// before/after comparison and do not replace real-device Instruments runs.
final class PersonalLedgerPerformanceUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launchArguments(reset: Bool) -> [String] {
        [
            "-uiTesting", "YES",
            "-resetStore", reset ? "YES" : "NO",
            "-seedPerformance", "YES",
            "-seedDemo", "NO",
            "-seedEmpty", "NO",
            "-AppleLanguages", "(zh-Hans)",
            "-AppleLocale", "zh_CN"
        ]
    }

    private func launchPerformanceApp(reset: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = launchArguments(reset: reset)
        return app
    }

    private func waitForLabelChange(_ element: XCUIElement, from old: String,
                                    timeout: TimeInterval = 20) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label != %@", old), object: element
        )
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: timeout), .completed)
    }

    private func waitForLabel(_ element: XCUIElement, _ value: String,
                              timeout: TimeInterval = 20) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", value), object: element
        )
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: timeout), .completed)
    }

    func testLargeLedgerLaunchPerformance() {
        let app = launchPerformanceApp(reset: true)
        app.launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 30))
        app.terminate()

        // This is a terminated-process launch (not a first-install after a
        // device reboot). It keeps the 10,000-row database and OS caches warm.
        app.launchArguments = launchArguments(reset: false)
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [XCTApplicationLaunchMetric(waitUntilResponsive: true)],
                options: options) {
            app.launch()
            app.terminate()
        }

        app.launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
    }

    func testLargeLedgerYearListScrollPerformance() {
        let app = launchPerformanceApp(reset: true)
        app.launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 30))

        let count = app.staticTexts["home.count"]
        XCTAssertTrue(count.waitForExistence(timeout: 10))
        let loaded = NSPredicate(format: "label BEGINSWITH %@ AND label != %@", "共 ", "共 0 笔")
        XCTAssertEqual(XCTWaiter().wait(
            for: [XCTNSPredicateExpectation(predicate: loaded, object: count)],
            timeout: 20
        ), .completed, "Initial current-month list should finish loading")
        let initialCount = count.label

        let quickYear = app.buttons["timeRange.quick.year"]
        if !quickYear.waitForExistence(timeout: 3) {
            let menu = app.buttons["timeRange.quickMenu"]
            XCTAssertTrue(menu.waitForExistence(timeout: 5))
            menu.tap()
            let option = app.buttons["timeRange.quick.year"]
            XCTAssertTrue(option.waitForExistence(timeout: 5))
            option.tap()
        } else {
            quickYear.tap()
        }

        let predicate = NSPredicate(format: "label != %@ AND label != %@", initialCount, "共 0 笔")
        XCTAssertEqual(XCTWaiter().wait(
            for: [XCTNSPredicateExpectation(predicate: predicate, object: count)],
            timeout: 10
        ), .completed, "Year range should replace the current-month list")

        let options = XCTMeasureOptions()
        options.iterationCount = 3
        let metrics: [XCTMetric] = [
            XCTOSSignpostMetric.scrollingAndDecelerationMetric,
            XCTMemoryMetric(application: app),
            XCTCPUMetric(application: app)
        ]
        measure(metrics: metrics, options: options) {
            app.swipeUp(velocity: .fast)
        }
    }

    func testLargeLedgerFirstListReadyLatency() {
        let app = launchPerformanceApp(reset: true)
        app.launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 30))
        app.terminate()

        // Process-terminated launch through the fully populated first list.
        // XCTest driver overhead is identical before and after optimization, so
        // this is useful for the relative comparison, not an absolute device
        // measurement.
        app.launchArguments = launchArguments(reset: false)
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [XCTClockMetric()], options: options) {
            app.launch()
            let count = app.staticTexts["home.count"]
            XCTAssertTrue(count.waitForExistence(timeout: 30))
            let loaded = NSPredicate(format: "label BEGINSWITH %@ AND label != %@", "共 ", "共 0 笔")
            XCTAssertEqual(XCTWaiter().wait(
                for: [XCTNSPredicateExpectation(predicate: loaded, object: count)],
                timeout: 30
            ), .completed, "First ledger list should be populated")
            app.terminate()
        }
    }

    func testLargeLedgerWarmResume() {
        let app = launchPerformanceApp(reset: true)
        app.launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 30))
        let count = app.staticTexts["home.count"]
        XCTAssertTrue(count.waitForExistence(timeout: 10))
        let loaded = NSPredicate(format: "label BEGINSWITH %@ AND label != %@", "共 ", "共 0 笔")
        XCTAssertEqual(XCTWaiter().wait(
            for: [XCTNSPredicateExpectation(predicate: loaded, object: count)],
            timeout: 20
        ), .completed)
        XCUIDevice.shared.press(.home)

        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [XCTClockMetric()], options: options) {
            app.activate()
            XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 10))
            XCUIDevice.shared.press(.home)
        }
    }

    func testLargeLedgerSearchQuickFilterLatency() {
        let app = launchPerformanceApp(reset: true)
        app.launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 30))
        let homeCount = app.staticTexts["home.count"]
        XCTAssertTrue(homeCount.waitForExistence(timeout: 10))
        let homeLoaded = NSPredicate(format: "label BEGINSWITH %@ AND label != %@", "共 ", "共 0 笔")
        XCTAssertEqual(XCTWaiter().wait(
            for: [XCTNSPredicateExpectation(predicate: homeLoaded, object: homeCount)],
            timeout: 20
        ), .completed)

        app.buttons["home.search"].tap()
        XCTAssertTrue(app.navigationBars["搜索账单"].waitForExistence(timeout: 10))
        let count = app.staticTexts["search.count"]
        XCTAssertTrue(count.waitForExistence(timeout: 10))
        let searchLoaded = NSPredicate(format: "label BEGINSWITH %@ AND label != %@", "共 ", "共 0 笔")
        XCTAssertEqual(XCTWaiter().wait(
            for: [XCTNSPredicateExpectation(predicate: searchLoaded, object: count)],
            timeout: 20
        ), .completed)
        let allLabel = count.label

        let options = XCTMeasureOptions()
        options.iterationCount = 3
        measure(metrics: [XCTClockMetric()], options: options) {
            app.buttons["search.quick.income"].tap()
            waitForLabelChange(count, from: allLabel)
            let incomeLabel = count.label
            app.buttons["search.quick.expense"].tap()
            waitForLabelChange(count, from: incomeLabel)
            let expenseLabel = count.label
            app.buttons["search.quick.all"].tap()
            waitForLabel(count, allLabel)
            XCTAssertNotEqual(expenseLabel, allLabel)
        }
    }
}
