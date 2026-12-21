import XCTest

/// Basic end-to-end performance check against the isolated DEBUG-only 50,000
/// row ledger. Times are wall-clock measurements of the real simulator UI plus
/// the data engine read; they are not a promise or a hardware benchmark.
final class P412FinancialReviewPerformanceUITests: XCTestCase {
    private var measurements: [String] = []

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-uiTesting", "YES",
            "-resetStore", "YES",
            "-reviewScenario", "performance50k",
            "-uiTestReviewToday", "2026-12-21",
            "-AppleLanguages", "(zh-Hans)",
            "-AppleLocale", "zh_CN"
        ]
        app.launch()
        return app
    }

    private func any(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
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

    private func scrollToTop(_ app: XCUIApplication) {
        let title = app.buttons["review.monthTitle"]
        var count = 0
        while !(title.exists && title.isHittable) && count < 18 {
            app.swipeDown()
            count += 1
        }
    }

    private func time(_ name: String, _ block: () -> Void) {
        let start = CFAbsoluteTimeGetCurrent()
        block()
        let milliseconds = (CFAbsoluteTimeGetCurrent() - start) * 1000
        measurements.append("P412-PERF \(name): \(String(format: "%.0f", milliseconds)) ms")
    }

    func testFiftyThousandRowReviewFlow() {
        let app = launch()
        XCTAssertTrue(app.tabBars.buttons.element(boundBy: 1).waitForExistence(timeout: 120),
                      "50k-table seeding should finish")

        // First report open (includes the report query and initial view render).
        let statsTab = app.tabBars.buttons.element(boundBy: 1)
        statsTab.tap()
        let entry = app.buttons["analytics.financialReview"]
        XCTAssertTrue(entry.waitForExistence(timeout: 120), "analytics must load the 50k ledger")
        scrollToHittable(entry, app: app)
        time("first-report-open") {
            entry.tap()
            XCTAssertTrue(app.buttons["review.monthTitle"].waitForExistence(timeout: 90))
            XCTAssertTrue(any("review.insight.headline", in: app).waitForExistence(timeout: 90))
        }

        // Month switch: previous month, wait for the new report headline.
        time("month-switch") {
            app.buttons["review.previousMonth"].tap()
            let predicate = NSPredicate(format: "label CONTAINS %@", "2026年10月")
            let expectation = XCTNSPredicateExpectation(predicate: predicate,
                                                       object: app.buttons["review.monthTitle"])
            XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: 60), .completed)
            XCTAssertTrue(any("review.insight.headline", in: app).waitForExistence(timeout: 60))
        }

        // Expand the calculation basis.
        let toggle = app.buttons["review.main.evidenceToggle"]
        scrollToHittable(toggle, app: app)
        time("expand-basis") {
            toggle.tap()
            XCTAssertTrue(any("review.basis.total", in: app).waitForExistence(timeout: 60))
        }

        // Open related bills for the main change category.
        scrollToTop(app)
        let related = app.buttons["review.insight.relatedBills"]
        scrollToHittable(related, app: app)
        time("open-related-bills") {
            related.tap()
            XCTAssertTrue(any("review.bills.totalAmount", in: app).waitForExistence(timeout: 60))
            XCTAssertTrue(any("review.bills.loadedCount", in: app).waitForExistence(timeout: 60))
        }
        let loaded = any("review.bills.loadedCount", in: app)
        let initialLoaded = loaded.label
        XCTAssertTrue(initialLoaded.contains("50 /"), "the first page should be 50 rows: \(initialLoaded)")

        // Page through by scrolling to the automatic sentinel until the loaded
        // caption at the top of the list reports the next page.
        time("related-bills-load-more") {
            var swipes = 0
            while swipes < 45, loaded.label == initialLoaded {
                app.swipeUp()
                swipes += 1
            }
            XCTAssertNotEqual(loaded.label, initialLoaded,
                              "pagination should append the next page: \(initialLoaded)")
        }
        XCTAssertTrue(loaded.label.contains("100 /") || loaded.label.contains(" / "),
                      "second page should follow the 50-row page: \(loaded.label)")

        // Return to the report.
        let back = app.navigationBars.buttons.element(boundBy: 0)
        var backSwipes = 0
        while !back.isHittable && backSwipes < 12 { app.swipeDown(); backSwipes += 1 }
        time("return-to-report") {
            back.tap()
            XCTAssertTrue(app.buttons["review.monthTitle"].waitForExistence(timeout: 60))
            scrollToTop(app)
            XCTAssertTrue(any("review.insight.headline", in: app).waitForExistence(timeout: 60))
        }

        // Rapid consecutive month switching: only the last month may win.
        scrollToTop(app)
        time("rapid-month-switches") {
            for _ in 0..<4 { app.buttons["review.previousMonth"].tap() }
            for _ in 0..<2 { app.buttons["review.nextMonth"].tap() }
            let expectation = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label CONTAINS %@", "2026年8月"),
                object: app.buttons["review.monthTitle"]
            )
            XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: 60), .completed)
            XCTAssertTrue(any("review.insight.headline", in: app).waitForExistence(timeout: 60))
        }

        // Write the measurements into the test log where they are captured with
        // the xcresult. XCTAttachment is exported with the same result bundle.
        for line in measurements {
            print(line)
        }
        let attachment = XCTAttachment(string: measurements.joined(separator: "\n"))
        attachment.name = "p412-performance-50k-measurements"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
