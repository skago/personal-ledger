import XCTest
@testable import PersonalLedger

/// P4.1.3-A2: injectable clock and automatic date rollover boundaries.
final class P413ReviewClockTests: XCTestCase {
    override func setUp() {
        super.setUp()
        UserDefaults.standard.removeObject(forKey: "uiTestReviewToday")
    }

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: "uiTestReviewToday")
        super.tearDown()
    }

    private func date(_ value: String) -> DateOnly {
        guard let date = DateOnly(string: value) else { fatalError("bad date \(value)") }
        return date
    }

    private func instant(_ year: Int, _ month: Int, _ day: Int,
                         _ hour: Int, _ minute: Int, timeZone: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let components = DateComponents(year: year, month: month, day: day,
                                        hour: hour, minute: minute)
        return calendar.date(from: components)!
    }

    func testInjectedClockMovesFromMonthEndThroughNewYearAndLeapDay() {
        let utc = TimeZone(secondsFromGMT: 0)!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        var now = instant(2026, 11, 30, 23, 59, timeZone: utc)
        let clock = FinancialReviewClock(now: { now }, calendar: { calendar })

        let novemberLastDay = clock.today()
        XCTAssertEqual(novemberLastDay, date("2026-11-30"))
        var period = FinancialReviewPeriod.month(anchor: date("2026-11-15"), asOf: novemberLastDay)
        XCTAssertFalse(period.isComplete, "the last calendar day is still an open month")
        XCTAssertEqual(period.effectiveEnd, date("2026-11-30"))

        now = instant(2026, 12, 1, 0, 0, timeZone: utc)
        XCTAssertEqual(clock.today(), date("2026-12-01"))
        period = FinancialReviewPeriod.month(anchor: date("2026-11-15"), asOf: clock.today())
        XCTAssertTrue(period.isComplete)

        // Year boundary: the final day of 2026 is still December; January 1 completes it.
        now = instant(2026, 12, 31, 23, 59, timeZone: utc)
        XCTAssertFalse(FinancialReviewPeriod.month(anchor: date("2026-12-15"),
                                                   asOf: clock.today()).isComplete)
        now = instant(2027, 1, 1, 0, 0, timeZone: utc)
        XCTAssertEqual(FinancialReviewPeriod.latestCompleteMonth(asOf: clock.today()),
                       date("2026-12-01"))
        XCTAssertTrue(FinancialReviewPeriod.month(anchor: date("2026-12-15"),
                                                  asOf: clock.today()).isComplete)

        // Leap-day boundary: Feb 29 is still open; Mar 1 completes it.
        now = instant(2024, 2, 29, 23, 59, timeZone: utc)
        XCTAssertFalse(FinancialReviewPeriod.month(anchor: date("2024-02-15"),
                                                   asOf: clock.today()).isComplete)
        now = instant(2024, 3, 1, 0, 0, timeZone: utc)
        XCTAssertTrue(FinancialReviewPeriod.month(anchor: date("2024-02-15"),
                                                  asOf: clock.today()).isComplete)
    }

    func testCalendarTimeZoneChangeCanMoveTheLocalDay() {
        let instantUTC = instant(2026, 12, 31, 23, 30, timeZone: TimeZone(secondsFromGMT: 0)!)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        var shanghai = Calendar(identifier: .gregorian)
        shanghai.timeZone = TimeZone(identifier: "Asia/Shanghai")!

        let utcClock = FinancialReviewClock(now: { instantUTC }, calendar: { utc })
        let shanghaiClock = FinancialReviewClock(now: { instantUTC }, calendar: { shanghai })
        XCTAssertEqual(utcClock.today(), date("2026-12-31"))
        XCTAssertEqual(shanghaiClock.today(), date("2027-01-01"),
                       "the same instant is already next year in UTC+8")
    }

    func testDateStateRefreshNeverJumpsBackToTheDefaultMonth() {
        var state = FinancialReviewDateState(anchor: date("2026-09-01"),
                                             asOf: date("2026-11-30"))
        XCTAssertFalse(state.refresh(asOf: date("2026-11-30")))
        XCTAssertTrue(state.refresh(asOf: date("2026-12-01")))
        XCTAssertEqual(state.anchor, date("2026-09-01"),
                       "a user-selected historical month must be kept across midnight")
        XCTAssertEqual(state.asOf, date("2026-12-01"))
        XCTAssertEqual(state.currentMonth, date("2026-12-01"))
        XCTAssertFalse(state.isViewingCurrentMonth)
        XCTAssertEqual(state.defaultAnchor, date("2026-11-01"))
    }
}

final class P413ReviewAmountSentenceTests: XCTestCase {
    func testWhitespaceAfterAmountIsCollapsibleOnlyAtALineStart() {
        let text = "增长主要来自：购物 +¥540.00。 部分变化被抵消：餐饮 −¥320.00。"
        let tokens = ReviewAmountSentence.tokens(for: text)

        XCTAssertEqual(tokens.map(\.text).joined(), text,
                       "tokenization must never alter the displayed/accessibility text")
        XCTAssertEqual(tokens.filter(\.isAmount).map(\.text), ["+¥540.00。", "−¥320.00。"])
        let spaceIndex = tokens.indices.first { index in
            index > 0 && tokens[index].isCollapsibleSpace
        }
        XCTAssertNotNil(spaceIndex)
        let space = tokens[spaceIndex ?? 0]
        XCTAssertEqual(space.text, " ")
        XCTAssertFalse(space.isAmount)

        XCTAssertTrue(ReviewTokenFlowLayout.shouldCollapseLeadingSpace(
            isCollapsibleSpace: true, lineHasItems: false))
        XCTAssertFalse(ReviewTokenFlowLayout.shouldCollapseLeadingSpace(
            isCollapsibleSpace: true, lineHasItems: true),
            "whitespace must remain between inline runs")
        XCTAssertFalse(ReviewTokenFlowLayout.shouldCollapseLeadingSpace(
            isCollapsibleSpace: false, lineHasItems: false))
    }

    func testLargeAmountIsStillOneAtomicAmountToken() {
        let amount = "¥19,995,000.00"
        let text = "与10月相比，11月支出增加 \(amount)"
        let tokens = ReviewAmountSentence.tokens(for: text)

        XCTAssertEqual(tokens.map(\.text).joined(), text)
        XCTAssertEqual(tokens.filter(\.isAmount).map(\.text), [amount],
                       "the full amount, including precision, remains in one token")
        XCTAssertFalse(tokens.dropLast().contains { token in
            token.text.contains("19,995,000.0") && !token.isAmount
        })
    }
}
