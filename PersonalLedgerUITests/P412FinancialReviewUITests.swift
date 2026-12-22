import XCTest

/// P4.1.2 formal monthly review UI tests. They launch the real app against the
/// DEBUG-only deterministic `reviewScenario` ledgers (never the user ledger)
/// and assert real values, periods, selection state and visibility through
/// accessibility identifiers.
final class P412FinancialReviewUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Launch / navigation helpers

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

    private func openReviewFromManage(_ app: XCUIApplication) {
        tab(app, 3)
        let entry = app.buttons["manage.financialReview"]
        XCTAssertTrue(entry.waitForExistence(timeout: 20))
        scrollToHittable(entry, app: app)
        entry.tap()
        XCTAssertTrue(app.buttons["review.monthTitle"].waitForExistence(timeout: 20))
    }

    private func goBack(_ app: XCUIApplication) {
        let button = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
        Thread.sleep(forTimeInterval: 0.5)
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

    private func waitForLabelContains(_ element: XCUIElement, _ text: String,
                                      timeout: TimeInterval = 12) {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: timeout), .completed,
                       "Expected label containing \(text), actual \(element.label)")
    }

    private func waitForLabelEquals(_ element: XCUIElement, _ text: String,
                                    timeout: TimeInterval = 12) {
        let predicate = NSPredicate(format: "label == %@", text)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: timeout), .completed,
                       "Expected label \(text), actual \(element.label)")
    }

    private func amountDigits(_ text: String) -> Int64? {
        let pattern = "([0-9][0-9,]*\\.[0-9]{2})"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        let cleaned = text[range].replacingOccurrences(of: ",", with: "")
        let parts = cleaned.split(separator: ".")
        guard parts.count == 2, let whole = Int64(parts[0]), let fraction = Int64(parts[1]) else {
            return nil
        }
        return whole * 100 + fraction
    }

    private func replaceAmountField(_ field: XCUIElement, app: XCUIApplication, with text: String) {
        // A centered decimal field may put a single tap's caret in the middle
        // of the digits. Double-tap selects the amount token so typing replaces
        // the whole previous value.
        field.doubleTap()
        field.typeText(text)
        let typedValue = (field.value as? String) ?? ""
        XCTAssertTrue(typedValue.contains(text.replacingOccurrences(of: ",", with: "")),
                      "Amount field should contain the new value, got \(typedValue)")
    }

    private func formatAmount(_ minor: Int64) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 0
        formatter.usesGroupingSeparator = true
        let whole = minor / 100
        let fraction = minor % 100
        let grouped = formatter.string(from: NSNumber(value: whole)) ?? "\(whole)"
        return "\(grouped).\(String(format: "%02d", fraction))"
    }

    // MARK: - 9.1 / 9.2 basic operation and deterministic numbers

    func testStatsEntryDefaultMonthAndPeriodNavigation() {
        let app = launch()
        openReviewFromStats(app)

        waitForLabelContains(app.buttons["review.monthTitle"], "2026年11月")
        XCTAssertEqual(any("review.insight.headline", in: app).label,
                       "与10月相比，11月支出增加 ¥230.00")
        let summaryText = any("review.insight.summary", in: app).label
        XCTAssertTrue(summaryText.contains("增长主要来自：购物 +¥540.00"), summaryText)
        XCTAssertTrue(summaryText.contains("部分变化被抵消：餐饮 −¥320.00"), summaryText)
        XCTAssertTrue(summaryText.contains("其余分类合计 +¥10.00"), summaryText)
        let incomeCell = any("review.summary.income", in: app)
        scrollToHittable(incomeCell, app: app)
        XCTAssertEqual(incomeCell.label, "收入，¥20,500.00")
        XCTAssertEqual(any("review.summary.expense", in: app).label, "支出，−¥8,400.00")
        XCTAssertEqual(any("review.summary.net", in: app).label, "账面结余，¥12,100.00")
        let countsCell = any("review.summary.counts", in: app)
        scrollToHittable(countsCell, app: app)
        XCTAssertTrue(countsCell.label.contains("共 51 笔支出 · 记录覆盖 20 天"))

        // Expand the calculation basis and check the exact previous/current facts.
        let evidenceToggle = app.buttons["review.main.evidenceToggle"]
        scrollToHittable(evidenceToggle, app: app)
        evidenceToggle.tap()
        let basis = any("review.basis.total", in: app)
        XCTAssertTrue(basis.waitForExistence(timeout: 10))
        XCTAssertTrue(basis.label.contains("上期 ¥8,170.00 → 本期 ¥8,400.00"), basis.label)
        XCTAssertTrue(basis.label.contains("变化 +¥230.00"), basis.label)
        XCTAssertTrue(basis.label.contains("+2.8%"), basis.label)
        XCTAssertEqual(any("review.basis.otherNet", in: app).label, "其他分类净变化 +¥10.00")
        // The count grid is a LazyVGrid, so scroll it into the accessibility
        // tree before asserting its values.
        let includedCount = any("review.basis.includedCount", in: app)
        scrollToHittable(includedCount, app: app)
        XCTAssertTrue(includedCount.label.contains("52"))
        XCTAssertTrue(any("review.basis.expenseCount", in: app).label.contains("51"))
        XCTAssertTrue(any("review.basis.allCount", in: app).label.contains("52"))
        let helpButton = app.buttons["review.help.statistics"]
        scrollToHittable(helpButton, app: app)
        XCTAssertTrue(helpButton.exists)

        // Category change rows and their current billing facts.
        let shoppingSource = app.buttons["review.source.bills.cat-expense-shopping"]
        scrollToHittable(shoppingSource, app: app)
        XCTAssertTrue(shoppingSource.exists)

        // Month navigation: previous → October, next → November.
        scrollToTop(app)
        app.buttons["review.previousMonth"].tap()
        waitForLabelContains(app.buttons["review.monthTitle"], "2026年10月")
        waitForLabelContains(any("review.summary.counts", in: app), "共 49 笔支出 · 记录覆盖 21 天")
        scrollToTop(app)
        app.buttons["review.nextMonth"].tap()
        waitForLabelContains(app.buttons["review.monthTitle"], "2026年11月")

        // Month picker: cross year to January 2025, then jump back to the current month.
        app.buttons["review.monthTitle"].tap()
        XCTAssertTrue(app.buttons["review.monthPicker.prevYear"].waitForExistence(timeout: 10))
        app.buttons["review.monthPicker.prevYear"].tap()
        XCTAssertTrue(app.staticTexts["2025年"].waitForExistence(timeout: 5))
        app.buttons["review.monthPicker.month.1"].tap()
        waitForLabelContains(app.buttons["review.monthTitle"], "2025年1月")
        XCTAssertTrue(app.buttons["review.currentMonth"].waitForExistence(timeout: 10))
        app.buttons["review.currentMonth"].tap()
        waitForLabelContains(app.buttons["review.monthTitle"], "2026年12月")

        // Current month is cut off at the fixed as-of day, never compared, and cannot advance.
        XCTAssertTrue(any("review.incompleteNotice", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(any("review.insight.unavailable", in: app).label.contains("本月尚未结束"))
        XCTAssertFalse(app.buttons["review.nextMonth"].isEnabled)
        waitForLabelContains(any("review.summary.counts", in: app), "共 28 笔支出 · 记录覆盖 14 天")

        // Returning from review must land on the statistics page that opened it.
        goBack(app)
        XCTAssertTrue(app.buttons["analytics.financialReview"].waitForExistence(timeout: 10))
    }

    func testManageEntryRelatedBillsSwitchAndReturnState() {
        let app = launch()
        openReviewFromManage(app)
        waitForLabelContains(app.buttons["review.monthTitle"], "2026年11月")

        let evidenceToggle = app.buttons["review.main.evidenceToggle"]
        scrollToHittable(evidenceToggle, app: app)
        evidenceToggle.tap()
        XCTAssertTrue(any("review.basis.title", in: app).waitForExistence(timeout: 10))

        let shoppingSource = app.buttons["review.source.bills.cat-expense-shopping"]
        scrollToHittable(shoppingSource, app: app)
        shoppingSource.tap()

        XCTAssertTrue(any("review.bills.categoryName", in: app).waitForExistence(timeout: 15))
        XCTAssertEqual(any("review.bills.categoryName", in: app).label, "购物")
        waitForLabelContains(any("review.bills.totalAmount", in: app), "1,350.00")
        waitForLabelContains(any("review.bills.totalCount", in: app), "13 笔")

        // Current → previous switching uses the report queries (13/1,350 vs 8/810).
        app.buttons["review.bills.tab.1"].tap()
        waitForLabelContains(any("review.bills.totalAmount", in: app), "810.00")
        waitForLabelContains(any("review.bills.totalCount", in: app), "8 笔")

        goBack(app)
        waitForLabelContains(app.buttons["review.monthTitle"], "2026年11月")
        XCTAssertTrue(any("review.basis.title", in: app).exists,
                      "returning from related bills keeps the expanded basis state")
        XCTAssertTrue(any("review.source.bills.cat-expense-shopping", in: app).exists,
                      "the review stays at the source location")

        goBack(app)
        XCTAssertTrue(app.buttons["manage.financialReview"].waitForExistence(timeout: 10),
                      "the review returns to 我的 when opened from there")
    }

    func testStreakFourMonthsAndRelatedMonthSwitching() {
        let app = launch()
        openReviewFromStats(app)

        let headline = any("review.streak.headline", in: app)
        scrollToHittable(headline, app: app)
        XCTAssertEqual(headline.label, "交通支出连续 3 次环比下降")

        let august = any("review.streak.month.0", in: app)
        scrollToHittable(august, app: app)
        XCTAssertTrue(august.label.contains("¥820.00"), august.label)
        XCTAssertTrue(august.label.contains("8 笔"), august.label)
        XCTAssertTrue(august.label.contains("2026年8月"), august.label)

        august.tap()
        XCTAssertTrue(any("review.bills.totalAmount", in: app).waitForExistence(timeout: 15))
        waitForLabelContains(any("review.bills.totalAmount", in: app), "820.00")
        waitForLabelContains(any("review.bills.totalCount", in: app), "8 笔")
        XCTAssertTrue(app.buttons["review.bills.tab.0"].exists)
        XCTAssertTrue(app.buttons["review.bills.tab.3"].exists)

        app.buttons["review.bills.tab.3"].tap()
        waitForLabelContains(any("review.bills.totalAmount", in: app), "610.00")
        waitForLabelContains(any("review.bills.totalCount", in: app), "6 笔")

        goBack(app)
        XCTAssertTrue(any("review.streak.headline", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(any("review.streak.headline", in: app).label.contains("3 次环比下降"))
    }

    // MARK: - 9.3 privacy

    func testAmountHidingCoversEvidenceBillsStreakAndAccessibility() {
        let app = launch()
        openReviewFromStats(app)

        XCTAssertTrue(any("review.insight.headline", in: app).label.contains("¥230.00"))
        app.buttons["review.privacy.toggle"].tap()
        XCTAssertTrue(any("review.privacy.banner", in: app).waitForExistence(timeout: 10))
        let hiddenHeadline = any("review.insight.headline", in: app)
        waitForLabelContains(hiddenHeadline, "••••")
        XCTAssertFalse(hiddenHeadline.label.contains("230"), hiddenHeadline.label)
        let hiddenIncome = any("review.summary.income", in: app)
        scrollToHittable(hiddenIncome, app: app)
        XCTAssertEqual(hiddenIncome.label, "收入，金额已隐藏")
        XCTAssertEqual(any("review.summary.expense", in: app).label, "支出，金额已隐藏")
        XCTAssertEqual(any("review.summary.net", in: app).label, "账面结余，金额已隐藏")
        XCTAssertFalse(any("review.summary.expense", in: app).label.contains("8,400"))

        let evidenceToggle = app.buttons["review.main.evidenceToggle"]
        scrollToHittable(evidenceToggle, app: app)
        evidenceToggle.tap()
        let basis = any("review.basis.total", in: app)
        XCTAssertTrue(basis.waitForExistence(timeout: 10))
        XCTAssertTrue(basis.label.contains("••••"), basis.label)
        XCTAssertFalse(basis.label.contains("8,170"), basis.label)
        XCTAssertFalse(basis.label.contains("230"), basis.label)

        // Streak data and its month rows are hidden too.
        let streakHeadline = any("review.streak.headline", in: app)
        scrollToHittable(streakHeadline, app: app)
        let august = any("review.streak.month.0", in: app)
        scrollToHittable(august, app: app)
        XCTAssertTrue(august.label.contains("金额已隐藏"), august.label)
        XCTAssertFalse(august.label.contains("820"), august.label)
        august.tap()

        XCTAssertTrue(any("review.bills.totalAmount", in: app).waitForExistence(timeout: 15))
        XCTAssertEqual(any("review.bills.totalAmount", in: app).label, "••••")
        XCTAssertFalse(any("review.bills.totalCount", in: app).label.contains("¥"))
        XCTAssertTrue(any("review.bills.totalCount", in: app).label.contains("8"))

        let rows = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "review.bills.row.")
        )
        let firstRow = rows.firstMatch
        XCTAssertTrue(firstRow.waitForExistence(timeout: 10))
        XCTAssertTrue(firstRow.label.contains("金额已隐藏"), firstRow.label)
        XCTAssertFalse(firstRow.label.contains("¥"), firstRow.label)

        // Entering the shared detail page from hidden mode requires an explicit
        // confirmation and then switches the session to visible (no silent reveal).
        firstRow.tap()
        XCTAssertTrue(app.alerts["显示账单金额？"].waitForExistence(timeout: 10))
        app.alerts.buttons["取消"].tap()
        XCTAssertTrue(any("review.bills.totalAmount", in: app).waitForExistence(timeout: 5))
        XCTAssertEqual(any("review.bills.totalAmount", in: app).label, "••••")
        firstRow.tap()
        XCTAssertTrue(app.alerts["显示账单金额？"].waitForExistence(timeout: 10))
        app.alerts.buttons["继续查看"].tap()
        XCTAssertTrue(app.navigationBars["账单详情"].waitForExistence(timeout: 15))

        goBack(app)
        XCTAssertTrue(any("review.bills.totalAmount", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(any("review.bills.totalAmount", in: app).label.contains("820.00"))
        goBack(app)
        XCTAssertTrue(any("review.insight.headline", in: app).waitForExistence(timeout: 10))
        waitForLabelContains(any("review.insight.headline", in: app), "¥230.00")
    }

    // MARK: - 9.4 data changes through the real UI

    func testEditAmountDeleteAndCategoryChangeRefreshReview() {
        let app = launch()
        openReviewFromStats(app)
        let shoppingSource = app.buttons["review.source.bills.cat-expense-shopping"]
        scrollToHittable(shoppingSource, app: app)
        shoppingSource.tap()
        XCTAssertTrue(any("review.bills.totalAmount", in: app).waitForExistence(timeout: 15))
        waitForLabelContains(any("review.bills.totalAmount", in: app), "1,350.00")
        waitForLabelContains(any("review.bills.totalCount", in: app), "13 笔")

        // 1) Edit amount: first row → detail → edit → save.
        let rows = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "review.bills.row.")
        )
        let firstRow = rows.firstMatch
        XCTAssertTrue(firstRow.waitForExistence(timeout: 10))
        let oldAmount = amountDigits(firstRow.label) ?? 0
        XCTAssertGreaterThan(oldAmount, 0, "row label must expose its visible amount: \(firstRow.label)")
        firstRow.tap()
        XCTAssertTrue(app.navigationBars["账单详情"].waitForExistence(timeout: 10))
        app.buttons["detail.edit"].tap()
        XCTAssertTrue(app.navigationBars["编辑账单"].waitForExistence(timeout: 10))
        let amount = app.textFields["entry.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 10))
        let newAmount = oldAmount + 10_000
        replaceAmountField(amount, app: app,
                           with: formatAmount(newAmount).replacingOccurrences(of: ",", with: ""))
        app.buttons["entry.save"].tap()
        XCTAssertTrue(app.navigationBars["账单详情"].waitForExistence(timeout: 15))
        goBack(app)
        waitForLabelContains(any("review.bills.totalAmount", in: app), "1,450.00")
        goBack(app)
        waitForLabelContains(app.buttons["review.monthTitle"], "2026年11月")
        waitForLabelContains(any("review.insight.headline", in: app), "¥330.00")

        // 2) Delete the same edited bill: bills → detail → delete.
        let shoppingSourceAgain = app.buttons["review.source.bills.cat-expense-shopping"]
        scrollToHittable(shoppingSourceAgain, app: app)
        shoppingSourceAgain.tap()
        XCTAssertTrue(any("review.bills.totalAmount", in: app).waitForExistence(timeout: 15))
        waitForLabelContains(any("review.bills.totalAmount", in: app), "1,450.00")
        let rowsAfterEdit = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "review.bills.row.")
        )
        let rowToDelete = rowsAfterEdit.firstMatch
        XCTAssertTrue(rowToDelete.waitForExistence(timeout: 10))
        rowToDelete.tap()
        XCTAssertTrue(app.navigationBars["账单详情"].waitForExistence(timeout: 10))
        app.buttons["detail.delete"].tap()
        XCTAssertTrue(app.alerts["删除这笔账单？"].waitForExistence(timeout: 10))
        app.alerts.buttons["删除"].tap()
        XCTAssertTrue(any("review.bills.totalAmount", in: app).waitForExistence(timeout: 15))
        waitForLabelContains(any("review.bills.totalCount", in: app), "12 笔")
        let remainingTotalText = any("review.bills.totalAmount", in: app).label
        let remainingTotal = amountDigits(remainingTotalText) ?? -1
        XCTAssertGreaterThan(remainingTotal, 0)

        // 3) Change the category of one remaining shopping bill to 午餐.
        let rowsForCategory = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "review.bills.row.")
        )
        let rowForCategory = rowsForCategory.firstMatch
        XCTAssertTrue(rowForCategory.waitForExistence(timeout: 10))
        let movedAmount = amountDigits(rowForCategory.label) ?? 0
        rowForCategory.tap()
        XCTAssertTrue(app.navigationBars["账单详情"].waitForExistence(timeout: 10))
        app.buttons["detail.edit"].tap()
        XCTAssertTrue(app.navigationBars["编辑账单"].waitForExistence(timeout: 10))
        let lunch = app.buttons["entry.category.cat-expense-lunch"]
        scrollToHittable(lunch, app: app)
        lunch.tap()
        app.buttons["entry.save"].tap()
        XCTAssertTrue(app.navigationBars["账单详情"].waitForExistence(timeout: 15))
        goBack(app)
        XCTAssertTrue(any("review.bills.totalAmount", in: app).waitForExistence(timeout: 15))
        waitForLabelContains(any("review.bills.totalCount", in: app), "11 笔")
        let expectedAfterCategory = remainingTotal - movedAmount
        waitForLabelContains(any("review.bills.totalAmount", in: app), formatAmount(expectedAfterCategory))

        // The review report itself must pick up all three mutations:
        // 8,400 + 100 (edit) − 190 (delete) = 8,310; moving one bill to 午餐
        // leaves the November total and count unchanged.
        goBack(app)
        waitForLabelContains(app.buttons["review.monthTitle"], "2026年11月")
        waitForLabelContains(any("review.insight.headline", in: app), "¥140.00")
        let expenseLabel = any("review.summary.expense", in: app).label
        XCTAssertTrue(expenseLabel.contains("8,310.00"), "expense should reflect the mutations: \(expenseLabel)")
        XCTAssertTrue(any("review.summary.counts", in: app).label.contains("共 50 笔支出"))
    }

    // MARK: - 9.5 boundary states

    func testEmptyAndSingleAndUnconvertedStates() {
        var app = launch(scenario: "empty")
        openReviewFromStats(app)
        XCTAssertTrue(app.staticTexts["还没有账单"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["review.empty.viewCurrentMonth"].exists)
        app.terminate()

        app = launch(scenario: "sparse")
        openReviewFromStats(app)
        waitForLabelContains(app.buttons["review.monthTitle"], "2026年11月")
        XCTAssertTrue(app.staticTexts["2026年11月 还没有账单"].waitForExistence(timeout: 15))
        app.buttons["review.noRecords.viewCurrentMonth"].tap()
        waitForLabelContains(app.buttons["review.monthTitle"], "2026年12月")
        XCTAssertTrue(any("review.incompleteNotice", in: app).waitForExistence(timeout: 10))
        waitForLabelContains(any("review.summary.counts", in: app), "共 1 笔支出 · 记录覆盖 1 天")
        XCTAssertTrue(any("review.summary.expense", in: app).label.contains("68.00"))
        app.terminate()

        app = launch(scenario: "unconvertedOnly")
        openReviewFromStats(app)
        XCTAssertTrue(app.staticTexts["账单均未完成货币换算"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["USD"].exists)
        XCTAssertFalse(any("review.summary", in: app).exists,
                       "all-unconverted month must not pretend to have zero eligible totals")
        app.terminate()

        app = launch(scenario: "unconverted")
        openReviewFromStats(app)
        waitForLabelContains(any("review.summary.expense", in: app), "−¥8,400.00")
        XCTAssertTrue(app.staticTexts["未换算账单"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["USD"].exists)
        app.terminate()

        app = launch(scenario: "previousUnconvertedOnly")
        openReviewFromStats(app)
        XCTAssertTrue(any("review.insight.unavailable", in: app).waitForExistence(timeout: 15))
        XCTAssertTrue(any("review.insight.unavailable", in: app).label.contains("上个月账单均未完成货币换算"))
        XCTAssertTrue(app.staticTexts["上个月的未换算账单"].waitForExistence(timeout: 10))
        app.terminate()

        app = launch(scenario: "currencyMismatch")
        tab(app, 1)
        let mismatchEntry = app.buttons["analytics.financialReview"]
        XCTAssertTrue(mismatchEntry.waitForExistence(timeout: 20))
        scrollToHittable(mismatchEntry, app: app)
        mismatchEntry.tap()
        XCTAssertTrue(app.staticTexts["基准币种数据不一致"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["review.error.retry"].exists)
        XCTAssertTrue(app.buttons["review.error.back"].exists)
        app.buttons["review.error.retry"].tap()
        XCTAssertTrue(app.staticTexts["基准币种数据不一致"].waitForExistence(timeout: 15))
        app.terminate()
    }
}
