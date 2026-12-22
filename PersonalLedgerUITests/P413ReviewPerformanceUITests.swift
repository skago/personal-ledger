import XCTest

/// P4.1.3: real-page performance measurement for the 1k / 10k / 50k isolated
/// ledgers. Printed `P413_UI_PERF` values are host-wall-clock times and include
/// XCUITest overhead; the DEBUG timing recorder in the app separately records
/// data-layer phases, main-actor state update, content-ready and pagination
/// request-to-append without automation time.
final class P413ReviewPerformanceUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(_ scenario: String, resetTrace: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = [
            "-uiTesting", "YES",
            "-resetStore", "YES",
            "-reviewScenario", scenario,
            "-uiTestReviewToday", "2026-12-21",
            "-reviewPerfTrace", "YES",
            "-AppleLanguages", "(zh-Hans)",
            "-AppleLocale", "zh_CN"
        ]
        if resetTrace { arguments += ["-reviewPerfReset", "YES"] }
        app.launchArguments = arguments
        app.launch()
        return app
    }

    private func any(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    private func scrollToHittable(_ element: XCUIElement, app: XCUIApplication,
                                  maxSwipes: Int = 30) {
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
                      "Element \(element.identifier) should be reachable")
    }

    private func scrollToTop(_ app: XCUIApplication) {
        let title = app.buttons["review.monthTitle"]
        var count = 0
        while !(title.exists && title.isHittable) && count < 22 {
            app.swipeDown()
            count += 1
        }
    }

    private func record(_ scenario: String, _ phase: String, _ ms: Double) {
        print(String(format: "P413_UI_PERF {\"scenario\":\"%@\",\"phase\":\"%@\",\"ms\":%.0f}",
                     scenario, phase, ms))
    }

    private func timed(_ scenario: String, _ phase: String, _ block: () -> Void) {
        let start = CFAbsoluteTimeGetCurrent()
        block()
        record(scenario, phase, (CFAbsoluteTimeGetCurrent() - start) * 1000)
    }

    private func loadedCounts(_ label: String) -> (Int, Int)? {
        let pieces = label.split(whereSeparator: { !$0.isNumber })
        let numbers = pieces.compactMap { Int($0) }
        guard numbers.count >= 2 else { return nil }
        return (numbers[0], numbers[1])
    }

    private func waitForLabelContains(_ element: XCUIElement, _ text: String, timeout: TimeInterval = 20) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", text), object: element
        )
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: timeout), .completed)
    }

    func testOneThousandTenThousandFiftyThousandLedgerPageFlow() {
        let scenarios = ["performance1000", "performance10000", "performance50k"]
        for (index, scenario) in scenarios.enumerated() {
            let app = launch(scenario, resetTrace: index == 0)
            XCTAssertTrue(app.tabBars.buttons.element(boundBy: 1).waitForExistence(timeout: 120))
            let statsTab = app.tabBars.buttons.element(boundBy: 1)
            statsTab.tap()
            let entry = app.buttons["analytics.financialReview"]
            XCTAssertTrue(entry.waitForExistence(timeout: 120))
            scrollToHittable(entry, app: app)

            timed(scenario, "first-report-open") {
                entry.tap()
                XCTAssertTrue(app.buttons["review.monthTitle"].waitForExistence(timeout: 120))
                XCTAssertTrue(any("review.insight.headline", in: app).waitForExistence(timeout: 120))
            }

            timed(scenario, "month-switch") {
                app.buttons["review.previousMonth"].tap()
                waitForLabelContains(app.buttons["review.monthTitle"], "2026年10月", timeout: 120)
                XCTAssertTrue(any("review.insight.headline", in: app).waitForExistence(timeout: 120))
            }

            let toggle = app.buttons["review.main.evidenceToggle"]
            scrollToHittable(toggle, app: app)
            timed(scenario, "expand-basis") {
                toggle.tap()
                XCTAssertTrue(any("review.basis.total", in: app).waitForExistence(timeout: 120))
            }

            scrollToTop(app)
            let related = app.buttons["review.insight.relatedBills"]
            scrollToHittable(related, app: app)
            timed(scenario, "open-related-bills") {
                related.tap()
                XCTAssertTrue(any("review.bills.totalAmount", in: app).waitForExistence(timeout: 120))
                XCTAssertTrue(any("review.bills.loadedCount", in: app).waitForExistence(timeout: 120))
            }
            let loaded = any("review.bills.loadedCount", in: app)
            if let counts = loadedCounts(loaded.label), counts.1 > counts.0 {
                let initial = loaded.label
                timed(scenario, "load-next-page-host") {
                    var swipes = 0
                    while swipes < 50, loaded.label == initial {
                        app.swipeUp()
                        swipes += 1
                    }
                    XCTAssertNotEqual(loaded.label, initial, "next page should append")
                }
            }

            let back = app.navigationBars.buttons.element(boundBy: 0)
            timed(scenario, "return-to-report") {
                back.tap()
                XCTAssertTrue(app.buttons["review.monthTitle"].waitForExistence(timeout: 120))
            }
            scrollToTop(app)

            timed(scenario, "rapid-month-switches") {
                for _ in 0..<4 { app.buttons["review.previousMonth"].tap() }
                for _ in 0..<2 { app.buttons["review.nextMonth"].tap() }
                waitForLabelContains(app.buttons["review.monthTitle"], "2026年8月", timeout: 120)
                XCTAssertTrue(any("review.insight.headline", in: app).waitForExistence(timeout: 120))
            }

            // Repeated enter/exit (two cycles) after the rapid switch.
            for cycle in 0..<2 {
                let backButton = app.navigationBars.buttons.element(boundBy: 0)
                timed(scenario, "leave-to-analytics-\(cycle)") {
                    backButton.tap()
                    XCTAssertTrue(app.buttons["analytics.financialReview"].waitForExistence(timeout: 60))
                }
                let reentry = app.buttons["analytics.financialReview"]
                scrollToHittable(reentry, app: app)
                timed(scenario, "reenter-\(cycle)") {
                    reentry.tap()
                    XCTAssertTrue(app.buttons["review.monthTitle"].waitForExistence(timeout: 60))
                    XCTAssertTrue(any("review.insight.headline", in: app).waitForExistence(timeout: 60))
                }
            }
            app.terminate()
        }
    }
}
