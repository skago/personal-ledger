import XCTest
import UIKit

final class PersonalLedgerUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(seedDemo: Bool = true, reset: Bool = true,
                        seedSafetyBackup: Bool = false, seedImportReview: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = [
            "-uiTesting", "YES",
            "-resetStore", reset ? "YES" : "NO",
            seedDemo ? "-seedDemo" : "-seedEmpty", "YES",
            "-AppleLanguages", "(zh-Hans)",
            "-AppleLocale", "zh_CN"
        ]
        if seedSafetyBackup { arguments += ["-seedSafetyBackup", "YES"] }
        if seedImportReview { arguments += ["-seedImportReview", "YES"] }
        app.launchArguments = arguments
        app.launch()
        return app
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testProgressiveLedger() {
        let app = launch()
        func tap(_ id: String) {
            let b = app.buttons[id]
            XCTAssertTrue(b.waitForExistence(timeout: 10), id)
            b.tap()
        }
        func shot(_ title: String) {
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = title
            image.lifetime = .keepAlways
            add(image)
        }
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 15))
        shot("home24")
        tap("home.monthPicker")
        tap("timeRange.kind.quarter")
        tap("timeRange.quarter.4")
        shot("quarter25")
        tap("timeRange.kind.month")
        tap("timeRange.month.12")
        tap("timeRange.apply")
        tap("home.filters")
        tap("home.type.expense")
        tap("home.type.all")
        tap("home.filters")
        tap("root.tab.stats")
        XCTAssertTrue(app.buttons["analytics.categoryStats.open"].waitForExistence(timeout: 12))
        tap("analytics.options")
        tap("analytics.options.done")
        XCTAssertTrue(app.descendants(matching: .any)["analytics.trend.chart"].waitForExistence(timeout: 5))
        shot("charts25")
        let first = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "analytics.preview.")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        first.tap()
        XCTAssertTrue(app.buttons["analytics.related"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any)["analytics.weekdays"].waitForExistence(timeout: 8))
        shot("weekday25")
        tap("关闭")
        tap("root.tab.manage")
        shot("manage24")
        tap("manage.group.data")
        XCTAssertTrue(app.buttons["manage.data"].exists)
        tap("root.quickEntryButton")
        tap("quickEntry.key.3")
        tap("quickEntry.key.2")
        XCTAssertFalse(app.textFields["quickEntry.note"].exists)
        shot("basic25")
        tap("quickEntry.more")
        XCTAssertTrue(app.buttons["quickEntry.shortcut.note"].waitForExistence(timeout: 5))
        shot("entry25")
        tap("quickEntry.back")
        XCTAssertTrue(app.buttons["manage.data"].waitForExistence(timeout: 8))
    }

    private func openTab(_ title: String, app: XCUIApplication) {
        if title == "记一笔" {
            let fab = app.buttons["root.quickEntryButton"]
            XCTAssertTrue(fab.waitForExistence(timeout: 8), "Quick entry button should be visible")
            fab.tap()
            return
        }
        let tabBarButton = app.descendants(matching: .any)["root.dock"].buttons[title]
        XCTAssertTrue(tabBarButton.waitForExistence(timeout: 8), "Tab bar button \(title) should be visible")
        tabBarButton.tap()
    }

    private func scrollToHittable(_ element: XCUIElement, app: XCUIApplication, maxSwipes: Int = 10) {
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
        XCTAssertTrue(element.exists && element.isHittable, "Element should be reachable by scrolling")
    }

    /// Bring a list row into a safe middle band using small drags so a fast
    /// swipe does not overshoot the row or leave deceleration active. This is
    /// used by the long duplicate-review list where the bottom confirm bar can
    /// otherwise eat a switch tap.
    private func scrollToMiddle(_ element: XCUIElement, app: XCUIApplication) {
        let height = app.frame.height
        for _ in 0..<28 {
            if element.exists {
                let middle = element.frame.midY
                if middle >= height * 0.22 && middle <= height * 0.60 {
                    Thread.sleep(forTimeInterval: 0.6)
                    let settled = element.frame.midY
                    if settled >= height * 0.18 && settled <= height * 0.66 { return }
                    continue
                }
                let draggingUp = middle > height * 0.60
                let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: draggingUp ? 0.62 : 0.42))
                let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: draggingUp ? 0.54 : 0.50))
                from.press(forDuration: 0.05, thenDragTo: to)
                Thread.sleep(forTimeInterval: 0.45)
            } else {
                let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62))
                let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.54))
                from.press(forDuration: 0.05, thenDragTo: to)
                Thread.sleep(forTimeInterval: 0.45)
            }
        }
        XCTFail("Could not bring \(element.identifier) into the safe middle band")
    }

    /// SwiftUI's Toggle accessibility frame can span the whole row. Tap the
    /// trailing switch control rather than the row's geometric center (which
    /// may be on the label and not mutate the Toggle).
    private func tapSwitch(_ element: XCUIElement) {
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.86, dy: 0.5)).tap()
    }

    private func waitForLabel(_ element: XCUIElement, _ label: String, timeout: TimeInterval = 10) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", label), object: element
        )
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: timeout), .completed,
                       "Expected label \(label), actual \(element.label)")
    }

    private func waitForLabelChange(_ element: XCUIElement, from previous: String,
                                    timeout: TimeInterval = 10) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label != %@", previous), object: element
        )
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: timeout), .completed,
                       "Label should change from \(previous)")
    }

    private func openEntry(_ app: XCUIApplication) {
        openTab("记一笔", app: app)
        XCTAssertTrue(app.buttons["quickEntry.type.expense"].waitForExistence(timeout: 10))
    }

    private func chooseBreakfast(_ app: XCUIApplication) {
        if !app.buttons["quickEntry.category.cat-expense-dining"].exists {
            openCategoryPicker(app)
        }
        let dining = app.buttons["quickEntry.category.cat-expense-dining"]
        XCTAssertTrue(dining.waitForExistence(timeout: 10))
        dining.tap()
        XCTAssertTrue(app.buttons["quickEntry.categoryBack"].waitForExistence(timeout: 5))
        let breakfast = app.buttons["quickEntry.category.cat-expense-breakfast"]
        XCTAssertTrue(breakfast.waitForExistence(timeout: 5))
        breakfast.tap()
        XCTAssertTrue(app.buttons["quickEntry.key.1"].waitForExistence(timeout: 10))
    }

    private func openBackupAndRestore(_ app: XCUIApplication) {
        let group = app.buttons["manage.group.data"]
        scrollToHittable(group, app: app)
        if !app.buttons["manage.data"].exists { group.tap() }
        let dataLink = app.buttons["manage.data"]
        scrollToHittable(dataLink, app: app)
        dataLink.tap()
    }

    private func openCategoryPicker(_ app: XCUIApplication) {
        if app.buttons["quickEntry.category.close"].exists { return }
        XCTAssertTrue(app.buttons["quickEntry.category"].waitForExistence(timeout: 10))
        app.buttons["quickEntry.category"].tap()
        XCTAssertTrue(app.buttons["quickEntry.category.close"].waitForExistence(timeout: 10))
    }

    private func tapAmount(_ text: String, app: XCUIApplication) {
        for character in text {
            let identifier = character == "." ? "quickEntry.key.dot" : "quickEntry.key.\(character)"
            let key = app.buttons[identifier]
            XCTAssertTrue(key.waitForExistence(timeout: 5), "Missing amount key \(identifier)")
            key.tap()
        }
    }

    private func chooseYesterday(_ app: XCUIApplication) {
        let dateKey = app.buttons["quickEntry.key.date"]
        XCTAssertTrue(dateKey.waitForExistence(timeout: 5))
        let before = dateKey.label
        dateKey.tap()
        XCTAssertTrue(app.navigationBars["选择日期"].waitForExistence(timeout: 10))
        app.buttons["entry.date.quick.昨天"].tap()
        app.buttons["entry.date.done"].tap()
        XCTAssertTrue(app.buttons["quickEntry.key.date"].waitForExistence(timeout: 10))
        XCTAssertNotEqual(app.buttons["quickEntry.key.date"].label, before)
    }

    // MARK: - Basics

    func testEmptyStateIsFriendly() {
        let app = launch(seedDemo: false)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["这个月还没有记账记录。"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["root.dock"].buttons["明细"].exists)
        XCTAssertEqual(app.buttons["root.quickEntryButton"].label, "记一笔")
        attach("01-empty-home")
        let filters = app.buttons["home.filters"]
        XCTAssertTrue(filters.waitForExistence(timeout: 5))
        filters.tap()
        XCTAssertTrue(app.buttons["home.type.all"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["home.groupingMenu"].waitForExistence(timeout: 5))
    }

}
