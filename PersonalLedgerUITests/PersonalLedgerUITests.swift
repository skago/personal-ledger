import XCTest
import UIKit

final class PersonalLedgerUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(seedDemo: Bool = true, reset: Bool = true,
                        seedSafetyBackup: Bool = false,
                        seedImportReview: Bool = false) -> XCUIApplication {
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

    private func openTab(_ title: String, app: XCUIApplication) {
        let tabBarButton = app.tabBars.buttons[title]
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
        XCTAssertTrue(app.tabBars.buttons["明细"].exists)
        XCTAssertTrue(app.tabBars.buttons["记一笔"].exists)
        XCTAssertTrue(app.buttons["home.type.all"].exists)
        XCTAssertTrue(app.buttons["home.groupingMenu"].exists)
        attach("01-empty-home")
    }

    func testAllFourTabsOpenWithDemoData() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        // Demo data is relative to today, so the current-month headline
        // changes at midnight. Check the live summary labels, not a past day's
        // hard-coded amount.
        XCTAssertTrue(app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "收入 ")
        ).firstMatch.waitForExistence(timeout: 10),
        "income labels: \(app.staticTexts.allElementsBoundByIndex.map(\.label))")
        XCTAssertTrue(app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "支出 -")
        ).firstMatch.waitForExistence(timeout: 10),
        "expense labels: \(app.staticTexts.allElementsBoundByIndex.map(\.label))")
        XCTAssertTrue(app.staticTexts["净额"].exists)
        attach("02-home")

        openTab("图表", app: app)
        XCTAssertTrue(app.navigationBars["统计分析"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["analytics.periodTitle"].exists)
        XCTAssertTrue(app.staticTexts["收支趋势"].exists)
        XCTAssertTrue(app.buttons["analytics.trend.week"].isSelected)
        XCTAssertTrue(app.descendants(matching: .any)["analytics.trend.chart"].exists)
        attach("03-analytics")
        openAnalyticsCategoryStats(app)
        XCTAssertTrue(app.buttons["analytics.categoryType.all"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["analytics.chart.pieView"]
            .waitForExistence(timeout: 5))
        closeAnalyticsCategoryStats(app)

        openTab("我的", app: app)
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["manage.templates"].exists)
        XCTAssertTrue(app.buttons["manage.favorites"].exists)
        XCTAssertTrue(app.buttons["manage.merchants"].exists)
        XCTAssertTrue(app.staticTexts["记账与分类"].exists)
        XCTAssertTrue(app.staticTexts["数据与隐私"].exists)
        // P4.1.2 adds the compact 月度回顾 section above 应用设置, so the lazy
        // list needs one scroll before this existing assertion.
        let appSettingsHeader = app.staticTexts["应用设置"]
        if !appSettingsHeader.exists {
            for _ in 0..<6 where !appSettingsHeader.exists { app.swipeUp() }
        }
        XCTAssertTrue(appSettingsHeader.exists)
        attach("05-manage")

        openEntry(app)
        let categorySelector = app.buttons["quickEntry.category"]
        XCTAssertTrue(categorySelector.waitForExistence(timeout: 10))
        XCTAssertEqual(categorySelector.label, "选择分类；未选择时自动记入「待分类」")
        attach("04a-entry-workspace")
        openCategoryPicker(app)
        XCTAssertTrue(app.buttons["quickEntry.category.cat-expense-dining"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["quickEntry.category.cat-expense-dining"].label.contains("默认分类"))
        XCTAssertTrue(app.buttons["quickEntry.categorySettings"].exists)
        XCTAssertFalse(app.buttons["quickEntry.template"].exists)
        XCTAssertFalse(app.buttons["quickEntry.category.system-category-expense-uncategorized"].exists)
        attach("04-entry-picker")
        app.buttons["quickEntry.category.close"].tap()
        XCTAssertTrue(app.buttons["quickEntry.back"].waitForExistence(timeout: 5))
        app.buttons["quickEntry.back"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
    }

    // MARK: - Batch 1: mixed flow + quick entry

    func testCreateExpenseFromEntryTab() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        // Demo data is anchored to today's date, so the current-month total
        // changes when the calendar day rolls over. Read it instead of
        // hard-coding yesterday's count.
        let monthTotalBefore = app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@", "共 [0-9]+ 笔")
        ).firstMatch
        XCTAssertTrue(monthTotalBefore.waitForExistence(timeout: 10))
        let countBefore = Int(monthTotalBefore.label.filter { $0.isNumber }) ?? 0
        openEntry(app)
        let lunch = app.buttons["quickEntry.favorite.cat-expense-lunch"]
        XCTAssertTrue(lunch.waitForExistence(timeout: 10))
        lunch.tap()
        XCTAssertTrue(app.buttons["quickEntry.key.done"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["quickEntry.category"].label.contains("午餐"))
        attach("06-quick-entry-keypad")

        tapAmount("25.50", app: app)
        let amount = app.staticTexts["quickEntry.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        waitForLabel(amount, "金额 25.50")
        attach("06b-quick-entry-filled")
        app.buttons["quickEntry.key.done"].tap()

        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["共 \(countBefore + 1) 笔"].waitForExistence(timeout: 10))
        let createdRow = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "午餐", "25.50")
        ).firstMatch
        XCTAssertTrue(createdRow.waitForExistence(timeout: 10))
        attach("07-home-after-save")

        createdRow.tap()
        XCTAssertTrue(app.navigationBars["账单详情"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["detail.edit"].waitForExistence(timeout: 10))
        app.buttons["detail.edit"].tap()
        XCTAssertTrue(app.navigationBars["编辑账单"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.textFields["entry.amount"].value as? String, "25.50")
    }

    func testQuickEntryCalculatorAndMerchantShortcut() {
        let app = launch(seedDemo: false)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openEntry(app)
        chooseBreakfast(app)
        XCTAssertTrue(app.buttons["quickEntry.key.1"].exists)
        XCTAssertTrue(app.buttons["quickEntry.key.+"].exists)
        XCTAssertTrue(app.buttons["quickEntry.key.-"].exists)
        XCTAssertFalse(app.buttons["quickEntry.key.×"].exists, "Multiplication is intentionally not in V1")
        XCTAssertFalse(app.buttons["quickEntry.key.÷"].exists, "Division is intentionally not in V1")

        tapAmount("78", app: app)
        app.buttons["quickEntry.key.-"].tap()
        tapAmount("36", app: app)
        let equals = app.buttons["quickEntry.key.equals"]
        XCTAssertTrue(equals.waitForExistence(timeout: 5))
        attach("08a-expression-mode")
        equals.tap()

        let amount = app.staticTexts["quickEntry.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        waitForLabel(amount, "金额 42.00")
        XCTAssertTrue(app.buttons["quickEntry.key.done"].waitForExistence(timeout: 5))

        app.buttons["quickEntry.shortcut.merchant"].tap()
        let preset = app.buttons["merchantPicker.preset.merchant-preset-1"]
        XCTAssertTrue(preset.waitForExistence(timeout: 10))
        preset.tap()
        XCTAssertTrue(app.buttons["quickEntry.key.done"].waitForExistence(timeout: 10))
        attach("08-quick-entry-calculated")

        app.buttons["quickEntry.key.done"].tap()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["共 1 笔"].waitForExistence(timeout: 10))
        let createdRow = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@ AND label CONTAINS %@",
                        "早餐", "超市", "42.00")
        ).firstMatch
        XCTAssertTrue(createdRow.waitForExistence(timeout: 10))
    }

    func testQuickEntryKeepsFieldsAcrossCategoryAndTypeSwitch() {
        let app = launch(seedDemo: false)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openEntry(app)
        chooseBreakfast(app)
        tapAmount("12", app: app)
        let note = app.textFields["quickEntry.note"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.tap()
        note.typeText("换类\n")
        chooseYesterday(app)

        let amount = app.staticTexts["quickEntry.amount"]
        waitForLabel(amount, "金额 12")
        app.buttons["quickEntry.category"].tap()
        let lunch = app.buttons["quickEntry.category.cat-expense-lunch"]
        XCTAssertTrue(lunch.waitForExistence(timeout: 10))
        lunch.tap()
        waitForLabel(app.staticTexts["quickEntry.amount"], "金额 12")
        XCTAssertEqual(app.textFields["quickEntry.note"].value as? String, "换类")
        XCTAssertNotEqual(app.buttons["quickEntry.key.date"].label, "今天")

        app.buttons["quickEntry.type.income"].tap()
        XCTAssertTrue(app.buttons["quickEntry.category"].waitForExistence(timeout: 10))
        openCategoryPicker(app)
        XCTAssertTrue(app.buttons["quickEntry.category.cat-income-salary"].waitForExistence(timeout: 10))
        app.buttons["quickEntry.category.cat-income-salary"].tap()
        waitForLabel(app.staticTexts["quickEntry.amount"], "金额 12")
        XCTAssertEqual(app.textFields["quickEntry.note"].value as? String, "换类")
        XCTAssertNotEqual(app.buttons["quickEntry.key.date"].label, "今天")

        app.buttons["quickEntry.key.done"].tap()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["共 1 笔"].waitForExistence(timeout: 10))
        let createdRow = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "工资", "12.00")
        ).firstMatch
        XCTAssertTrue(createdRow.waitForExistence(timeout: 10))
    }

    func testCustomizeFavoriteCategoriesAndPersist() {
        let app = launch(seedDemo: false)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openEntry(app)
        XCTAssertTrue(app.buttons["categorySelect.editFavorites"].waitForExistence(timeout: 10))
        app.buttons["categorySelect.editFavorites"].tap()
        XCTAssertTrue(app.navigationBars["常用分类"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["favorites.type.expense"].isSelected)
        XCTAssertTrue(app.buttons["favorites.type.income"].exists)

        let remove = app.buttons["favorites.remove.cat-expense-breakfast"]
        XCTAssertTrue(remove.waitForExistence(timeout: 10))
        remove.tap()
        let save = app.buttons["favorites.save"]
        XCTAssertTrue(save.isEnabled)
        attach("09-favorite-editor")
        save.tap()

        XCTAssertTrue(app.buttons["quickEntry.favorite.cat-expense-lunch"].waitForExistence(timeout: 10))
        let removed = app.buttons["quickEntry.favorite.cat-expense-breakfast"]
        let removedExpectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: removed)
        XCTAssertEqual(XCTWaiter().wait(for: [removedExpectation], timeout: 8), .completed)

        // 收入 has its own list and is unaffected by the 支出 edit.
        app.buttons["quickEntry.type.income"].tap()
        XCTAssertTrue(app.buttons["quickEntry.favorite.cat-income-salary"].waitForExistence(timeout: 10))
        app.buttons["categorySelect.editFavorites"].tap()
        XCTAssertTrue(app.navigationBars["常用分类"].waitForExistence(timeout: 10))
        app.buttons["favorites.type.income"].tap()
        let removeIncome = app.buttons["favorites.remove.cat-income-salary"]
        XCTAssertTrue(removeIncome.waitForExistence(timeout: 10))
        removeIncome.tap()
        app.buttons["favorites.save"].tap()

        XCTAssertTrue(app.buttons["quickEntry.type.income"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["quickEntry.type.income"].isSelected)
        let salaryGone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: app.buttons["quickEntry.favorite.cat-income-salary"]
        )
        XCTAssertEqual(XCTWaiter().wait(for: [salaryGone], timeout: 8), .completed)
        app.buttons["quickEntry.type.expense"].tap()
        XCTAssertTrue(app.buttons["quickEntry.favorite.cat-expense-lunch"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["quickEntry.favorite.cat-expense-breakfast"].exists)
    }

    func testQuickEntryCancelExitsWithoutSaving() {
        let app = launch(seedDemo: false)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openEntry(app)
        XCTAssertTrue(app.buttons["quickEntry.type.expense"].isSelected)
        app.buttons["quickEntry.type.income"].tap()
        openCategoryPicker(app)
        XCTAssertTrue(app.buttons["quickEntry.category.cat-income-salary"].waitForExistence(timeout: 10))
        app.buttons["quickEntry.category.close"].tap()
        XCTAssertTrue(app.buttons["quickEntry.back"].waitForExistence(timeout: 5))
        app.buttons["quickEntry.back"].tap()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["共 0 笔"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["这个月还没有记账记录。"].exists)
    }

    func testQuickEntryAnnotationShortcuts() {
        let app = launch(seedDemo: false)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openEntry(app)
        chooseBreakfast(app)
        tapAmount("12", app: app)

        let note = app.textFields["quickEntry.note"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.tap()
        note.typeText("测试备注\n")

        let tags = app.buttons["quickEntry.shortcut.tags"]
        XCTAssertTrue(tags.waitForExistence(timeout: 10))
        tags.tap()
        let familyTag = app.buttons["tagPicker.row.tag-family"]
        XCTAssertTrue(familyTag.waitForExistence(timeout: 10))
        familyTag.tap()
        app.buttons["tagPicker.done"].tap()
        XCTAssertTrue(app.buttons["quickEntry.key.done"].waitForExistence(timeout: 10))

        let dateKey = app.buttons["quickEntry.key.date"]
        XCTAssertEqual(dateKey.label, "今天")
        dateKey.tap()
        XCTAssertTrue(app.navigationBars["选择日期"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["闰年与大小月按公历自动处理"].exists)
        app.buttons["entry.date.quick.昨天"].tap()
        app.buttons["entry.date.done"].tap()
        XCTAssertTrue(app.buttons["quickEntry.key.done"].waitForExistence(timeout: 10))
        XCTAssertNotEqual(app.buttons["quickEntry.key.date"].label, "今天")

        app.buttons["quickEntry.key.done"].tap()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["共 1 笔"].waitForExistence(timeout: 10))
        let createdRow = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@ AND label CONTAINS %@",
                        "早餐", "测试备注", "#家庭")
        ).firstMatch
        XCTAssertTrue(createdRow.waitForExistence(timeout: 10))
    }

    // MARK: - Batch 1: home type filter / time range / template

    func testHomeTypeFilterAndGrouping() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["home.type.all"].isSelected)
        XCTAssertTrue(app.tabBars.buttons["记一笔"].exists)
        let count = app.staticTexts["home.count"]
        let allCount = count.label
        app.buttons["home.type.expense"].tap()
        waitForLabelChange(count, from: allCount)
        let expenseCount = count.label
        XCTAssertNotEqual(expenseCount, allCount)
        XCTAssertFalse(app.staticTexts["工资"].exists)
        XCTAssertTrue(app.tabBars.buttons["记一笔"].exists)
        app.buttons["home.type.income"].tap()
        waitForLabelChange(count, from: expenseCount)
        XCTAssertTrue(app.staticTexts["工资"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["早餐"].exists)
        app.buttons["home.type.all"].tap()
        XCTAssertTrue(app.staticTexts["早餐"].firstMatch.waitForExistence(timeout: 5))

        app.buttons["home.groupingMenu"].tap()
        let monthChoice = app.buttons["按月"].firstMatch
        XCTAssertTrue(monthChoice.waitForExistence(timeout: 5))
        monthChoice.tap()
        // Demo data is generated relative to today. Resolve the visible month
        // group and one of its day children instead of baking a date into the
        // identifier (which would make the test expire at midnight).
        let december = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'home.group.flow/month-' AND NOT (identifier CONTAINS '/day-')"
        )).firstMatch
        XCTAssertTrue(december.waitForExistence(timeout: 10))
        let dayNode = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND identifier CONTAINS '/day-'", december.identifier
        )).firstMatch
        XCTAssertTrue(dayNode.waitForExistence(timeout: 5),
                      "the expanded month should render its day child after the grouping update settles")
        december.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: dayNode)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 5), .completed)
        attach("10b-home-month-group")
    }

    func testHomeTimeSpanArrowNeverOpensSearch() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        for kind in ["year", "quarter", "month", "week"] {
            app.buttons["home.monthPicker"].tap()
            XCTAssertTrue(app.navigationBars["选择时间范围"].waitForExistence(timeout: 10))
            XCTAssertFalse(app.buttons["timeRange.kind.all"].exists)
            XCTAssertFalse(app.buttons["timeRange.kind.day"].exists)
            app.buttons["timeRange.kind.\(kind)"].tap()
            app.buttons["timeRange.apply"].tap()
            XCTAssertTrue(app.navigationBars["明细"].waitForExistence(timeout: 10))
            let title = app.buttons["home.monthPicker"]
            let original = title.label
            app.buttons["home.previousMonth"].tap()
            waitForLabelChange(title, from: original)
            XCTAssertTrue(app.navigationBars["明细"].exists)
            XCTAssertFalse(app.navigationBars["搜索账单"].exists)
            XCTAssertTrue(app.tabBars.buttons["记一笔"].exists)
            app.buttons["home.nextMonth"].tap()
            waitForLabel(title, original)
        }
    }

    func testHomeCustomDateRangeSupportsYearMonthDayAndDisablesArrows() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        app.buttons["home.monthPicker"].tap()
        XCTAssertTrue(app.navigationBars["选择时间范围"].waitForExistence(timeout: 10))
        app.buttons["timeRange.kind.custom"].tap()
        XCTAssertTrue(app.buttons["timeRange.custom.start"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["timeRange.custom.end"].exists)
        XCTAssertFalse(app.staticTexts["结果预览"].exists)

        app.buttons["timeRange.custom.start"].tap()
        XCTAssertTrue(app.navigationBars["开始日期"].waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(app.pickerWheels.count, 3)
        app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: "2025年")
        app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: "3月")
        app.pickerWheels.element(boundBy: 2).adjust(toPickerWheelValue: "15日")
        app.buttons["timeRange.custom.start.confirm"].tap()
        XCTAssertTrue(app.navigationBars["选择时间范围"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["timeRange.custom.start"].label.contains("2025-03-15"))

        app.buttons["timeRange.custom.end"].tap()
        XCTAssertTrue(app.navigationBars["结束日期"].waitForExistence(timeout: 10))
        app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: "2025年")
        app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: "2月")
        app.pickerWheels.element(boundBy: 2).adjust(toPickerWheelValue: "28日")
        app.buttons["timeRange.custom.end.confirm"].tap()
        XCTAssertTrue(app.navigationBars["选择时间范围"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["timeRange.apply"].isEnabled, "End before start must block confirmation")

        app.buttons["timeRange.custom.end"].tap()
        XCTAssertTrue(app.navigationBars["结束日期"].waitForExistence(timeout: 10))
        app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: "4月")
        app.pickerWheels.element(boundBy: 2).adjust(toPickerWheelValue: "5日")
        app.buttons["timeRange.custom.end.confirm"].tap()
        XCTAssertTrue(app.navigationBars["选择时间范围"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["timeRange.apply"].isEnabled)
        app.buttons["timeRange.apply"].tap()

        XCTAssertTrue(app.navigationBars["明细"].waitForExistence(timeout: 10))
        let title = app.buttons["home.monthPicker"]
        XCTAssertTrue(title.label.contains("2025年3月15日"))
        XCTAssertTrue(title.label.contains("4月5日"))
        XCTAssertFalse(app.buttons["home.previousMonth"].isEnabled)
        XCTAssertFalse(app.buttons["home.nextMonth"].isEnabled)
        XCTAssertFalse(app.navigationBars["搜索账单"].exists)
        XCTAssertTrue(app.tabBars.buttons["记一笔"].exists)
        attach("10-home-custom-range")
    }

    func testHomeTimeSpanPersistsAfterRelaunch() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        app.buttons["home.monthPicker"].tap()
        XCTAssertTrue(app.navigationBars["选择时间范围"].waitForExistence(timeout: 10))
        app.buttons["timeRange.kind.quarter"].tap()
        app.buttons["timeRange.apply"].tap()
        XCTAssertTrue(app.buttons["home.monthPicker"].label.contains("季度"))
        app.terminate()
        let relaunched = launch(reset: false)
        XCTAssertTrue(relaunched.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        XCTAssertTrue(relaunched.buttons["home.monthPicker"].label.contains("季度"))
    }

    // MARK: - Batch 2: search + analytics

    func testSearchKeywordAndAnalyticsDrilldown() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        app.buttons["home.search"].tap()
        XCTAssertTrue(app.navigationBars["搜索账单"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["search.timeRange"].exists)
        XCTAssertTrue(app.buttons["search.filterButton"].exists)

        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("咖啡\n")
        let count = app.staticTexts["search.count"]
        XCTAssertTrue(count.waitForExistence(timeout: 10))
        waitForLabel(count, "共 1 笔")
        attach("11-search-keyword")

        openTab("图表", app: app)
        XCTAssertTrue(app.navigationBars["统计分析"].waitForExistence(timeout: 10))
        openAnalyticsCategoryStats(app)
        let secondary = app.buttons["analytics.level.secondary"]
        scrollToHittable(secondary, app: app)
        secondary.tap()
        let barToggle = app.buttons["analytics.chart.bar"]
        scrollToHittable(barToggle, app: app)
        barToggle.tap()
        let rent = app.buttons["analytics.category.cat-expense-rent"]
        XCTAssertTrue(rent.waitForExistence(timeout: 10))
        scrollToHittable(rent, app: app)
        rent.tap()
        XCTAssertTrue(app.navigationBars["搜索账单"].waitForExistence(timeout: 10))
        let countAgain = app.staticTexts["search.count"]
        XCTAssertTrue(countAgain.waitForExistence(timeout: 10))
        waitForLabel(countAgain, "共 1 笔")
        XCTAssertTrue(app.staticTexts["分类 房租"].waitForExistence(timeout: 5))
        attach("12-search-drilldown")
    }

    func testSearchStateSurvivesDetailAndChartStyleToggle() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        app.buttons["home.search"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("咖啡\n")
        XCTAssertTrue(app.staticTexts["search.count"].waitForExistence(timeout: 10))
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'search.row.'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.navigationBars["账单详情"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["搜索账单"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.searchFields.firstMatch.value as? String, "咖啡")
        waitForLabel(app.staticTexts["search.count"], "共 1 笔")

        openTab("图表", app: app)
        XCTAssertTrue(app.navigationBars["统计分析"].waitForExistence(timeout: 10))
        openAnalyticsCategoryStats(app)
        let pie = app.buttons["analytics.chart.pie"]
        scrollToHittable(pie, app: app)
        pie.tap()
        let pieChart = app.descendants(matching: .any)["analytics.chart.pieView"]
        XCTAssertTrue(pieChart.waitForExistence(timeout: 5))
        let secondary = app.buttons["analytics.level.secondary"]
        scrollToHittable(secondary, app: app)
        secondary.tap()
        app.buttons["analytics.chart.bar"].tap()
        XCTAssertTrue(app.buttons["analytics.category.cat-expense-rent"].waitForExistence(timeout: 10))
    }

    func testSearchLevelFilterAndSharedTimeRange() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        app.buttons["home.search"].tap()
        XCTAssertTrue(app.navigationBars["搜索账单"].waitForExistence(timeout: 10))
        app.buttons["search.filterButton"].tap()
        XCTAssertTrue(app.navigationBars["筛选条件"].waitForExistence(timeout: 10))
        app.buttons["filter.categories"].tap()
        XCTAssertTrue(app.navigationBars["选择分类"].waitForExistence(timeout: 10))

        let secondary = app.segmentedControls.buttons["二级分类"].firstMatch
        if secondary.waitForExistence(timeout: 2) {
            secondary.tap()
        } else {
            app.buttons["二级分类"].firstMatch.tap()
        }
        let lunch = app.buttons["filter.category.cat-expense-lunch"]
        XCTAssertTrue(lunch.waitForExistence(timeout: 10))
        lunch.tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["筛选条件"].waitForExistence(timeout: 10))
        app.buttons["filter.apply"].tap()
        XCTAssertTrue(app.navigationBars["搜索账单"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["分类 午餐"].waitForExistence(timeout: 10))

        app.buttons["search.timeRange"].tap()
        XCTAssertTrue(app.navigationBars["选择时间范围"].waitForExistence(timeout: 10))
        app.buttons["timeRange.kind.year"].tap()
        app.buttons["timeRange.apply"].tap()
        XCTAssertTrue(app.navigationBars["搜索账单"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["search.timeRange"].label.contains("年"))
    }

    // MARK: - Batch 2: templates (restored per V1.1 interaction spec)

    // MARK: - Manage/data

    func testManageCategoriesAndDataScreen() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("我的", app: app)
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))

        let dataLink = app.buttons["manage.data"]
        scrollToHittable(dataLink, app: app)
        dataLink.tap()
        XCTAssertTrue(app.navigationBars["数据管理"].waitForExistence(timeout: 10))
        let backupJSON = app.buttons["data.backupJSON"]
        scrollToHittable(backupJSON, app: app)
        XCTAssertTrue(backupJSON.exists)
        XCTAssertTrue(app.buttons["data.restoreJSON"].exists)
        XCTAssertTrue(app.staticTexts["JSON 完整备份"].exists)
        attach("13-data-management")
        let exportCSV = app.buttons["data.exportCSV"]
        scrollToHittable(exportCSV, app: app)
        XCTAssertTrue(exportCSV.exists)
        XCTAssertTrue(app.buttons["data.import"].exists)
        XCTAssertTrue(app.staticTexts["CSV 账单"].exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))

        let categoriesLink = app.buttons["manage.categories"]
        scrollToHittable(categoriesLink, app: app)
        categoriesLink.tap()
        XCTAssertTrue(app.navigationBars["分类管理"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["categories.add"].exists)
        XCTAssertTrue(app.buttons["categories.sort"].exists)
        XCTAssertTrue(app.staticTexts["餐饮"].exists)
        attach("14-categories")
    }

    func testDuplicateReviewUsesPerRowDecisionsAndResetsAfterMappingChange() {
        let app = launch(seedDemo: false, seedImportReview: true)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("我的", app: app)
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        let dataLink = app.buttons["manage.data"]
        scrollToHittable(dataLink, app: app)
        dataLink.tap()
        XCTAssertTrue(app.navigationBars["数据管理"].waitForExistence(timeout: 10))

        // The DEBUG-only fixture opens the import sheet once. The file has
        // 11 valid rows: 2 ordinary, 7 source-ID suspects, 1 ID conflict,
        // 1 certain duplicate. Default import count must be 2 + 7 = 9.
        XCTAssertTrue(app.buttons["import.next"].waitForExistence(timeout: 20))
        app.buttons["import.next"].tap()
        XCTAssertTrue(app.buttons["import.confirm"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["import.confirm"].label.contains("确认并导入 9 条"),
                      "defaults: 2 ordinary + 7 suspected; conflict and certain excluded")

        // Defaults and per-row decisions: suspected rows are retained by
        // default; the same-ID content conflict is not. Skip two suspected rows.
        let suspected2 = app.switches["import.duplicate.include.2"]
        scrollToMiddle(suspected2, app: app)
        XCTAssertEqual(suspected2.value as? String, "1", "suspected duplicates are retained by default")
        let conflict3 = app.switches["import.duplicate.include.3"]
        scrollToMiddle(conflict3, app: app)
        XCTAssertEqual(conflict3.value as? String, "0", "same-ID content conflicts are not imported by default")
        tapSwitch(conflict3)
        XCTAssertEqual(conflict3.value as? String, "1")
        XCTAssertTrue(app.buttons["import.confirm"].label.contains("确认并导入 10 条"))
        let suspected5 = app.switches["import.duplicate.include.5"]
        scrollToMiddle(suspected5, app: app)
        XCTAssertEqual(suspected5.value as? String, "1")
        tapSwitch(suspected5)
        XCTAssertEqual(suspected5.value as? String, "0")
        XCTAssertTrue(app.buttons["import.confirm"].label.contains("确认并导入 9 条"))
        let suspected6 = app.switches["import.duplicate.include.6"]
        scrollToMiddle(suspected6, app: app)
        tapSwitch(suspected6)
        XCTAssertEqual(suspected6.value as? String, "0")
        XCTAssertTrue(app.buttons["import.confirm"].label.contains("确认并导入 8 条"))
        let lastReviewRow = app.switches["import.duplicate.include.10"]
        scrollToMiddle(lastReviewRow, app: app)
        XCTAssertTrue(lastReviewRow.exists, "all duplicate/conflict rows must be reachable, not just the first five")
        attach("p26-duplicate-review-row10")

        // Return to field mapping, deliberately unmap 备注, and review again.
        // Decisions made for the previous analysis must not be reused.
        app.buttons["import.back"].tap()
        XCTAssertTrue(app.buttons["import.next"].waitForExistence(timeout: 20))
        let notePicker = app.buttons["import.mapping.note"]
        scrollToMiddle(notePicker, app: app)
        notePicker.tap()
        let unmapped = app.buttons["未映射"].firstMatch
        XCTAssertTrue(unmapped.waitForExistence(timeout: 5))
        unmapped.tap()
        app.buttons["import.next"].tap()
        XCTAssertTrue(app.buttons["import.confirm"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["import.confirm"].label.contains("确认并导入 9 条"),
                      "mapping change resets decisions to defaults")
        let suspectedAfterBack = app.switches["import.duplicate.include.2"]
        scrollToMiddle(suspectedAfterBack, app: app)
        XCTAssertEqual(suspectedAfterBack.value as? String, "1", "suspected rows return to default retain")
        let conflictAfterBack = app.switches["import.duplicate.include.3"]
        scrollToMiddle(conflictAfterBack, app: app)
        XCTAssertEqual(conflictAfterBack.value as? String, "0", "old conflict-retain decision must not carry over")

        // Make the same per-row choices on the new analysis and import 8 rows.
        tapSwitch(conflictAfterBack)
        XCTAssertEqual(conflictAfterBack.value as? String, "1")
        XCTAssertTrue(app.buttons["import.confirm"].label.contains("确认并导入 10 条"))
        let suspected5AfterBack = app.switches["import.duplicate.include.5"]
        scrollToMiddle(suspected5AfterBack, app: app)
        XCTAssertEqual(suspected5AfterBack.value as? String, "1")
        tapSwitch(suspected5AfterBack)
        XCTAssertEqual(suspected5AfterBack.value as? String, "0")
        XCTAssertTrue(app.buttons["import.confirm"].label.contains("确认并导入 9 条"))
        let suspected6AfterBack = app.switches["import.duplicate.include.6"]
        scrollToMiddle(suspected6AfterBack, app: app)
        tapSwitch(suspected6AfterBack)
        XCTAssertEqual(suspected6AfterBack.value as? String, "0")
        XCTAssertTrue(app.buttons["import.confirm"].label.contains("确认并导入 8 条"))
        app.buttons["import.confirm"].tap()
        XCTAssertTrue(app.staticTexts["导入完成"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts["8 笔"].waitForExistence(timeout: 5),
                      "preview count and result count must agree")
        attach("p26-duplicate-review-result")

        // The existing fixture row with note 原冲突保留 must still be there;
        // retaining the conflict created a new row instead of overwriting it.
        app.buttons["import.done"].tap()
        openTab("明细", app: app)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        app.buttons["home.search"].tap()
        XCTAssertTrue(app.navigationBars["搜索账单"].waitForExistence(timeout: 10))
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("原冲突保留\n")
        let count = app.staticTexts["search.count"]
        XCTAssertTrue(count.waitForExistence(timeout: 10))
        waitForLabel(count, "共 1 笔")
    }

    func testDataManagementP2SafetyCopyAndCSVEntryPoints() {
        let app = launch(seedDemo: true, seedSafetyBackup: true)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("我的", app: app)
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        let dataLink = app.buttons["manage.data"]
        scrollToHittable(dataLink, app: app)
        dataLink.tap()
        XCTAssertTrue(app.navigationBars["数据管理"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["该做一次独立完整备份了"].waitForExistence(timeout: 5))
        attach("17-p2-data-management-reminder")
        let exportCSV = app.buttons["data.exportCSV"]
        scrollToHittable(exportCSV, app: app)
        XCTAssertTrue(exportCSV.exists)
        XCTAssertTrue(app.buttons["data.import"].exists)

        let safety = app.buttons["data.safetyBackups"]
        scrollToHittable(safety, app: app)
        // Bring the row below the translucent navigation bar before tapping.
        app.swipeDown()
        XCTAssertTrue(safety.isHittable)
        safety.tap()
        XCTAssertTrue(app.navigationBars["安全副本"].waitForExistence(timeout: 10))
        let firstSafety = app.buttons["safetyBackup.row.0"]
        XCTAssertTrue(firstSafety.waitForExistence(timeout: 10))
        attach("15-safety-backups")
        firstSafety.tap()
        XCTAssertTrue(app.navigationBars["安全副本详情"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["safetyBackup.detail.restore"].exists)
        XCTAssertTrue(app.buttons["safetyBackup.detail.export"].exists)
        XCTAssertTrue(app.buttons["safetyBackup.detail.delete"].exists)
        attach("16-safety-backup-detail")
    }
    // MARK: - V1.2 detail, quick entry and navigation

    func testQuickEntryTabStaysAvailableAndFilterSurvivesExcludedSave() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        app.buttons["home.type.expense"].tap()
        let count = app.staticTexts["home.count"]
        let before = count.label
        XCTAssertTrue(app.tabBars.buttons["记一笔"].isHittable)
        openTab("记一笔", app: app)
        XCTAssertTrue(app.buttons["quickEntry.type.expense"].waitForExistence(timeout: 10))
        app.buttons["quickEntry.type.income"].tap()
        openCategoryPicker(app)
        let salary = app.buttons["quickEntry.category.cat-income-salary"]
        XCTAssertTrue(salary.waitForExistence(timeout: 10))
        salary.tap()
        tapAmount("5", app: app)
        app.buttons["quickEntry.key.done"].tap()

        let toast = app.descendants(matching: .any)["root.toast"]
        let filteredToast = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "筛选条件未改变"), object: toast
        )
        XCTAssertEqual(XCTWaiter().wait(for: [filteredToast], timeout: 8), .completed)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["home.type.expense"].isSelected)
        waitForLabel(count, before)
        app.buttons["home.type.income"].tap()
        XCTAssertTrue(app.staticTexts["工资"].firstMatch.waitForExistence(timeout: 10))
    }

    func testCategorySettingsFromEntryReturnsWithFormInputPreserved() {
        let app = launch(seedDemo: false)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openEntry(app)
        chooseBreakfast(app)
        tapAmount("12", app: app)
        let note = app.textFields["quickEntry.note"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.tap()
        note.typeText("保留\n")

        app.buttons["quickEntry.category"].tap()
        XCTAssertTrue(app.buttons["quickEntry.categoryBack"].waitForExistence(timeout: 10))
        app.buttons["quickEntry.categoryBack"].tap()
        let settings = app.buttons["quickEntry.categorySettings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        XCTAssertTrue(app.navigationBars["分类管理"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["quickEntry.category.system-category-expense-uncategorized"].exists)
        XCTAssertTrue(app.buttons["categories.add"].exists)
        app.navigationBars["分类管理"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["quickEntry.categorySettings"].waitForExistence(timeout: 10))
        app.buttons["quickEntry.category.cat-expense-dining"].tap()
        let breakfast = app.buttons["quickEntry.category.cat-expense-breakfast"]
        XCTAssertTrue(breakfast.waitForExistence(timeout: 10))
        breakfast.tap()
        XCTAssertTrue(app.buttons["quickEntry.key.1"].waitForExistence(timeout: 10))
        waitForLabel(app.staticTexts["quickEntry.amount"], "金额 12")
        XCTAssertEqual(app.textFields["quickEntry.note"].value as? String, "保留")
    }

    func testAnalyticsTrendSelectionDrivesDetailsAndGranularityHasNoDay() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("图表", app: app)
        XCTAssertTrue(app.navigationBars["统计分析"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["analytics.trend.week"].isSelected)
        XCTAssertFalse(app.buttons["analytics.trend.day"].exists)
        let incomeTotal = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "收入 ")
        ).firstMatch
        XCTAssertTrue(incomeTotal.waitForExistence(timeout: 10))
        let originalIncomeLabel = incomeTotal.label
        let count = app.staticTexts["analytics.details.count"]
        XCTAssertTrue(count.waitForExistence(timeout: 10))
        let originalCount = count.label

        let chart = app.descendants(matching: .any)["analytics.trend.chart"]
        XCTAssertTrue(chart.waitForExistence(timeout: 10))
        chart.tap()
        let selection = app.descendants(matching: .any)["analytics.trend.selection"]
        XCTAssertTrue(selection.waitForExistence(timeout: 10))
        waitForLabelChange(count, from: originalCount)
        XCTAssertFalse(app.staticTexts[originalIncomeLabel].exists)
        app.buttons["analytics.trend.clearSelection"].tap()
        XCTAssertTrue(app.staticTexts[originalIncomeLabel].waitForExistence(timeout: 10))
        waitForLabel(count, originalCount)

        app.buttons["analytics.trend.month"].tap()
        XCTAssertTrue(app.buttons["analytics.trend.month"].isSelected)
        app.buttons["analytics.trend.year"].tap()
        XCTAssertTrue(app.buttons["analytics.trend.year"].isSelected)
        XCTAssertTrue(app.descendants(matching: .any)["analytics.trend.chart"].exists)
    }

    func testAnalyticsLongSpanTrendCanShowEveryBucket() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("图表", app: app)
        XCTAssertTrue(app.navigationBars["统计分析"].waitForExistence(timeout: 10))
        chooseQuickSpan("year", app: app)
        let chart = app.descendants(matching: .any)["analytics.trend.chart"]
        XCTAssertTrue(chart.waitForExistence(timeout: 10))
        let showAll = app.buttons["analytics.trend.showAll"]
        XCTAssertTrue(showAll.waitForExistence(timeout: 5))
        XCTAssertEqual(showAll.label, "查看全部")
        scrollToHittable(chart, app: app)
        let firstVisibleRange = chart.value as? String
        XCTAssertTrue(firstVisibleRange?.hasPrefix("1–7 / ") == true,
                      "the default trend window shows the first seven buckets: \(firstVisibleRange ?? "nil")")
        chart.swipeLeft()
        let scrolledVisibleRange = chart.value as? String
        XCTAssertNotEqual(scrolledVisibleRange, firstVisibleRange,
                          "a horizontal swipe must move the chart's visible bucket window")
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.descendants(matching: .any)["analytics.trend.selection"]
            .waitForExistence(timeout: 5),
                      "tap-to-select must still work at the scrolled position")
        app.buttons["analytics.trend.clearSelection"].tap()
        chart.swipeRight()
        XCTAssertNotEqual(chart.value as? String, scrolledVisibleRange)
        scrollToHittable(showAll, app: app)
        showAll.tap()
        waitForLabel(showAll, "收起全部")
        XCTAssertTrue(chart.exists)
        XCTAssertTrue((chart.value as? String)?.hasPrefix("1–") == true)
        chart.swipeLeft()
        chart.swipeRight()
        XCTAssertTrue(chart.exists)
        showAll.tap()
        waitForLabel(showAll, "查看全部")
    }

    func testAnalyticsSingleBucketTrendChartOpensAndSelectsWithoutCrashing() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("图表", app: app)
        XCTAssertTrue(app.buttons["analytics.periodTitle"].waitForExistence(timeout: 10))

        // Narrow the trend to one day so the chart has the single-bucket shape
        // that used to trap inside Swift Charts' scroll geometry update.
        let components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        let year = "\(components.year!)年"
        let month = "\(components.month!)月"
        let day = "\(components.day!)日"
        app.buttons["analytics.periodTitle"].tap()
        XCTAssertTrue(app.navigationBars["选择时间范围"].waitForExistence(timeout: 10))
        app.buttons["timeRange.kind.custom"].tap()
        for (buttonId, title) in [
            ("timeRange.custom.start", "开始日期"),
            ("timeRange.custom.end", "结束日期")
        ] {
            app.buttons[buttonId].tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 10))
            XCTAssertGreaterThanOrEqual(app.pickerWheels.count, 3)
            app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: year)
            app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: month)
            app.pickerWheels.element(boundBy: 2).adjust(toPickerWheelValue: day)
            app.buttons["\(buttonId).confirm"].tap()
            XCTAssertTrue(app.navigationBars["选择时间范围"].waitForExistence(timeout: 10))
        }
        XCTAssertTrue(app.buttons["timeRange.apply"].isEnabled)
        app.buttons["timeRange.apply"].tap()
        XCTAssertTrue(app.buttons["analytics.periodTitle"].waitForExistence(timeout: 10))

        let chart = app.descendants(matching: .any)["analytics.trend.chart"]
        XCTAssertTrue(chart.waitForExistence(timeout: 10))
        for granularity in ["week", "month", "year"] {
            app.buttons["analytics.trend.\(granularity)"].tap()
            XCTAssertTrue(chart.waitForExistence(timeout: 5))
        }
        chart.tap()
        XCTAssertTrue(app.descendants(matching: .any)["analytics.trend.selection"]
            .waitForExistence(timeout: 5))
        app.buttons["analytics.trend.clearSelection"].tap()
        chart.swipeLeft()
        chart.swipeRight()
        XCTAssertTrue(chart.exists)
        attach("24-analytics-single-bucket")
    }

    func testAnalyticsCategoryScopeAndChartToggle() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("图表", app: app)
        XCTAssertTrue(app.navigationBars["统计分析"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["analytics.categoryType.all"].exists)
        for _ in 0..<4 { app.swipeUp() }
        XCTAssertTrue(app.buttons["analytics.categoryStats.open"].exists,
                      "category stats menu must stay reachable after scrolling the detail list")
        openAnalyticsCategoryStats(app)
        attach("23-category-stats-sheet")
        let allScope = app.buttons["analytics.categoryType.all"]
        scrollToHittable(allScope, app: app)
        XCTAssertTrue(allScope.isSelected)
        XCTAssertTrue(app.staticTexts["analytics.category.shareNote"].label.contains("收入 + 支出"))
        XCTAssertTrue(app.descendants(matching: .any)["analytics.category.legend"].exists)
        XCTAssertTrue(app.buttons["analytics.chart.pie"].exists)
        XCTAssertTrue(app.buttons["analytics.chart.bar"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["analytics.chart.pieView"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["analytics.chart.barView"].exists)

        let pie = app.buttons["analytics.chart.pie"]
        let bar = app.buttons["analytics.chart.bar"]
        bar.tap()
        XCTAssertTrue(app.descendants(matching: .any)["analytics.chart.barView"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["analytics.chart.pieView"].exists)
        pie.tap()
        XCTAssertTrue(app.descendants(matching: .any)["analytics.chart.pieView"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["analytics.chart.barView"].exists)

        app.buttons["analytics.categoryType.income"].tap()
        XCTAssertTrue(app.staticTexts["analytics.category.shareNote"].label.contains("总收入"))
        app.buttons["analytics.categoryType.expense"].tap()
        XCTAssertTrue(app.staticTexts["analytics.category.shareNote"].label.contains("总支出"))
        app.buttons["analytics.categoryType.all"].tap()
        XCTAssertTrue(app.buttons["analytics.level.secondary"].exists)
    }

    func testAnalyticsCategoryChartsSelectThenDrillIntoDetails() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("图表", app: app)
        XCTAssertTrue(app.navigationBars["统计分析"].waitForExistence(timeout: 10))
        openAnalyticsCategoryStats(app)

        let selectionDetail = app.buttons["analytics.chart.selectionDetail"]
        let pie = app.descendants(matching: .any)["analytics.chart.pieView"]
        XCTAssertTrue(pie.waitForExistence(timeout: 5))
        XCTAssertTrue(selectionDetail.exists, "the pie should start with the largest slice selected")
        let beforeDrag = selectionDetail.label
        // Today's demo salary slice spans 64.3% of the ring, so rotate more
        // than 116 degrees to cross into the next category.
        let pieStart = pie.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.5))
        let pieEnd = pie.coordinate(withNormalizedOffset: CGVector(dx: 0.32, dy: 0.4))
        pieStart.press(forDuration: 0.1, thenDragTo: pieEnd)
        waitForLabelChange(selectionDetail, from: beforeDrag)
        attach("24b-category-pie-selected")
        selectionDetail.tap()
        XCTAssertTrue(app.navigationBars["搜索账单"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["分类统计"].waitForExistence(timeout: 10))

        // 条形图 is the recording's ranking-list style: a category row itself is
        // the tappable detail entry (there is no second selection card).
        let barButton = app.buttons["analytics.chart.bar"]
        scrollToHittable(barButton, app: app)
        barButton.tap()
        let bar = app.descendants(matching: .any)["analytics.chart.barView"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        XCTAssertFalse(selectionDetail.exists)
        let homeRow = app.buttons["analytics.category.cat-expense-home"]
        XCTAssertTrue(homeRow.waitForExistence(timeout: 5))
        scrollToHittable(homeRow, app: app)
        attach("24c-category-bar-ranking")
        homeRow.tap()
        XCTAssertTrue(app.navigationBars["搜索账单"].waitForExistence(timeout: 10))
    }

    func testAnalyticsDrilldownReturnsToChartWithStatePreserved() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("图表", app: app)
        XCTAssertTrue(app.navigationBars["统计分析"].waitForExistence(timeout: 10))
        app.buttons["analytics.trend.month"].tap()
        openAnalyticsCategoryStats(app)
        let secondary = app.buttons["analytics.level.secondary"]
        scrollToHittable(secondary, app: app)
        secondary.tap()
        app.buttons["analytics.chart.bar"].tap()
        let rent = app.buttons["analytics.category.cat-expense-rent"]
        XCTAssertTrue(rent.waitForExistence(timeout: 10))
        scrollToHittable(rent, app: app)
        rent.tap()
        XCTAssertTrue(app.navigationBars["搜索账单"].waitForExistence(timeout: 10))
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'search.row.'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.navigationBars["账单详情"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["搜索账单"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["分类统计"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["analytics.level.secondary"].isSelected)
        XCTAssertTrue(app.buttons["analytics.categoryType.all"].isSelected)
        XCTAssertTrue(app.buttons["analytics.chart.bar"].isSelected)
        closeAnalyticsCategoryStats(app)
        XCTAssertTrue(app.navigationBars["统计分析"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["analytics.trend.month"].isSelected)
    }

    func testMyMetricsNavigateAndAboutIsConcise() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("我的", app: app)
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["manage.metric.transactions"].label.contains("28"))
        XCTAssertTrue(app.buttons["manage.metric.categories"].label.contains("27"))
        XCTAssertTrue(app.buttons["manage.metric.tags"].label.contains("6"))
        XCTAssertTrue(app.buttons["manage.metric.merchants"].label.contains("5"))

        app.buttons["manage.metric.categories"].tap()
        XCTAssertTrue(app.navigationBars["分类管理"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        app.buttons["manage.metric.tags"].tap()
        XCTAssertTrue(app.navigationBars["标签管理"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        app.buttons["manage.metric.merchants"].tap()
        XCTAssertTrue(app.navigationBars["常用商户"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))

        let about = app.buttons["manage.about"]
        scrollToHittable(about, app: app)
        about.tap()
        XCTAssertTrue(app.navigationBars["关于账页"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["不需要账号"].exists)
        XCTAssertTrue(app.staticTexts["没有广告"].exists)
        XCTAssertFalse(app.staticTexts["永久免费"].exists)
        XCTAssertTrue(app.staticTexts["在「数据管理」可导出完整 JSON 备份，并用 JSON 或 .plbackup 在本机恢复。"].exists)
        XCTAssertFalse(app.staticTexts["在「数据管理」可导出 CSV 或完整 JSON 备份，并在本机恢复。"].exists)
        XCTAssertTrue(app.buttons["about.pro"].exists)
        XCTAssertTrue(app.staticTexts["现有功能全部免费"].exists)
        attach("15-about")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        // The list was scrolled to 关于; return to the genuine top instead of
        // relying on a partially clipped "hittable" row under the nav bar.
        for _ in 0..<6 { app.swipeDown() }
        let bills = app.buttons["manage.metric.transactions"]
        XCTAssertTrue(bills.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(bills.frame.minY, 110)
        bills.tap()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
    }

    func testCustomCategoryIconPickedFromPhotosPersistsAndCanBeCleared() {
        let app = launch(seedDemo: false)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("我的", app: app)
        XCTAssertTrue(app.buttons["manage.categories"].waitForExistence(timeout: 10))
        app.buttons["manage.categories"].tap()
        XCTAssertTrue(app.navigationBars["分类管理"].waitForExistence(timeout: 10))
        app.buttons["categories.add"].tap()
        XCTAssertTrue(app.navigationBars["新建分类"].waitForExistence(timeout: 10))
        let name = app.textFields["categoryEditor.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        name.typeText("照片分类")
        let choose = app.buttons["categoryEditor.icon.choosePhoto"]
        scrollToHittable(choose, app: app)
        choose.tap()
        XCTAssertTrue(app.navigationBars["照片"].waitForExistence(timeout: 10))
        let photo = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 10))
        // PHPicker's grid images are exposed but not marked hittable by XCUITest;
        // tap an app-level screen coordinate within the visible first row instead.
        XCTAssertTrue(photo.exists)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.43)).tap()
        let clear = app.buttons["categoryEditor.icon.clearCustom"]
        XCTAssertTrue(clear.waitForExistence(timeout: 15), "Selected photo should be normalized and attached")
        XCTAssertTrue(app.buttons["categoryEditor.save"].isEnabled)
        app.buttons["categoryEditor.save"].tap()
        XCTAssertTrue(app.navigationBars["分类管理"].waitForExistence(timeout: 10))
        let newRow = app.staticTexts["照片分类"]
        scrollToHittable(newRow, app: app, maxSwipes: 14)
        newRow.tap()
        XCTAssertTrue(app.navigationBars["编辑分类"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["categoryEditor.icon.clearCustom"].waitForExistence(timeout: 10),
                      "Custom icon filename should persist with the category")
        app.buttons["categoryEditor.icon.clearCustom"].tap()
        XCTAssertFalse(app.buttons["categoryEditor.icon.clearCustom"].exists)
        app.buttons["categoryEditor.save"].tap()
        XCTAssertTrue(app.navigationBars["分类管理"].waitForExistence(timeout: 10))
        let newRowAgain = app.staticTexts["照片分类"]
        scrollToHittable(newRowAgain, app: app, maxSwipes: 14)
        newRowAgain.tap()
        XCTAssertTrue(app.navigationBars["编辑分类"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["categoryEditor.icon.clearCustom"].exists)
        XCTAssertTrue(app.buttons["categoryEditor.icon.choosePhoto"].exists)
    }

    func testAnalyticsDetailSortMenuSwitchesTimeAndAmount() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("图表", app: app)
        XCTAssertTrue(app.navigationBars["统计分析"].waitForExistence(timeout: 10))
        let sort = app.buttons["analytics.details.sort"]
        XCTAssertTrue(sort.waitForExistence(timeout: 10))
        let initial = sort.label
        XCTAssertTrue(initial.contains("最新优先"))
        sort.tap()
        let amountDesc = app.buttons["analytics.details.sort.amountDesc"]
        if amountDesc.waitForExistence(timeout: 5) { amountDesc.tap() } else { app.buttons["金额 · 从高到低"].firstMatch.tap() }
        waitForLabelChange(sort, from: initial)
        XCTAssertTrue(sort.label.contains("金额"))
        XCTAssertTrue(sort.label.contains("高到低"))
        sort.tap()
        let dateAsc = app.buttons["analytics.details.sort.dateAsc"]
        if dateAsc.waitForExistence(timeout: 5) { dateAsc.tap() } else { app.buttons["时间 · 最早优先"].firstMatch.tap() }
        waitForLabelChange(sort, from: "明细排序，当前 金额 · 从高到低")
        XCTAssertTrue(sort.label.contains("最早优先"))
    }

    // MARK: - V1.3 batch 1

    func testTimeRangeQuickMenuSwitchesQuarterAndOpensCustomSheet() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["timeRange.quick.year"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["timeRange.quick.quarter"].exists)
        // On this width only 年/季度 fit inline; the currently selected 月 is
        // shown in the overflow menu's label.
        let more = app.buttons["timeRange.quickMenu"]
        XCTAssertTrue(more.exists)
        XCTAssertTrue(more.label.contains("月"))
        attach("16-quick-span-horizontal")
        chooseQuickSpan("quarter", app: app)
        // The longer quarter title leaves room for fewer visible shortcuts;
        // the selected 季度 can therefore be the overflow menu's current label.
        if app.buttons["timeRange.quick.quarter"].exists {
            XCTAssertTrue(app.buttons["timeRange.quick.quarter"].isSelected)
        } else {
            XCTAssertTrue(app.buttons["timeRange.quickMenu"].label.contains("季度"))
        }
        XCTAssertTrue(app.buttons["home.monthPicker"].label.contains("季度"))

        let before = app.buttons["home.monthPicker"].label
        app.buttons["home.previousMonth"].tap()
        waitForLabelChange(app.buttons["home.monthPicker"], from: before)
        XCTAssertFalse(app.navigationBars["搜索账单"].exists)

        chooseQuickSpan("custom", app: app)
        XCTAssertTrue(app.navigationBars["选择时间范围"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["timeRange.custom.start"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["timeRange.custom.end"].exists)
        app.navigationBars["选择时间范围"].buttons["取消"].tap()
        XCTAssertTrue(app.navigationBars["明细"].waitForExistence(timeout: 10))
    }

    func testAnalyticsRangeUsesTheSameFiveSpansAndQuickMenu() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        let homeRangeLabel = app.buttons["home.monthPicker"].label
        openTab("图表", app: app)
        XCTAssertTrue(app.navigationBars["统计分析"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["analytics.periodTitle"].label, homeRangeLabel,
                       "明细 and 图表 must show the same shared time-range title")
        XCTAssertTrue(app.buttons["timeRange.quick.year"].exists ||
                      app.buttons["timeRange.quickMenu"].exists)
        app.buttons["analytics.periodTitle"].tap()
        XCTAssertTrue(app.navigationBars["选择时间范围"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["timeRange.kind.year"].exists)
        XCTAssertTrue(app.buttons["timeRange.kind.quarter"].exists)
        XCTAssertTrue(app.buttons["timeRange.kind.month"].exists)
        XCTAssertTrue(app.buttons["timeRange.kind.week"].exists)
        XCTAssertTrue(app.buttons["timeRange.kind.custom"].exists)
        XCTAssertFalse(app.buttons["timeRange.kind.day"].exists)
        XCTAssertFalse(app.buttons["timeRange.kind.all"].exists)
        app.navigationBars["选择时间范围"].buttons["取消"].tap()
        XCTAssertTrue(app.navigationBars["统计分析"].waitForExistence(timeout: 10))
    }

    func testQuickEntryBackRestoresPreviousSearchStateAndShowsTabBar() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        app.buttons["home.search"].tap()
        XCTAssertTrue(app.navigationBars["搜索账单"].waitForExistence(timeout: 10))
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("咖啡\n")
        XCTAssertTrue(app.staticTexts["search.count"].waitForExistence(timeout: 10))
        waitForLabel(app.staticTexts["search.count"], "共 1 笔")

        openTab("记一笔", app: app)
        XCTAssertTrue(app.buttons["quickEntry.back"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["记一笔"].isSelected)
        XCTAssertTrue(app.tabBars.buttons["明细"].exists)
        XCTAssertFalse(app.buttons["quickEntry.cancel"].exists)
        app.buttons["quickEntry.back"].tap()
        XCTAssertTrue(app.navigationBars["搜索账单"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.searchFields.firstMatch.value as? String, "咖啡")
        waitForLabel(app.staticTexts["search.count"], "共 1 笔")
    }

    func testMyTopMetricsCanBeCustomizedOrderedAndOpenDetails() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("我的", app: app)
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["manage.metrics.customize"].exists)
        app.buttons["manage.metrics.customize"].tap()
        XCTAssertTrue(app.navigationBars["顶部统计"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["已显示（4/4）"].exists)
        XCTAssertTrue(app.staticTexts["未展示"].exists)
        for metric in ["income", "expense", "net"] {
            XCTAssertTrue(app.buttons["metricEditor.add.\(metric)"].exists)
        }
        app.buttons["metricEditor.remove.merchants"].tap()
        XCTAssertTrue(app.buttons["metricEditor.add.merchants"].exists)
        app.buttons["metricEditor.add.income"].tap()
        app.buttons["metricEditor.up.income"].tap()
        app.buttons["metricEditor.save"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["manage.metric.income"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["manage.metric.merchants"].exists)
        XCTAssertTrue(app.buttons["manage.metric.income"].label.contains("35,200.00"))
        let orderedXs = ["transactions", "categories", "income", "tags"].map {
            app.buttons["manage.metric.\($0)"].frame.minX
        }
        XCTAssertEqual(orderedXs, orderedXs.sorted())

        app.buttons["manage.metric.income"].tap()
        XCTAssertTrue(app.navigationBars["搜索账单"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["search.count"].waitForExistence(timeout: 10))
        waitForLabel(app.staticTexts["search.count"], "共 5 笔")
    }

    func testLanguageSettingSwitchesInterfaceImmediately() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("我的", app: app)
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        let languageLink = app.buttons["manage.language"]
        scrollToHittable(languageLink, app: app)
        languageLink.tap()
        XCTAssertTrue(app.navigationBars["语言"].waitForExistence(timeout: 10))
        app.buttons["language.en"].tap()
        XCTAssertTrue(app.navigationBars["Me"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["Transactions"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Charts"].exists)
        XCTAssertTrue(app.tabBars.buttons["Add"].exists)
        XCTAssertTrue(app.tabBars.buttons["Me"].exists)
        XCTAssertTrue(app.buttons["manage.metric.transactions"].label.contains("Transactions"))
        attach("18-language-switch")

        // After the language rebuild the list is lazy again: scroll the list
        // up explicitly before resolving the off-screen language link.
        for _ in 0..<4 { app.swipeUp() }
        let englishLanguageLink = app.buttons["manage.language"]
        XCTAssertTrue(englishLanguageLink.waitForExistence(timeout: 5))
        XCTAssertTrue(englishLanguageLink.label.contains("Language"))
        englishLanguageLink.tap()
        XCTAssertTrue(app.navigationBars["Language"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["App Language"].exists)
        app.buttons["language.zh-Hans"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["明细"].waitForExistence(timeout: 5))
    }

    // MARK: - V1.3 batch 3: multi-currency

    private func selectCurrency(_ code: String, app: XCUIApplication) {
        XCTAssertTrue(app.navigationBars["交易货币"].waitForExistence(timeout: 10))
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText(code + "\n")
        let option = app.buttons["currency.option.\(code)"]
        XCTAssertTrue(option.waitForExistence(timeout: 10))
        option.tap()
        XCTAssertTrue(app.buttons["quickEntry.currency"].waitForExistence(timeout: 10))
    }

    private func setEntryCurrencyVisibility(_ visible: Bool, app: XCUIApplication) {
        openTab("我的", app: app)
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        let currencyLink = app.buttons["manage.currency"]
        scrollToHittable(currencyLink, app: app)
        currencyLink.tap()
        XCTAssertTrue(app.navigationBars["货币与汇率"].waitForExistence(timeout: 10))
        let toggle = app.switches["currency.entry.showField"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let target = visible ? "1" : "0"
        if toggle.value as? String != target {
            let switchControl = toggle.switches.firstMatch
            if switchControl.waitForExistence(timeout: 2) {
                switchControl.tap()
            } else {
                toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            }
        }
        XCTAssertEqual(toggle.value as? String, target)
        openTab("明细", app: app)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 10))
    }

    func testEntryCurrencyFieldIsOptInByDefault() {
        let app = launch(seedDemo: false)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openEntry(app)
        XCTAssertTrue(app.buttons["quickEntry.type.expense"].isSelected)
        XCTAssertFalse(app.buttons["quickEntry.currency"].exists)
        XCTAssertFalse(app.textFields["quickEntry.rate"].exists)
        app.buttons["quickEntry.back"].tap()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 10))

        setEntryCurrencyVisibility(true, app: app)
        openEntry(app)
        XCTAssertTrue(app.buttons["quickEntry.currency"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["quickEntry.currency"].label.contains("CNY"))
    }

    func testForeignCurrencyEntryUsesRateSnapshotInBaseTotals() {
        let app = launch(seedDemo: false)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        setEntryCurrencyVisibility(true, app: app)
        openEntry(app)
        chooseBreakfast(app)
        tapAmount("50", app: app)
        app.buttons["quickEntry.currency"].tap()
        selectCurrency("USD", app: app)
        XCTAssertTrue(app.buttons["quickEntry.currency"].label.contains("USD"))
        XCTAssertTrue(app.staticTexts["quickEntry.rateMissing"].waitForExistence(timeout: 5))
        let rate = app.textFields["quickEntry.rate"]
        XCTAssertTrue(rate.waitForExistence(timeout: 5))
        rate.tap()
        rate.typeText("7.2")
        app.buttons["quickEntry.noteDone"].tap()
        attach("17-foreign-currency")
        XCTAssertTrue(app.buttons["quickEntry.key.done"].waitForExistence(timeout: 5))
        app.buttons["quickEntry.key.done"].tap()

        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["支出 -360.00"].waitForExistence(timeout: 10))
        waitForLabel(app.staticTexts["home.count"], "共 1 笔")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "USD", "50.00")).firstMatch.exists)
        let converted = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "≈")).firstMatch
        XCTAssertTrue(converted.exists)
    }

    func testUnconvertedForeignTransactionIsShownSeparatelyAndExcludedFromTotals() {
        let app = launch(seedDemo: false)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        setEntryCurrencyVisibility(true, app: app)
        openEntry(app)
        chooseBreakfast(app)
        tapAmount("1000", app: app)
        app.buttons["quickEntry.currency"].tap()
        selectCurrency("JPY", app: app)
        XCTAssertTrue(app.staticTexts["quickEntry.rateMissing"].waitForExistence(timeout: 5))
        // JPY has zero decimal places, but the currency-agnostic rate field is
        // still available and intentionally left empty to save unconverted.
        XCTAssertTrue(app.textFields["quickEntry.rate"].exists)
        app.buttons["quickEntry.key.done"].tap()

        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["支出 0.00"].waitForExistence(timeout: 10))
        waitForLabel(app.staticTexts["home.count"], "共 1 笔")
        XCTAssertTrue(app.descendants(matching: .any)["unconverted.summary"].exists)
        let jpyLine = app.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@ AND label CONTAINS %@", "JPY", "1,000")).firstMatch
        XCTAssertTrue(jpyLine.exists)
    }

    func testCurrencySettingsCanAddRateAndChangeBaseWithoutTransactions() {
        let app = launch(seedDemo: false)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("我的", app: app)
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        let currencyLink = app.buttons["manage.currency"]
        scrollToHittable(currencyLink, app: app)
        currencyLink.tap()
        XCTAssertTrue(app.navigationBars["货币与汇率"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["currency.base.pick"].exists)
        XCTAssertTrue(app.buttons["currency.rate.add"].exists)

        app.buttons["currency.rate.add"].tap()
        XCTAssertTrue(app.navigationBars["添加汇率"].waitForExistence(timeout: 10))
        let value = app.textFields["currency.rate.value"]
        XCTAssertTrue(value.waitForExistence(timeout: 5))
        value.tap()
        value.typeText("7.2")
        app.buttons["currency.rate.save"].tap()
        XCTAssertTrue(app.navigationBars["货币与汇率"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["currency.rate.row.USD"].waitForExistence(timeout: 10))

        app.buttons["currency.base.pick"].tap()
        XCTAssertTrue(app.navigationBars["选择基准货币"].waitForExistence(timeout: 10))
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("USD\n")
        let usd = app.buttons["currency.option.USD"]
        XCTAssertTrue(usd.waitForExistence(timeout: 10))
        usd.tap()
        XCTAssertTrue(app.navigationBars["切换基准货币"].waitForExistence(timeout: 10))
        let migrateButton = app.buttons["currency.migrate.confirm"]
        XCTAssertTrue(migrateButton.waitForExistence(timeout: 5))
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: migrateButton)
        XCTAssertEqual(XCTWaiter().wait(for: [enabled], timeout: 5), .completed)
        migrateButton.tap()
        let confirm = app.buttons["确认切换"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.navigationBars["货币与汇率"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["currency.base.pick"].label.contains("USD"))
    }

    func testResetDefaultsAsksForConfirmationAndKeepsLedgerData() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "收入 ")
        ).firstMatch.waitForExistence(timeout: 10))
        openTab("我的", app: app)
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        let appearance = app.buttons["manage.appearance"]
        scrollToHittable(appearance, app: app)
        appearance.tap()
        XCTAssertTrue(app.navigationBars["外观与偏好"].waitForExistence(timeout: 10))
        let reset = app.buttons["settings.resetDefaults"]
        scrollToHittable(reset, app: app)
        reset.tap()
        XCTAssertTrue(app.alerts["恢复默认设置？"].waitForExistence(timeout: 5))
        app.alerts["恢复默认设置？"].buttons["恢复默认"].tap()
        XCTAssertTrue(app.navigationBars["外观与偏好"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        // The list preserved its scroll position near 外观与偏好; scroll to the
        // genuine top before querying the lazily loaded top metrics.
        for _ in 0..<6 { app.swipeDown() }
        let transactions = app.buttons["manage.metric.transactions"]
        XCTAssertTrue(transactions.waitForExistence(timeout: 5))
        XCTAssertTrue(transactions.label.contains("28"))
    }
}

extension PersonalLedgerUITests {
    func testAutoBackupSettingsEnablesAndWritesLocalSnapshot() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("我的", app: app)
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        let dataLink = app.buttons["manage.data"]
        scrollToHittable(dataLink, app: app)
        dataLink.tap()
        XCTAssertTrue(app.navigationBars["数据管理"].waitForExistence(timeout: 10))
        let autoBackup = app.buttons["data.autoBackup"]
        XCTAssertTrue(autoBackup.waitForExistence(timeout: 5))
        autoBackup.tap()
        XCTAssertTrue(app.navigationBars["自动备份"].waitForExistence(timeout: 10))

        let toggle = app.switches["autoBackup.enabled"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0")
        // The identifier is on the row-level Switch; the actual UISwitch is
        // its child at the trailing edge. Tap that, not the centre of the row.
        let switchControl = toggle.switches.firstMatch
        if switchControl.waitForExistence(timeout: 2) {
            switchControl.tap()
        } else {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        XCTAssertTrue(app.staticTexts["上次成功备份"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["尚未完成过自动备份"].exists == false)
        attach("19-auto-backup")
    }

    func testAppLockSettingsShowsSystemAuthenticationAndGraceOptions() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("我的", app: app)
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        let security = app.buttons["manage.security"]
        scrollToHittable(security, app: app)
        security.tap()
        XCTAssertTrue(app.navigationBars["应用锁"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["appLock.enable"].exists)
        XCTAssertTrue(app.buttons["appLock.grace.0"].exists)
        XCTAssertTrue(app.buttons["appLock.grace.60"].exists)
        XCTAssertTrue(app.staticTexts["安全说明"].exists)
        attach("20-app-lock-settings")
    }
}

extension PersonalLedgerUITests {
    func testAppLockShowsLockScreenAfterBackgroundAndUnlocks() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("我的", app: app)
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        let security = app.buttons["manage.security"]
        scrollToHittable(security, app: app)
        security.tap()
        XCTAssertTrue(app.navigationBars["应用锁"].waitForExistence(timeout: 10))
        app.buttons["appLock.enable"].tap()
        XCTAssertTrue(app.staticTexts["已启用系统验证"].waitForExistence(timeout: 8))

        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.0)
        app.activate()
        XCTAssertTrue(app.staticTexts["账页已锁定"].waitForExistence(timeout: 5))
        attach("21-app-lock-screen")
        XCTAssertTrue(app.navigationBars["应用锁"].waitForExistence(timeout: 8))
    }
}

extension PersonalLedgerUITests {
    func testCustomBackupExportShowsFiltersAndPreview() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("我的", app: app)
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        let dataLink = app.buttons["manage.data"]
        scrollToHittable(dataLink, app: app)
        dataLink.tap()
        XCTAssertTrue(app.navigationBars["数据管理"].waitForExistence(timeout: 10))

        let custom = app.buttons["data.customBackup"]
        scrollToHittable(custom, app: app)
        custom.tap()
        XCTAssertTrue(app.navigationBars["导出自定义备份"].waitForExistence(timeout: 10))

        let count = app.descendants(matching: .any)["customBackup.preview.count"]
        XCTAssertTrue(count.waitForExistence(timeout: 10))
        XCTAssertTrue(count.label.contains("28"), "all demo transactions should preview: \(count.label)")

        let expense = app.segmentedControls["backupFilter.type"].buttons["支出"]
        XCTAssertTrue(expense.waitForExistence(timeout: 5))
        expense.tap()
        let expenseCount = NSPredicate(format: "label CONTAINS %@", "23")
        XCTAssertEqual(XCTWaiter().wait(
            for: [XCTNSPredicateExpectation(predicate: expenseCount, object: count)], timeout: 10
        ), .completed, "expense filter should leave 23 demo transactions; label=\(count.label)")

        app.buttons["backupFilter.category"].tap()
        XCTAssertTrue(app.navigationBars["选择分类"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["backupFilter.category.all"].exists)
        XCTAssertTrue(app.buttons["backupFilter.category.cat-expense-breakfast"].exists)
        attach("22-custom-export-filter")
        app.buttons["backupFilter.category.done"].tap()
        XCTAssertTrue(app.navigationBars["导出自定义备份"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["customBackup.export"].isEnabled)
    }
}

extension PersonalLedgerUITests {
    func testTraditionalChineseLanguageSwitchChangesPresetDisplayOnly() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("我的", app: app)
        let language = app.buttons["manage.language"]
        scrollToHittable(language, app: app)
        language.tap()
        XCTAssertTrue(app.navigationBars["语言"].waitForExistence(timeout: 10))
        app.buttons["language.zh-Hant"].tap()
        XCTAssertTrue(app.tabBars.buttons["明細"].waitForExistence(timeout: 10))
        let categories = app.buttons["manage.categories"]
        scrollToHittable(categories, app: app)
        categories.tap()
        XCTAssertTrue(app.buttons["categories.add"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["餐飲"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["早餐"].exists)
        // IDs, assignments and the stored canonical names are untouched; only
        // the display switches back when the user chooses Simplified Chinese.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let languageAgain = app.buttons["manage.language"]
        scrollToHittable(languageAgain, app: app)
        languageAgain.tap()
        XCTAssertTrue(app.buttons["language.zh-Hans"].waitForExistence(timeout: 10))
        app.buttons["language.zh-Hans"].tap()
        XCTAssertTrue(app.tabBars.buttons["明细"].waitForExistence(timeout: 10))
    }

    func testHelpFeedbackAndAboutExposeRealSupportPathsWithoutDeadEmail() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("我的", app: app)

        let about = app.buttons["manage.about"]
        scrollToHittable(about, app: app)
        about.tap()
        let privacy = app.buttons["about.privacy"]
        XCTAssertTrue(privacy.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["about.source"].exists)
        XCTAssertTrue(app.buttons["about.licenses"].exists)
        XCTAssertTrue(app.buttons["about.supportPage"].exists)
        app.buttons["about.licenses"].tap()
        XCTAssertTrue(app.buttons["license.row.ledger"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["license.row.grdb"].exists)
        XCTAssertTrue(app.buttons["license.row.zipfoundation"].exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(privacy.waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let help = app.buttons["manage.help"]
        scrollToHittable(help, app: app)
        help.tap()
        XCTAssertTrue(app.buttons["help.topic.first-entry"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["help.topic.duplicates"].exists)
        // P3.6 added the backup-reminder topic to the backup section, so the
        // later import/export topics can start below the lazily loaded list
        // viewport. Scroll them into view instead of assuming they are on the
        // first screen (the topic still has to exist and be reachable).
        let csvColumns = app.buttons["help.topic.csv-columns"]
        scrollToHittable(csvColumns, app: app)
        XCTAssertTrue(csvColumns.exists)
        let problem = app.buttons["help.feedback.problem"]
        scrollToHittable(problem, app: app)
        problem.tap()
        let summary = app.descendants(matching: .any)["feedback.summary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        summary.tap()
        app.typeText("Support path check")
        let details = app.descendants(matching: .any)["feedback.details"]
        details.tap()
        app.typeText("No email address should be offered")
        XCTAssertTrue(app.buttons["feedback.keyboardDone"].waitForExistence(timeout: 5))
        app.buttons["feedback.keyboardDone"].tap()
        let preview = app.buttons["feedback.preview"]
        scrollToHittable(preview, app: app)
        preview.tap()
        XCTAssertTrue(app.buttons["feedback.copy"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["feedback.emailNotConfigured"].exists)
        XCTAssertFalse(app.buttons["feedback.email"].exists,
                       "no fake support address or dead mail button before D-10 is supplied")
        XCTAssertFalse(app.buttons["feedback.copyEmail"].exists)
        app.buttons["feedback.copy"].tap()
        let toast = app.staticTexts["root.toast"]
        XCTAssertTrue(toast.waitForExistence(timeout: 5))
        XCTAssertEqual(toast.label, "已复制反馈内容")
    }

    private func openAnalyticsCategoryStats(_ app: XCUIApplication) {
        let open = app.buttons["analytics.categoryStats.open"]
        XCTAssertTrue(open.waitForExistence(timeout: 10), "category statistics button should be visible")
        open.tap()
        XCTAssertTrue(app.navigationBars["分类统计"].waitForExistence(timeout: 10))
    }

    private func closeAnalyticsCategoryStats(_ app: XCUIApplication) {
        let close = app.buttons["analytics.categoryStats.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.tap()
        XCTAssertTrue(app.navigationBars["统计分析"].waitForExistence(timeout: 10))
    }

    /// Taps a shortcut directly when it is laid out in the horizontal row;
    /// otherwise opens the overflow menu and picks the same identifier there.
    private func chooseQuickSpan(_ rawValue: String, app: XCUIApplication) {
        let direct = app.buttons["timeRange.quick.\(rawValue)"]
        if direct.waitForExistence(timeout: 2) {
            direct.tap()
            return
        }
        let overflow = app.buttons["timeRange.quickMenu"]
        XCTAssertTrue(overflow.waitForExistence(timeout: 5), "span should be visible or in the overflow menu")
        overflow.tap()
        let option = app.buttons["timeRange.quick.\(rawValue)"]
        XCTAssertTrue(option.waitForExistence(timeout: 5), "overflow menu should contain \(rawValue)")
        option.tap()
    }
}

extension PersonalLedgerUITests {
    func testFormerProGatesAreFreeForEveryone() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))

        openTab("图表", app: app)
        XCTAssertTrue(app.navigationBars["统计分析"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["analytics.categoryStats.open"].waitForExistence(timeout: 10))

        openTab("我的", app: app)
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["manage.pro"].exists, "Pro sales row must be gone while no Pro benefit is approved")

        let customize = app.buttons["manage.metrics.customize"]
        scrollToHittable(customize, app: app)
        customize.tap()
        XCTAssertTrue(app.navigationBars["顶部统计"].waitForExistence(timeout: 10),
                      "Free users must reach the metrics editor")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))

        let dataLink = app.buttons["manage.data"]
        scrollToHittable(dataLink, app: app)
        dataLink.tap()
        XCTAssertTrue(app.navigationBars["数据管理"].waitForExistence(timeout: 10))
        let auto = app.buttons["data.autoBackup"]
        scrollToHittable(auto, app: app)
        auto.tap()
        XCTAssertTrue(app.navigationBars["自动备份"].waitForExistence(timeout: 10),
                      "Free users must reach automatic backup settings")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["数据管理"].waitForExistence(timeout: 10))
        let custom = app.buttons["data.customBackup"]
        scrollToHittable(custom, app: app)
        custom.tap()
        XCTAssertTrue(app.navigationBars["导出自定义备份"].waitForExistence(timeout: 10),
                      "Free users must reach scoped backup export")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["数据管理"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))

        let categories = app.buttons["manage.categories"]
        scrollToHittable(categories, app: app)
        categories.tap()
        XCTAssertTrue(app.navigationBars["分类管理"].waitForExistence(timeout: 10))
        app.buttons["categories.add"].tap()
        XCTAssertTrue(app.navigationBars["新建分类"].waitForExistence(timeout: 10))
        let choose = app.buttons["categoryEditor.icon.choosePhoto"]
        scrollToHittable(choose, app: app)
        choose.tap()
        XCTAssertTrue(app.navigationBars["照片"].waitForExistence(timeout: 10),
                      "Free users must reach the photo picker for category icons")
    }

    func testProPlanDoesNotOfferAnUnapprovedPurchase() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openTab("我的", app: app)
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["manage.pro"].exists)
        let about = app.buttons["manage.about"]
        scrollToHittable(about, app: app)
        about.tap()
        XCTAssertTrue(app.navigationBars["关于账页"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["现有功能全部免费"].exists)
        XCTAssertTrue(app.buttons["about.pro"].exists)
        app.buttons["about.pro"].tap()
        XCTAssertTrue(app.navigationBars["账页 Pro"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["pro.plan.unavailable"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["pro.purchase"].exists)
        XCTAssertFalse(app.buttons["pro.restore"].exists)
        XCTAssertFalse(app.buttons["购买 Pro"].exists)
    }
}

extension PersonalLedgerUITests {
    func testQuickEntryWithoutCategoryRecordsIntoSystemUncategorized() {
        let app = launch(seedDemo: false)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        openEntry(app)

        let categorySelector = app.buttons["quickEntry.category"]
        XCTAssertTrue(categorySelector.waitForExistence(timeout: 10))
        XCTAssertEqual(categorySelector.label, "选择分类；未选择时自动记入「待分类」")

        tapAmount("18.50", app: app)
        app.buttons["quickEntry.key.done"].tap()

        XCTAssertTrue(app.staticTexts["共 1 笔"].waitForExistence(timeout: 10))
        let row = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@ AND label CONTAINS %@",
                        "transaction.row.", "待分类", "18.50")
        ).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10),
                      "an amount saved without a category must appear under the system Uncategorized category")
        row.tap()
        XCTAssertTrue(app.navigationBars["账单详情"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["待分类"].waitForExistence(timeout: 5))
    }

    func testSuccessConfirmationsOnlyShowOnFirstCompletion() {
        let app = launch(seedDemo: false)
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))

        // First save: the restyled confirmation is visible.
        openEntry(app)
        chooseBreakfast(app)
        tapAmount("11", app: app)
        app.buttons["quickEntry.key.done"].tap()
        XCTAssertTrue(app.staticTexts["共 1 笔"].waitForExistence(timeout: 10))
        let toast = app.staticTexts["root.toast"]
        XCTAssertTrue(toast.waitForExistence(timeout: 5))
        XCTAssertTrue(toast.label.contains("已记录"))
        attach("rendered-toast-style")
        XCTAssertTrue(toast.waitForNonExistence(timeout: 8))

        // Second save of the same action type: no toast.
        openEntry(app)
        chooseBreakfast(app)
        tapAmount("12", app: app)
        app.buttons["quickEntry.key.done"].tap()
        XCTAssertTrue(app.staticTexts["共 2 笔"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertFalse(toast.exists, "a later successful save must stay silent")

        // First delete: toast again, because save and delete are separate keyed actions.
        let twelveRow = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
                        "transaction.row.", "12.00")
        ).firstMatch
        XCTAssertTrue(twelveRow.waitForExistence(timeout: 5))
        twelveRow.tap()
        XCTAssertTrue(app.navigationBars["账单详情"].waitForExistence(timeout: 10))
        let delete = app.buttons["detail.delete"]
        scrollToHittable(delete, app: app)
        delete.tap()
        XCTAssertTrue(app.alerts["删除这笔账单？"].waitForExistence(timeout: 5))
        app.alerts.buttons["删除"].tap()
        XCTAssertTrue(app.staticTexts["共 1 笔"].waitForExistence(timeout: 10))
        XCTAssertTrue(toast.waitForExistence(timeout: 5))
        XCTAssertEqual(toast.label, "已删除账单")
        XCTAssertTrue(toast.waitForNonExistence(timeout: 8))

        // Second delete: silent.
        let elevenRow = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
                        "transaction.row.", "11.00")
        ).firstMatch
        XCTAssertTrue(elevenRow.waitForExistence(timeout: 5))
        elevenRow.tap()
        XCTAssertTrue(app.navigationBars["账单详情"].waitForExistence(timeout: 10))
        let deleteAgain = app.buttons["detail.delete"]
        scrollToHittable(deleteAgain, app: app)
        deleteAgain.tap()
        XCTAssertTrue(app.alerts["删除这笔账单？"].waitForExistence(timeout: 5))
        app.alerts.buttons["删除"].tap()
        XCTAssertTrue(app.staticTexts["共 0 笔"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertFalse(toast.exists, "a later successful delete must stay silent")
    }
}
