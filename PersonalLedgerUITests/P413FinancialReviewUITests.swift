import XCTest

/// P4.1.3-A1/A2 and navigation robustness tests. Uses the DEBUG-only fault
/// injection switches from `FinancialReviewFaultInjection` to reproduce real
/// request failures on the isolated review fixture.
final class P413FinancialReviewUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(scenario: String = "standard",
                        asOf: String = "2026-12-21",
                        extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = [
            "-uiTesting", "YES",
            "-resetStore", "YES",
            "-reviewScenario", scenario,
            "-uiTestReviewToday", asOf,
            "-AppleLanguages", "(zh-Hans)",
            "-AppleLocale", "zh_CN"
        ]
        arguments += extraArguments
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

    private func openReviewFromStats(_ app: XCUIApplication) {
        tab(app, 1)
        let entry = app.buttons["analytics.financialReview"]
        XCTAssertTrue(entry.waitForExistence(timeout: 20))
        scrollToHittable(entry, app: app)
        entry.tap()
        XCTAssertTrue(app.buttons["review.monthTitle"].waitForExistence(timeout: 20))
    }

    private func scrollToHittable(_ element: XCUIElement, app: XCUIApplication,
                                  maxSwipes: Int = 20) {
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

    private func waitForLabelContains(_ element: XCUIElement, _ text: String,
                                      timeout: TimeInterval = 10) {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: timeout), .completed,
                       "Expected label containing \(text), actual \(element.label)")
    }

    private func waitForDisappearance(_ element: XCUIElement, timeout: TimeInterval = 10) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: element
        )
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: timeout), .completed,
                       "Element \(element.identifier) should disappear")
    }

    func testPaginationFailureStopsAutoRetryKeepsRowsAndRecoversAfterManualRetry() {
        // The fixture has 73 shopping bills in November, i.e. more than one
        // 50-row page. The fault counter fails the next two pagination reads.
        let app = launch(scenario: "pagination",
                         extraArguments: ["-reviewFailRelatedBillsCount", "2"])
        openReviewFromStats(app)

        let source = app.buttons["review.source.bills.cat-expense-shopping"]
        scrollToHittable(source, app: app)
        source.tap()
        let loaded = any("review.bills.loadedCount", in: app)
        XCTAssertTrue(loaded.waitForExistence(timeout: 15))
        waitForLabelContains(loaded, "50 / 73")

        let failed = any("review.bills.paginationFailed", in: app)
        scrollToHittable(failed, app: app)
        XCTAssertTrue(failed.exists)
        XCTAssertTrue(app.buttons["review.bills.paginationRetry"].exists)
        waitForLabelContains(loaded, "50 / 73")
        XCTAssertFalse(any("root.toast", in: app).exists, "a pagination failure must not spam a toast")

        // Persistently failing: no automatic retry loop, no data change.
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertTrue(failed.exists)
        waitForLabelContains(loaded, "50 / 73")
        XCTAssertEqual(app.buttons["review.bills.paginationRetry"].label, "重试加载")

        // A fixed-period switch clears the old failure and reloads the new period.
        app.buttons["review.bills.tab.1"].tap()
        XCTAssertTrue(any("review.bills.totalAmount", in: app).waitForExistence(timeout: 15))
        waitForLabelContains(any("review.bills.totalAmount", in: app), "810.00")
        XCTAssertFalse(failed.exists)
        app.buttons["review.bills.tab.0"].tap()
        XCTAssertTrue(any("review.bills.totalAmount", in: app).waitForExistence(timeout: 15))
        waitForLabelContains(loaded, "50 / 73")

        // Second scroll consumes the second injected failure (no auto-retry).
        scrollToHittable(failed, app: app)
        XCTAssertTrue(failed.exists)
        waitForLabelContains(loaded, "50 / 73")

        // Manual retry now succeeds and appends the remaining rows without duplicates.
        app.buttons["review.bills.paginationRetry"].tap()
        waitForLabelContains(loaded, "73 / 73", timeout: 15)
        waitForDisappearance(failed, timeout: 5)
        XCTAssertFalse(app.buttons["review.bills.paginationRetry"].exists)
    }

    func testReportReadFailureShowsTypedRetryAndRecovers() {
        let app = launch(extraArguments: ["-reviewFailReportCount", "1"])
        tab(app, 1)
        let entry = app.buttons["analytics.financialReview"]
        XCTAssertTrue(entry.waitForExistence(timeout: 20))
        scrollToHittable(entry, app: app)
        entry.tap()
        XCTAssertTrue(app.staticTexts["暂时无法读取月度回顾"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["review.error.retry"].exists)
        XCTAssertTrue(app.buttons["review.error.back"].exists)
        app.buttons["review.error.retry"].tap()
        XCTAssertTrue(app.buttons["review.monthTitle"].waitForExistence(timeout: 20))
        waitForLabelContains(app.buttons["review.monthTitle"], "2026年11月")
        XCTAssertTrue(any("review.insight.headline", in: app).waitForExistence(timeout: 10))
    }

    func testDelayedOldBillsRequestCannotOverrideTheNewPeriod() {
        let app = launch(extraArguments: ["-reviewRelatedBillsDelayMs", "600"])
        openReviewFromStats(app)
        let source = app.buttons["review.source.bills.cat-expense-shopping"]
        scrollToHittable(source, app: app)
        source.tap()

        // Switch to the previous period while the current-period read is still
        // in flight; the delayed old response must be ignored.
        let previousTab = app.buttons["review.bills.tab.1"]
        XCTAssertTrue(previousTab.waitForExistence(timeout: 10))
        previousTab.tap()
        let amount = any("review.bills.totalAmount", in: app)
        XCTAssertTrue(amount.waitForExistence(timeout: 20))
        waitForLabelContains(amount, "810.00", timeout: 20)
        waitForLabelContains(any("review.bills.totalCount", in: app), "8 笔")
        Thread.sleep(forTimeInterval: 1.2)
        waitForLabelContains(amount, "810.00")
        waitForLabelContains(any("review.bills.totalCount", in: app), "8 笔")
    }

    func testSwipeBackTabSwitchReopenForegroundAndReturnState() {
        let app = launch()
        openReviewFromStats(app)
        waitForLabelContains(app.buttons["review.monthTitle"], "2026年11月")

        // Open the calculation basis, then use the interactive system edge-swipe
        // back gesture; it must land on 统计, not a wrong stack.
        let toggle = app.buttons["review.main.evidenceToggle"]
        scrollToHittable(toggle, app: app)
        toggle.tap()
        XCTAssertTrue(any("review.basis.title", in: app).waitForExistence(timeout: 10))
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5))
        start.press(forDuration: 0.12, thenDragTo: end,
                    withVelocity: .slow, thenHoldForDuration: 0.25)
        XCTAssertTrue(app.buttons["analytics.financialReview"].waitForExistence(timeout: 10))

        // Re-open: a fresh report, default complete month.
        app.buttons["analytics.financialReview"].tap()
        XCTAssertTrue(app.buttons["review.monthTitle"].waitForExistence(timeout: 15))
        waitForLabelContains(app.buttons["review.monthTitle"], "2026年11月")

        // Bottom tab switch and return: the review stack stays intact.
        tab(app, 0)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 10))
        tab(app, 1)
        XCTAssertTrue(app.buttons["review.monthTitle"].waitForExistence(timeout: 10))
        waitForLabelContains(app.buttons["review.monthTitle"], "2026年11月")

        // Background and return: still on the same review screen.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 0.6)
        app.activate()
        XCTAssertTrue(app.buttons["review.monthTitle"].waitForExistence(timeout: 15))
        waitForLabelContains(app.buttons["review.monthTitle"], "2026年11月")

        // Return to 统计, then re-open again to check there is no duplicate view.
        let back = app.navigationBars.buttons.element(boundBy: 0)
        if back.exists {
            back.tap()
        } else {
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        XCTAssertTrue(app.buttons["analytics.financialReview"].waitForExistence(timeout: 10))
        app.buttons["analytics.financialReview"].tap()
        XCTAssertTrue(app.buttons["review.monthTitle"].waitForExistence(timeout: 15))
        XCTAssertEqual(app.buttons.matching(identifier: "review.monthTitle").count, 1)
    }
}
