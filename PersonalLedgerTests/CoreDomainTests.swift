import XCTest
@testable import PersonalLedger

final class CoreDomainTests: XCTestCase {
    func testMoneyParsingAndFormatting() {
        XCTAssertEqual(Money.parse("35.56"), 3556)
        XCTAssertEqual(Money.parse("35"), 3500)
        XCTAssertEqual(Money.parse("35.5"), 3550)
        XCTAssertEqual(Money.parse("0.01"), 1)
        XCTAssertNil(Money.parse("35.567"))
        XCTAssertNil(Money.parse("0"))
        XCTAssertNil(Money.parse("abc"))
        XCTAssertNil(Money.parse("1.2.3"))
        XCTAssertEqual(Money.parse("¥1,234.56", allowFormatting: true), 123456)
        XCTAssertEqual(Money.parse("-1,234.56", allowFormatting: true), 123456)
        XCTAssertEqual(Money.decimalString(3556), "35.56")
        XCTAssertEqual(Money.decimalString(1), "0.01")
        XCTAssertEqual(Money.grouped(850000), "8,500.00")
        XCTAssertEqual(Money.currency(850000), "¥8,500.00")
        XCTAssertEqual(Money.signedCompact(3556, type: .expense), "-35.56")
        XCTAssertEqual(Money.signedCurrency(20000, type: .income), "+¥200.00")
        let previousCurrency = CurrencyDisplay.baseCurrency
        defer { CurrencyDisplay.baseCurrency = previousCurrency }
        CurrencyDisplay.baseCurrency = "CNY"
        XCTAssertEqual(Money.plain(850000, type: .income), "8,500.00")
        XCTAssertEqual(Money.plain(352730, type: .expense), "-3,527.30")
        XCTAssertEqual(Money.plain(617270), "6,172.70")
        XCTAssertEqual(Money.plain(-505978), "-5,059.78")
        XCTAssertEqual(Money.plain(0, type: .expense), "0.00")
        XCTAssertEqual(Money.plain(5000, type: .expense, currencyCode: "USD"), "-50.00 USD")
        XCTAssertEqual(Money.parse("9999999999.99"), Money.maxMinor)
        XCTAssertNil(Money.parse("10000000000.00"))
        XCTAssertTrue(Money.exceedsMaximum("10000000000.00"))
        XCTAssertFalse(Money.exceedsMaximum("9999999999.99"))
        XCTAssertFalse(Money.exceedsMaximum("abc"))
    }

    func testDateOnlyRejectsImpossibleDatesAndIgnoresTimestampTime() {
        XCTAssertNotNil(DateOnly(string: "2026-12-14"))
        XCTAssertNotNil(DateOnly(string: "2026/12/14"))
        XCTAssertNotNil(DateOnly(string: "2026年12月14日"))
        XCTAssertNotNil(DateOnly(string: "2026-12-14 23:59:59"))
        XCTAssertEqual(DateOnly(string: "2026-12-14T23:59:59Z")?.string, "2026-12-14")
        XCTAssertNil(DateOnly(string: "2026-02-30"))
        XCTAssertNil(DateOnly(string: "2026-13-01"))
        XCTAssertNil(DateOnly(string: "2026-00-10"))
        XCTAssertNil(DateOnly(string: "not a date"))
    }

    func testStructuralDatesMonthAndClickableWeekAreCorrect() {
        XCTAssertEqual(DateOnly(string: "2026-03-15")?.lastDayOfMonth.string, "2026-03-31")
        XCTAssertEqual(DateOnly(string: "2028-02-10")?.lastDayOfMonth.string, "2028-02-29")
        let sunday = DateOnly(string: "2026-03-15")!
        let week = AnalyticsPeriod.make(kind: .week, anchor: sunday)
        XCTAssertEqual(week.start.string, "2026-03-09")
        XCTAssertEqual(week.end.string, "2026-03-15")
        XCTAssertEqual(week.start.weekdayIndexMondayFirst, 0)
        XCTAssertEqual(week.end.weekdayIndexMondayFirst, 6)
        let month = AnalyticsPeriod.make(kind: .month, anchor: DateOnly(string: "2026-03-15")!)
        XCTAssertEqual(month.previous().title, "2026年2月")
        XCTAssertEqual(month.previous().start.string, "2026-02-01")
        XCTAssertEqual(month.previous().end.string, "2026-02-28")
        let year = AnalyticsPeriod.make(kind: .year, anchor: sunday)
        XCTAssertEqual(year.start.string, "2026-01-01")
        XCTAssertEqual(year.end.string, "2026-12-31")
    }

    func testCustomTrendGranularityThresholds() {
        let start = DateOnly(string: "2026-01-01")!
        func custom(_ end: String) -> AnalyticsPeriod {
            .make(kind: .custom, anchor: start, customStart: start, customEnd: DateOnly(string: end)!)
        }
        XCTAssertEqual(custom("2026-01-31").inclusiveDayCount, 31)
        XCTAssertEqual(custom("2026-01-31").granularity, .day)
        XCTAssertEqual(custom("2026-02-01").inclusiveDayCount, 32)
        XCTAssertEqual(custom("2026-02-01").granularity, .month)
        XCTAssertEqual(custom("2026-12-31").inclusiveDayCount, 365)
        XCTAssertEqual(custom("2026-12-31").granularity, .month)
        XCTAssertEqual(custom("2027-01-01").inclusiveDayCount, 366)
        XCTAssertEqual(custom("2027-01-01").granularity, .year)
        XCTAssertEqual(AnalyticsPeriod.make(kind: .day, anchor: start).granularity, .none)
        XCTAssertEqual(AnalyticsPeriod.make(kind: .year, anchor: start).granularity, .month)
    }

    func testCustomRangeReversesInclusiveDatesInFilter() {
        let start = DateOnly(string: "2026-03-31")!
        let end = DateOnly(string: "2026-03-01")!
        let period = AnalyticsPeriod.make(kind: .custom, anchor: start, customStart: start, customEnd: end)
        XCTAssertEqual(period.start.string, "2026-03-01")
        XCTAssertEqual(period.end.string, "2026-03-31")
        let filter = period.searchFilter(type: .expense)
        XCTAssertEqual(filter.type, .expense)
        XCTAssertEqual(filter.startDate, period.start)
        XCTAssertEqual(filter.endDate, period.end)
    }

    func testSectionWeekFirstDayIsMonday() {
        XCTAssertEqual(Calendar.ledger.firstWeekday, 2)
    }
}

private extension AnalyticsPeriod {
    func previous() -> AnalyticsPeriod {
        let first = start.firstDayOfMonth
        return .make(kind: .month, anchor: first.adding(months: -1))
    }
}
