import XCTest

/// P3.6 entry-flow interaction tests. These use the real entry screen and
/// custom keypad, not snapshots or injected transactions. At accessibility
/// sizes the page is allowed to scroll; every action is scrolled into the
/// visible band above the floating tab bar before it is tapped.
final class P36LargeTextEntryUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private struct LanguageCase {
        let tag: String
        let appleLanguage: String
        let appleLocale: String
        let income: String
        let expense: String
        let salary: String
        let breakfast: String
        let done: String
    }

    private let simplified = LanguageCase(
        tag: "zh-Hans", appleLanguage: "zh-Hans", appleLocale: "zh_CN",
        income: "收入", expense: "支出", salary: "工资", breakfast: "早餐", done: "完成")
    private let traditional = LanguageCase(
        tag: "zh-Hant", appleLanguage: "zh-Hant", appleLocale: "zh_TW",
        income: "收入", expense: "支出", salary: "薪資", breakfast: "早餐", done: "完成")
    private let english = LanguageCase(
        tag: "en", appleLanguage: "en", appleLocale: "en_US",
        income: "Income", expense: "Expense", salary: "Salary", breakfast: "Breakfast", done: "Done")

    func testEntryFlowWorksInSimplifiedChineseAtAllDynamicTypeSizes() {
        exerciseAllSizes(simplified)
    }

    func testEntryFlowWorksInTraditionalChineseAtAllDynamicTypeSizes() {
        exerciseAllSizes(traditional)
    }

    func testEntryFlowWorksInEnglishAtAllDynamicTypeSizes() {
        exerciseAllSizes(english)
    }

    private func exerciseAllSizes(_ language: LanguageCase) {
        let sizes = [nil, "UICTContentSizeCategoryAccessibilityXL", "UICTContentSizeCategoryAccessibilityXXXL"]
        for size in sizes {
            runEntryFlow(language, contentSizeCategory: size)
        }
    }

    private func runEntryFlow(_ language: LanguageCase, contentSizeCategory: String?) {
        let suffix = contentSizeCategory.map { $0.replacingOccurrences(of: "UICTContentSizeCategory", with: "") }
            ?? "Standard"
        let app = launch(language, contentSizeCategory: contentSizeCategory)
        defer { app.terminate() }

        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20),
                      "\(language.tag) \(suffix): home did not load")
        tab(app, 2)
        let income = app.buttons["quickEntry.type.income"]
        let expense = app.buttons["quickEntry.type.expense"]
        XCTAssertTrue(income.waitForExistence(timeout: 12))
        XCTAssertEqual(income.label, language.income)
        XCTAssertEqual(expense.label, language.expense)

        // Selecting either direction must work; the final state is income.
        income.tap(); waitForSelected(income)
        expense.tap(); waitForSelected(expense)
        income.tap(); waitForSelected(income)

        // Back returns to the originating tab, and a new entry starts clean.
        let back = app.buttons["quickEntry.back"]
        XCTAssertTrue(back.isHittable)
        back.tap()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 15),
                      "\(language.tag) \(suffix): back did not return to the ledger")
        tab(app, 2)
        XCTAssertTrue(income.waitForExistence(timeout: 12))
        waitForAmount(app, suffix: "0", context: "\(language.tag) \(suffix) after returning")
        income.tap(); waitForSelected(income)

        // Choose a concrete income category from the picker.
        app.buttons["quickEntry.category"].tap()
        let close = app.buttons["quickEntry.category.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 12))
        let salary = app.buttons["quickEntry.category.cat-income-salary"]
        bringIntoView(salary, app: app, context: "\(language.tag) \(suffix): income category")
        salary.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 10))
        let categoryButton = app.buttons["quickEntry.category"]
        XCTAssertTrue(categoryButton.label.contains(language.salary),
                      "\(language.tag) \(suffix): category label was \(categoryButton.label)")

        // Type, delete, clear, then enter the amount to save.
        let key1 = app.buttons["quickEntry.key.1"]
        bringIntoView(key1, app: app, context: "\(language.tag) \(suffix): keypad")
        key1.tap()
        app.buttons["quickEntry.key.2"].tap()
        app.buttons["quickEntry.key.3"].tap()
        waitForAmount(app, suffix: "123", context: "\(language.tag) \(suffix): typed amount")
        let deleteKey = app.buttons["quickEntry.key.delete"]
        bringIntoView(deleteKey, app: app, context: "\(language.tag) \(suffix): delete key")
        deleteKey.tap()
        waitForAmount(app, suffix: "12", context: "\(language.tag) \(suffix): after delete")
        let clear = app.buttons["quickEntry.key.clear"]
        bringIntoView(clear, app: app, context: "\(language.tag) \(suffix): clear")
        clear.tap()
        waitForAmount(app, suffix: "0", context: "\(language.tag) \(suffix): after clear")

        bringIntoView(key1, app: app, context: "\(language.tag) \(suffix): keypad after clear")
        key1.tap()
        app.buttons["quickEntry.key.6"].tap()
        app.buttons["quickEntry.key.8"].tap()
        waitForAmount(app, suffix: "168", context: "\(language.tag) \(suffix): final amount")

        let done = app.buttons["quickEntry.key.done"]
        bringIntoView(done, app: app, context: "\(language.tag) \(suffix): done")
        XCTAssertEqual(done.label, language.done)
        assertBottomKeypadRowIsAboveTabBar(app, context: "\(language.tag) \(suffix)")
        attach("p36-entry-\(language.tag)-\(suffix)-ready")
        done.tap()

        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20),
                      "\(language.tag) \(suffix): saving did not return to the ledger")
        let incomeRow = waitForRow(app, contains: [language.salary, language.income, "168.00"],
                                   context: "\(language.tag) \(suffix): saved income")
        XCTAssertTrue(incomeRow.label.contains(language.salary))
        attach("p36-entry-\(language.tag)-\(suffix)-income-saved")

        // A second transaction proves expense direction and a fresh entry state.
        tab(app, 2)
        let expenseAgain = app.buttons["quickEntry.type.expense"]
        XCTAssertTrue(expenseAgain.waitForExistence(timeout: 12))
        expenseAgain.tap(); waitForSelected(expenseAgain)
        app.buttons["quickEntry.category"].tap()
        XCTAssertTrue(close.waitForExistence(timeout: 12))
        let dining = app.buttons["quickEntry.category.cat-expense-dining"]
        bringIntoView(dining, app: app, context: "\(language.tag) \(suffix): Dining root category")
        dining.tap()
        let breakfast = app.buttons["quickEntry.category.cat-expense-breakfast"]
        XCTAssertTrue(breakfast.waitForExistence(timeout: 8))
        bringIntoView(breakfast, app: app, context: "\(language.tag) \(suffix): breakfast subcategory")
        breakfast.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["quickEntry.category"].label.contains(language.breakfast))

        bringIntoView(app.buttons["quickEntry.key.4"], app: app,
                      context: "\(language.tag) \(suffix): expense keypad")
        app.buttons["quickEntry.key.4"].tap()
        app.buttons["quickEntry.key.2"].tap()
        let doneAgain = app.buttons["quickEntry.key.done"]
        bringIntoView(doneAgain, app: app, context: "\(language.tag) \(suffix): expense done")
        assertBottomKeypadRowIsAboveTabBar(app, context: "\(language.tag) \(suffix): expense")
        doneAgain.tap()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        _ = waitForRow(app, contains: [language.breakfast, language.expense, "42.00"],
                       context: "\(language.tag) \(suffix): saved expense")
        attach("p36-entry-\(language.tag)-\(suffix)-expense-saved")

        // Re-enter once more: the reset form is empty and the back action works.
        tab(app, 2)
        XCTAssertTrue(app.buttons["quickEntry.type.expense"].waitForExistence(timeout: 12))
        waitForAmount(app, suffix: "0", context: "\(language.tag) \(suffix): fresh form after save")
        XCTAssertTrue(app.buttons["quickEntry.back"].isHittable)
        app.buttons["quickEntry.back"].tap()
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 15))
    }

    private func launch(_ language: LanguageCase, contentSizeCategory: String?) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = [
            "-uiTesting", "YES", "-resetStore", "YES", "-seedEmpty", "YES",
            "-AppleLanguages", "(\(language.appleLanguage))",
            "-AppleLocale", language.appleLocale
        ]
        if let contentSizeCategory {
            arguments += ["-UIPreferredContentSizeCategoryName", contentSizeCategory]
        }
        app.launchArguments = arguments
        app.launch()
        return app
    }

    private func tab(_ app: XCUIApplication, _ index: Int) {
        let buttons = app.tabBars.buttons
        XCTAssertGreaterThan(buttons.count, index)
        let button = buttons.element(boundBy: index)
        XCTAssertTrue(button.waitForExistence(timeout: 8))
        XCTAssertTrue(button.isHittable)
        button.tap()
    }

    private func waitForSelected(_ element: XCUIElement, timeout: TimeInterval = 5) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "selected == true"), object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: timeout), .completed,
                       "\(element.identifier) was not selected")
    }

    private func waitForAmount(_ app: XCUIApplication, suffix: String, context: String) {
        let amount = app.staticTexts["quickEntry.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5), "\(context): amount element missing")
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label ENDSWITH %@", suffix), object: amount)
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: 5), .completed,
                       "\(context): amount label was \(amount.label), expected suffix \(suffix)")
    }

    private func waitForRow(_ app: XCUIApplication, contains parts: [String],
                            context: String) -> XCUIElement {
        let predicate = NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@ AND label CONTAINS %@",
                                    parts[0], parts[1], parts[2])
        let row = app.descendants(matching: .any).matching(predicate).firstMatch
        if row.waitForExistence(timeout: 5) { return row }
        // At AccessibilityXXXL the summary can fill the screen and the List
        // row is not instantiated until it scrolls into the lazy viewport.
        for _ in 0..<18 where !row.exists {
            app.swipeUp()
        }
        XCTAssertTrue(row.waitForExistence(timeout: 5),
                      "\(context): no saved row with \(parts). Rows: \(app.staticTexts.allElementsBoundByIndex.map(\.label))")
        return row
    }

    /// Scrolls inside whichever scroll container is showing until the element
    /// is fully above the floating tab bar. This is deliberately stronger
    /// than `isHittable`: a keypad key tucked under the glass bar must fail.
    private func bringIntoView(_ element: XCUIElement, app: XCUIApplication, context: String) {
        let tabBar = app.tabBars.firstMatch
        var attempts = 0
        while attempts < 30 {
            let bottom = tabBar.exists ? tabBar.frame.minY - 6 : app.frame.maxY - 68
            if element.exists && element.isHittable {
                let frame = element.frame
                if frame.maxY <= bottom && frame.minY >= -1 { return }
                if frame.maxY > bottom { app.swipeUp() } else { app.swipeDown() }
            } else if element.exists {
                if element.frame.midY < app.frame.midY { app.swipeDown() } else { app.swipeUp() }
            } else {
                app.swipeUp()
            }
            attempts += 1
        }
        let bottom = tabBar.exists ? tabBar.frame.minY - 6 : app.frame.maxY - 68
        XCTAssertTrue(element.exists && element.isHittable,
                      "\(context): \(element.identifier) should be reachable by scrolling")
        XCTAssertLessThanOrEqual(element.frame.maxY, bottom,
                                 "\(context): \(element.identifier) is under the tab bar (frame \(element.frame), bar minY \(tabBar.frame.minY))")
    }

    private func assertBottomKeypadRowIsAboveTabBar(_ app: XCUIApplication, context: String) {
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.exists, "\(context): tab bar must remain present during entry")
        let bottom = tabBar.frame.minY - 4
        for id in ["quickEntry.key.dot", "quickEntry.key.0", "quickEntry.key.delete", "quickEntry.key.done"] {
            let key = app.buttons[id]
            XCTAssertTrue(key.exists && key.isHittable,
                          "\(context): \(id) is not hittable on the bottom keypad row")
            XCTAssertLessThanOrEqual(key.frame.maxY, bottom,
                                     "\(context): \(id) is covered by the bottom tab bar")
        }
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

final class P36CategoryEditorUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testEnglishPresetEditorShowsDiningAndColorOnlySaveDoesNotPersistTranslation() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-uiTesting", "YES", "-resetStore", "YES", "-seedDemo", "YES",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["home.monthPicker"].waitForExistence(timeout: 20))
        let buttons = app.tabBars.buttons
        XCTAssertGreaterThan(buttons.count, 3)
        buttons.element(boundBy: 3).tap()

        let categories = app.buttons["manage.categories"]
        XCTAssertTrue(categories.waitForExistence(timeout: 15))
        scrollToHittable(categories, app: app)
        categories.tap()
        XCTAssertTrue(app.buttons["categories.add"].waitForExistence(timeout: 12))

        let diningRow = app.buttons["categories.row.cat-expense-dining"]
        XCTAssertTrue(diningRow.waitForExistence(timeout: 12))
        scrollToHittable(diningRow, app: app)
        diningRow.tap()
        let name = app.textFields["categoryEditor.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 12))
        XCTAssertEqual(name.value as? String, "Dining",
                       "the editor must use the same localized preset name as the category list")

        // Change only the color. The unchanged localized text must not be
        // written back as a custom name.
        let color = app.buttons["categoryEditor.color.#B46A7A"]
        scrollToHittable(color, app: app)
        color.tap()
        app.buttons["categoryEditor.save"].tap()
        XCTAssertTrue(app.buttons["categories.add"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "Dining")).firstMatch.waitForExistence(timeout: 8),
            "the list should keep showing the localized preset after an icon/color-only save")

        let diningRowAgain = app.buttons["categories.row.cat-expense-dining"]
        scrollToHittable(diningRowAgain, app: app)
        diningRowAgain.tap()
        XCTAssertTrue(name.waitForExistence(timeout: 12))
        XCTAssertEqual(name.value as? String, "Dining")
    }

    private func scrollToHittable(_ element: XCUIElement, app: XCUIApplication) {
        var count = 0
        while !(element.exists && element.isHittable) && count < 16 {
            app.swipeUp()
            count += 1
        }
        XCTAssertTrue(element.exists && element.isHittable,
                      "\(element.identifier) should be reachable by scrolling")
    }
}
