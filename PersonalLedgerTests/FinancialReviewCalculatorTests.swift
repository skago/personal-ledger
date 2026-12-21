import XCTest
@testable import PersonalLedger

final class FinancialReviewCalculatorTests: XCTestCase {
    private func analysis(_ report: FinancialReviewReport,
                          file: StaticString = #filePath,
                          line: UInt = #line) -> FinancialReviewChangeAnalysis? {
        guard case let .analysis(value) = report.changeInsight else {
            XCTFail("expected available change analysis", file: file, line: line)
            return nil
        }
        return value
    }

    private func streak(_ report: FinancialReviewReport,
                        file: StaticString = #filePath,
                        line: UInt = #line) -> FinancialReviewStreakAnalysis? {
        guard case let .analysis(value) = report.streakInsight else {
            XCTFail("expected available streak analysis", file: file, line: line)
            return nil
        }
        return value
    }

    // MARK: - Calendar gates

    func testPeriodUsesNaturalCalendarAndActualCutoff() {
        let period = FinancialReviewPeriod.month(
            anchor: FinancialReviewTestSupport.date("2026-11-15"),
            asOf: FinancialReviewTestSupport.date("2026-12-21")
        )
        XCTAssertEqual(period.start, FinancialReviewTestSupport.date("2026-11-01"))
        XCTAssertEqual(period.end, FinancialReviewTestSupport.date("2026-11-30"))
        XCTAssertEqual(period.effectiveEnd, period.end)
        XCTAssertEqual(period.previousStart, FinancialReviewTestSupport.date("2026-10-01"))
        XCTAssertEqual(period.previousEnd, FinancialReviewTestSupport.date("2026-10-31"))
        XCTAssertTrue(period.isComplete)

        let incomplete = FinancialReviewPeriod.month(
            anchor: FinancialReviewTestSupport.date("2026-12-21"),
            asOf: FinancialReviewTestSupport.date("2026-12-21")
        )
        XCTAssertFalse(incomplete.isComplete)
        XCTAssertEqual(incomplete.effectiveEnd, FinancialReviewTestSupport.date("2026-12-21"))
        XCTAssertEqual(incomplete.end, FinancialReviewTestSupport.date("2026-12-31"))
    }

    func testLeapYearAndCrossYearPeriods() {
        let leap = FinancialReviewPeriod.month(
            anchor: FinancialReviewTestSupport.date("2024-02-15"),
            asOf: FinancialReviewTestSupport.date("2024-03-01")
        )
        XCTAssertEqual(leap.end, FinancialReviewTestSupport.date("2024-02-29"))
        XCTAssertEqual(leap.previousStart, FinancialReviewTestSupport.date("2024-01-01"))
        XCTAssertEqual(leap.previousEnd, FinancialReviewTestSupport.date("2024-01-31"))

        let january = FinancialReviewPeriod.month(
            anchor: FinancialReviewTestSupport.date("2026-01-15"),
            asOf: FinancialReviewTestSupport.date("2026-02-01")
        )
        XCTAssertEqual(january.previousStart, FinancialReviewTestSupport.date("2025-12-01"))
        XCTAssertEqual(january.previousEnd, FinancialReviewTestSupport.date("2025-12-31"))
        XCTAssertEqual(january.lookbackStart, FinancialReviewTestSupport.date("2025-10-01"))
    }

    // MARK: - Change direction / exact rules

    func testOneMinorUnitIncreaseIsReportedWithoutAThreshold() throws {
        let report = try FinancialReviewTestSupport.report(currentExpense: ["food": 101],
                                                          previousExpense: ["food": 100])
        let analysis = try XCTUnwrap(analysis(report))
        XCTAssertEqual(analysis.kind, .increase)
        XCTAssertEqual(analysis.deltaMinor, 1)
        XCTAssertEqual(analysis.changeRate, Decimal(string: "1.0"))
        XCTAssertEqual(analysis.leadingChanges.map(\.id), ["food"])
        XCTAssertEqual(analysis.otherNetDeltaMinor, 0)
    }

    func testDecreaseUsesTheLargestDecreaseAsLeader() throws {
        let report = try FinancialReviewTestSupport.report(
            currentExpense: ["food": 100, "shopping": 50],
            previousExpense: ["food": 200, "shopping": 40]
        )
        let analysis = try XCTUnwrap(analysis(report))
        XCTAssertEqual(analysis.kind, .decrease)
        XCTAssertEqual(analysis.deltaMinor, -90)
        XCTAssertEqual(analysis.leadingChanges.map(\.id), ["food"])
        XCTAssertEqual(analysis.offsettingChanges.map(\.id), ["shopping"])
        XCTAssertEqual(analysis.otherNetDeltaMinor, 0)
    }

    func testOverallIncreaseFromPrototypeNumbers() throws {
        let current: [String: Int64] = [
            "shopping": 135_000, "food": 166_000, "health": 46_000,
            "transport": 61_000, "leisure": 47_000, "bills": 45_000,
            "housing": 340_000
        ]
        let previous: [String: Int64] = [
            "shopping": 81_000, "food": 198_000, "health": 33_000,
            "transport": 68_000, "leisure": 51_000, "bills": 46_000,
            "housing": 340_000
        ]
        let report = try FinancialReviewTestSupport.report(currentExpense: current,
                                                           previousExpense: previous)
        XCTAssertEqual(report.totals.expenseMinor, 840_000)
        XCTAssertEqual(report.comparison?.previousTotals.expenseMinor, 817_000)
        XCTAssertEqual(report.comparison?.expenseDeltaMinor, 23_000)
        XCTAssertEqual(report.comparison?.expenseChangeRate, Decimal(string: "2.8"))
        let analysis = try XCTUnwrap(analysis(report))
        XCTAssertEqual(analysis.kind, .increase)
        XCTAssertEqual(analysis.deltaMinor, 23_000)
        XCTAssertEqual(analysis.leadingChanges.map(\.id), ["shopping"])
        XCTAssertEqual(analysis.offsettingChanges.map(\.id), ["food"])
        XCTAssertEqual(analysis.otherNetDeltaMinor, 1_000)
        XCTAssertEqual(analysis.changeRateDenominatorMinor, 817_000)
        XCTAssertEqual(analysis.leadingChanges.first?.deltaMinor, 54_000)
        XCTAssertEqual(analysis.leadingChanges.first?.changeRate, Decimal(string: "66.7"))
        XCTAssertEqual(analysis.offsettingChanges.first?.deltaMinor, -32_000)
        XCTAssertEqual(analysis.offsettingChanges.first?.changeRate, Decimal(string: "-16.2"))
        XCTAssertEqual(analysis.changedCategories.count, 6)
    }

    func testFlatTotalWithChangedCategoriesIsStructureChange() throws {
        let report = try FinancialReviewTestSupport.report(
            currentExpense: ["a": 50, "b": 20],
            previousExpense: ["a": 20, "b": 50]
        )
        let analysis = try XCTUnwrap(analysis(report))
        XCTAssertEqual(analysis.kind, .structureChange)
        XCTAssertEqual(analysis.deltaMinor, 0)
        XCTAssertEqual(analysis.leadingChanges.map(\.id), ["a", "b"])
        XCTAssertEqual(analysis.leadingChanges.reduce(0) { $0 + $1.deltaMinor }, 0)
        XCTAssertEqual(analysis.otherNetDeltaMinor, 0)
        XCTAssertTrue(analysis.offsettingChanges.isEmpty)
    }

    func testIdenticalTotalsAndCategoriesAreNoChange() throws {
        let report = try FinancialReviewTestSupport.report(
            currentExpense: ["a": 30],
            previousExpense: ["a": 30]
        )
        let analysis = try XCTUnwrap(analysis(report))
        XCTAssertEqual(analysis.kind, .noChange)
        XCTAssertEqual(analysis.deltaMinor, 0)
        XCTAssertTrue(analysis.changedCategories.isEmpty)
        XCTAssertTrue(analysis.leadingChanges.isEmpty)
        XCTAssertTrue(analysis.offsettingChanges.isEmpty)
        XCTAssertEqual(analysis.otherNetDeltaMinor, 0)
    }

    func testEqualLeadingChangesAreAllRetainedAndDeterministicallySorted() throws {
        let first = try FinancialReviewTestSupport.report(
            currentExpense: ["z": 120, "b": 120, "a": 30],
            previousExpense: ["z": 20, "b": 20, "a": 20]
        )
        let second = try FinancialReviewTestSupport.report(
            currentExpense: ["a": 30, "b": 120, "z": 120],
            previousExpense: ["a": 20, "b": 20, "z": 20]
        )
        let one = try XCTUnwrap(analysis(first))
        let two = try XCTUnwrap(analysis(second))
        XCTAssertEqual(one.leadingChanges.map(\.id), ["b", "z"])
        XCTAssertEqual(one.leadingChanges.map(\.id), two.leadingChanges.map(\.id))
        XCTAssertEqual(one.changedCategories.map(\.id), two.changedCategories.map(\.id))
        XCTAssertEqual(one.otherNetDeltaMinor, 10)
        XCTAssertEqual(one.deltaMinor, 210)
    }

    func testOffsetTiesAreAllRetained() throws {
        let report = try FinancialReviewTestSupport.report(
            currentExpense: ["a": 150, "b": 0, "c": 0],
            previousExpense: ["a": 50, "b": 25, "c": 25]
        )
        let analysis = try XCTUnwrap(analysis(report))
        XCTAssertEqual(analysis.kind, .increase)
        XCTAssertEqual(analysis.leadingChanges.map(\.id), ["a"])
        XCTAssertEqual(analysis.offsettingChanges.map(\.id), ["b", "c"])
        XCTAssertEqual(analysis.otherNetDeltaMinor, 0)
        XCTAssertEqual(analysis.deltaMinor, 50)
    }

    func testOneCategoryCanMoveMoreThanTheTotalChange() throws {
        let report = try FinancialReviewTestSupport.report(
            currentExpense: ["a": 200, "b": 60],
            previousExpense: ["a": 50, "b": 200]
        )
        let analysis = try XCTUnwrap(analysis(report))
        XCTAssertEqual(analysis.kind, .increase)
        XCTAssertEqual(analysis.deltaMinor, 10)
        XCTAssertEqual(analysis.leadingChanges.map(\.id), ["a"])
        XCTAssertEqual(analysis.offsettingChanges.map(\.id), ["b"])
        XCTAssertEqual(analysis.otherNetDeltaMinor, 0)
    }

    func testPreviousZeroProducesNoRateButKeepsAbsoluteAnalysis() throws {
        let report = try FinancialReviewTestSupport.report(
            currentExpense: ["a": 100],
            previousExpense: [:],
            previousIncome: 500
        )
        XCTAssertNotNil(report.comparison)
        let analysis = try XCTUnwrap(analysis(report))
        XCTAssertEqual(analysis.kind, .increase)
        XCTAssertEqual(analysis.previousExpenseMinor, 0)
        XCTAssertEqual(analysis.deltaMinor, 100)
        XCTAssertNil(analysis.changeRate)
        XCTAssertNil(analysis.changeRateDenominatorMinor)
        XCTAssertEqual(analysis.leadingChanges.map(\.id), ["a"])
    }

    func testCurrentZeroExpenseDoesNotInventAPercentage() throws {
        let report = try FinancialReviewTestSupport.report(
            currentExpense: [:],
            previousExpense: ["a": 100],
            currentIncome: 500
        )
        XCTAssertNotNil(report.comparison)
        guard case let .unavailable(reason) = report.changeInsight else {
            return XCTFail("a month with no included expense must not create a spending insight")
        }
        XCTAssertEqual(reason, .noCurrentEligibleExpenseRecords)
        XCTAssertNil(report.comparison?.expenseChangeRate)
    }

    func testCategoryWithNoCurrentRecordHasNoPercentage() throws {
        let report = try FinancialReviewTestSupport.report(
            currentExpense: ["a": 100],
            previousExpense: ["a": 100, "old": 40]
        )
        let old = try XCTUnwrap(report.categories.first { $0.id == "old" })
        XCTAssertEqual(old.currentAmountMinor, 0)
        XCTAssertEqual(old.currentCount, 0)
        XCTAssertNil(old.changeRate)
        XCTAssertNil(old.currentShare)
        XCTAssertEqual(old.deltaMinor, -40)
    }

    func testNewCategoryHasNoPreviousAmountOrPercentage() throws {
        let report = try FinancialReviewTestSupport.report(
            currentExpense: ["a": 20, "new": 30],
            previousExpense: ["a": 20]
        )
        let fresh = try XCTUnwrap(report.categories.first { $0.id == "new" })
        XCTAssertEqual(fresh.previousAmountMinor, 0)
        XCTAssertEqual(fresh.previousCount, 0)
        XCTAssertNil(fresh.changeRate)
        XCTAssertEqual(fresh.deltaMinor, 30)
        let analysis = try XCTUnwrap(analysis(report))
        XCTAssertEqual(analysis.leadingChanges.map(\.id), ["new"])
        XCTAssertNil(analysis.leadingChanges.first?.changeRate)
    }

    func testManyEqualChangeCategoriesKeepAllTies() throws {
        var current: [String: Int64] = [:]
        for index in 0..<20 { current[String(format: "c%02d", index)] = 10 }
        let report = try FinancialReviewTestSupport.report(currentExpense: current,
                                                           previousExpense: [:],
                                                           previousIncome: 1)
        let analysis = try XCTUnwrap(analysis(report))
        XCTAssertEqual(analysis.kind, .increase)
        XCTAssertEqual(analysis.leadingChanges.count, 20)
        XCTAssertEqual(analysis.leadingChanges.map(\.id), (0..<20).map { String(format: "c%02d", $0) })
        XCTAssertEqual(analysis.otherNetDeltaMinor, 0)
    }

    func testCategoryPercentUsesPreviousAndRequiresBothPeriods() throws {
        let report = try FinancialReviewTestSupport.report(
            currentExpense: ["a": 150, "b": 0],
            previousExpense: ["a": 100, "b": 50]
        )
        let a = try XCTUnwrap(report.categories.first { $0.id == "a" })
        let b = try XCTUnwrap(report.categories.first { $0.id == "b" })
        XCTAssertEqual(a.changeRate, Decimal(string: "50.0"))
        XCTAssertEqual(a.previousAmountMinor, 100)
        XCTAssertNil(b.changeRate)
        XCTAssertEqual(b.previousAmountMinor, 50)
    }

    // MARK: - Comparison gate and state

    func testIncompletePeriodNeverCompares() throws {
        let report = try FinancialReviewTestSupport.report(
            anchor: "2026-12-15", asOf: "2026-12-21",
            currentExpense: ["a": 10], previousExpense: ["a": 5]
        )
        XCTAssertFalse(report.period.isComplete)
        XCTAssertNil(report.comparison)
        XCTAssertEqual(report.comparisonUnavailableReason, .currentPeriodIncomplete)
        XCTAssertEqual(report.changeInsight,
                       .unavailable(.comparisonUnavailable(.currentPeriodIncomplete)))
    }

    func testNoCurrentEligibleRecordsIsItsOwnReason() throws {
        let report = try FinancialReviewTestSupport.report(
            currentExpense: [:], previousExpense: ["a": 10]
        )
        XCTAssertNil(report.comparison)
        XCTAssertEqual(report.comparisonUnavailableReason, .noCurrentEligibleRecords)
        XCTAssertEqual(report.state, .noRecordsInPeriod)
    }

    func testNoPreviousEligibleRecordsIsItsOwnReason() throws {
        let report = try FinancialReviewTestSupport.report(
            currentExpense: ["a": 10], previousExpense: nil
        )
        XCTAssertNil(report.comparison)
        XCTAssertEqual(report.comparisonUnavailableReason, .noPreviousEligibleRecords)
    }

    func testInsufficientHistoryBlocksComparisonAndStreak() throws {
        let report = try FinancialReviewTestSupport.report(
            currentExpense: ["a": 10], previousExpense: ["a": 5],
            ledgerEarliest: "2026-11-01"
        )
        XCTAssertNil(report.comparison)
        XCTAssertEqual(report.comparisonUnavailableReason, .insufficientLedgerHistory)
        XCTAssertEqual(report.streakInsight, .unavailable(.insufficientLedgerHistory))
    }

    func testEmptyLedgerAndSingleRecordStates() throws {
        let empty = try FinancialReviewTestSupport.report(
            currentExpense: [:], previousExpense: [:], currentIncome: 0,
            ledgerEarliest: nil
        )
        XCTAssertEqual(empty.state, .emptyLedger)
        XCTAssertEqual(empty.totals.allRecordCount, 0)
        XCTAssertEqual(empty.totals.netMinor, 0)

        let single = try FinancialReviewTestSupport.report(
            currentExpense: ["a": 10], previousExpense: nil,
            currentUnconvertedCount: 0
        )
        XCTAssertEqual(single.state, .singleRecord)
    }

    func testUnconvertedOnlyAndPartialUnconvertedStates() throws {
        let only = try FinancialReviewTestSupport.report(
            currentExpense: [:], previousExpense: nil,
            currentUnconvertedCount: 3
        )
        XCTAssertEqual(only.state, .unconvertedOnly)
        XCTAssertTrue(only.hasPartialUnconverted == false)

        let partial = try FinancialReviewTestSupport.report(
            currentExpense: ["a": 10], previousExpense: ["a": 8],
            currentUnconvertedCount: 2
        )
        XCTAssertEqual(partial.state, .ready)
        XCTAssertTrue(partial.hasPartialUnconverted)
        XCTAssertEqual(partial.totals.allRecordCount, partial.totals.includedRecordCount + 2)
    }

    func testIncomeOnlyAndExpenseOnlyFlags() throws {
        let incomeOnly = try FinancialReviewTestSupport.report(
            currentExpense: [:], previousExpense: [:],
            currentIncome: 1_000, previousIncome: 900
        )
        XCTAssertTrue(incomeOnly.hasOnlyIncome)
        XCTAssertFalse(incomeOnly.hasOnlyExpense)
        XCTAssertEqual(incomeOnly.totals.netMinor, 1_000)

        let expenseOnly = try FinancialReviewTestSupport.report(
            currentExpense: ["a": 10], previousExpense: ["a": 8]
        )
        XCTAssertTrue(expenseOnly.hasOnlyExpense)
        XCTAssertEqual(expenseOnly.totals.netMinor, -10)
    }

    // MARK: - Streak

    func testFourCompleteMonthsWithThreeStrictFalls() throws {
        let months = ["2026-08", "2026-09", "2026-10", "2026-11"].map {
            DateOnly(string: $0 + "-01")!
        }
        let rows = zip(months, [82_000, 76_000, 68_000, 61_000]).enumerated().map {
            FinancialReviewMonthlyCategoryAggregate(monthStart: $0.element.0, categoryId: "transport",
                                                     amountMinor: Int64($0.element.1), count: [8, 8, 7, 6][$0.offset])
        }
        let report = try FinancialReviewTestSupport.report(
            currentExpense: ["transport": 61_000],
            previousExpense: ["transport": 68_000],
            monthlyCategoryAggregates: rows,
            currentCounts: ["transport": 6],
            previousCounts: ["transport": 7]
        )
        let value = try XCTUnwrap(streak(report))
        XCTAssertEqual(value.category.id, "transport")
        XCTAssertEqual(value.direction, .decrease)
        XCTAssertEqual(value.consecutiveMonthCount, 4)
        XCTAssertEqual(value.changeCount, 3)
        XCTAssertEqual(value.months.map(\.amountMinor), [82_000, 76_000, 68_000, 61_000])
        XCTAssertEqual(value.months.map(\.count), [8, 8, 7, 6])
        XCTAssertEqual(value.totalDeltaMinor, -21_000)
        XCTAssertEqual(value.metric, .expenseStreak)
        XCTAssertEqual(value.months.first?.billsQuery.rootCategoryId, "transport")
        XCTAssertEqual(value.months.first?.billsQuery.startDate, months.first)
    }

    func testMissingMiddleMonthBreaksTheStreak() throws {
        let months = ["2026-08", "2026-09", "2026-10", "2026-11"].map {
            DateOnly(string: $0 + "-01")!
        }
        let values: [Int64] = [82_000, 0, 68_000, 61_000]
        let rows = zip(months, values).filter { $0.1 > 0 }.map {
            FinancialReviewMonthlyCategoryAggregate(monthStart: $0.0, categoryId: "transport",
                                                     amountMinor: $0.1, count: 1)
        }
        let report = try FinancialReviewTestSupport.report(
            currentExpense: ["transport": 61_000],
            previousExpense: ["transport": 68_000],
            monthlyCategoryAggregates: rows
        )
        XCTAssertEqual(report.streakInsight, .unavailable(.noQualifyingCategory))
    }

    func testEqualAdjacentMonthBreaksTheStreak() throws {
        let months = ["2026-08", "2026-09", "2026-10", "2026-11"].map {
            DateOnly(string: $0 + "-01")!
        }
        let rows = zip(months, [82_000, 76_000, 76_000, 61_000]).map {
            FinancialReviewMonthlyCategoryAggregate(monthStart: $0.0, categoryId: "transport",
                                                     amountMinor: Int64($0.1), count: 1)
        }
        let report = try FinancialReviewTestSupport.report(
            currentExpense: ["transport": 61_000],
            previousExpense: ["transport": 76_000],
            monthlyCategoryAggregates: rows
        )
        XCTAssertEqual(report.streakInsight, .unavailable(.noQualifyingCategory))
    }

    func testRisingSeriesUsesTheSameStrictRule() throws {
        let months = ["2026-08", "2026-09", "2026-10", "2026-11"].map {
            DateOnly(string: $0 + "-01")!
        }
        let rows = zip(months, [100, 200, 300, 400]).map {
            FinancialReviewMonthlyCategoryAggregate(monthStart: $0.0, categoryId: "transport",
                                                     amountMinor: Int64($0.1), count: 1)
        }
        let report = try FinancialReviewTestSupport.report(
            currentExpense: ["transport": 400], previousExpense: ["transport": 300],
            monthlyCategoryAggregates: rows
        )
        let value = try XCTUnwrap(streak(report))
        XCTAssertEqual(value.direction, .increase)
        XCTAssertEqual(value.totalDeltaMinor, 300)
    }

    func testIncompleteCurrentMonthCannotParticipateInAStreak() throws {
        let report = try FinancialReviewTestSupport.report(
            anchor: "2026-12-15", asOf: "2026-12-21",
            currentExpense: ["transport": 61_000],
            previousExpense: ["transport": 68_000]
        )
        XCTAssertEqual(report.streakInsight, .unavailable(.currentPeriodIncomplete))
    }

    func testStreakCandidateSortUsesLargestMoveThenStableID() throws {
        let months = ["2026-08", "2026-09", "2026-10", "2026-11"].map {
            DateOnly(string: $0 + "-01")!
        }
        var rows: [FinancialReviewMonthlyCategoryAggregate] = []
        for (index, month) in months.enumerated() {
            // "a" and "b" tie with a 300 move; "c" is smaller. Tie goes to stable id.
            rows.append(.init(monthStart: month, categoryId: "b",
                              amountMinor: [500, 400, 300, 200][index], count: 1))
            rows.append(.init(monthStart: month, categoryId: "a",
                              amountMinor: [500, 400, 300, 200][index], count: 1))
            rows.append(.init(monthStart: month, categoryId: "c",
                              amountMinor: [100, 90, 80, 70][index], count: 1))
        }
        let report = try FinancialReviewTestSupport.report(
            currentExpense: ["a": 200, "b": 200, "c": 70],
            previousExpense: ["a": 300, "b": 300, "c": 80],
            monthlyCategoryAggregates: rows
        )
        let value = try XCTUnwrap(streak(report))
        XCTAssertEqual(value.category.id, "a", "equal candidates must use stable id order")
        XCTAssertEqual(value.months.map(\.amountMinor), [500, 400, 300, 200])
    }

    // MARK: - Arithmetic safety

    func testArithmeticRejectsOverflowInsteadOfWrapping() {
        XCTAssertThrowsError(try FinancialReviewArithmetic.add(Int64.max, 1)) { error in
            XCTAssertEqual(error as? FinancialReviewDataError, .amountOverflow)
        }
        XCTAssertThrowsError(try FinancialReviewArithmetic.subtract(Int64.min, 1)) { error in
            XCTAssertEqual(error as? FinancialReviewDataError, .amountOverflow)
        }
        XCTAssertThrowsError(try FinancialReviewArithmetic.sum([Int64.max, 1])) { error in
            XCTAssertEqual(error as? FinancialReviewDataError, .amountOverflow)
        }
        XCTAssertNil(FinancialReviewArithmetic.roundedPercent(numerator: 1, denominator: 0))
        XCTAssertEqual(FinancialReviewArithmetic.roundedPercent(numerator: 23000, denominator: 817000),
                       Decimal(string: "2.8"))
        XCTAssertEqual(FinancialReviewArithmetic.roundedPercent(numerator: 54000, denominator: 81000),
                       Decimal(string: "66.7"))
        XCTAssertEqual(FinancialReviewArithmetic.roundedPercent(numerator: -32000, denominator: 198000),
                       Decimal(string: "-16.2"))
    }

    func testLargeIntegerBoundaryAmountsDoNotOverflowDeltas() throws {
        let large = Money.maxMinor
        let report = try FinancialReviewTestSupport.report(
            currentExpense: ["a": large], previousExpense: ["a": large - 1]
        )
        let analysis = try XCTUnwrap(analysis(report))
        XCTAssertEqual(analysis.deltaMinor, 1)
        XCTAssertEqual(analysis.kind, .increase)
    }

    func testCurrencyFractionDigitsCoverRequiredCurrencies() {
        XCTAssertEqual(CurrencyCatalog.fractionDigits(for: "CNY"), 2)
        XCTAssertEqual(CurrencyCatalog.fractionDigits(for: "USD"), 2)
        XCTAssertEqual(CurrencyCatalog.fractionDigits(for: "EUR"), 2)
        XCTAssertEqual(CurrencyCatalog.fractionDigits(for: "JPY"), 0)
        XCTAssertEqual(CurrencyCatalog.fractionDigits(for: "KRW"), 0)
        XCTAssertEqual(CurrencyCatalog.fractionDigits(for: "KWD"), 3)
    }

    // MARK: - P4.1.2-A completion boundary

    func testMonthIsCompleteOnlyAfterItsLastDayHasPassed() {
        let d = FinancialReviewTestSupport.date
        func complete(_ anchor: String, _ asOf: String) -> Bool {
            FinancialReviewPeriod.month(anchor: d(anchor), asOf: d(asOf)).isComplete
        }
        XCTAssertFalse(complete("2026-11-15", "2026-11-29"))
        XCTAssertFalse(complete("2026-11-15", "2026-11-30"))
        XCTAssertTrue(complete("2026-11-15", "2026-12-01"))
        XCTAssertFalse(complete("2026-01-15", "2026-01-31"))
        XCTAssertTrue(complete("2026-01-15", "2026-02-01"))
        XCTAssertFalse(complete("2025-02-15", "2025-02-28"))
        XCTAssertTrue(complete("2025-02-15", "2025-03-01"))
        XCTAssertFalse(complete("2024-02-15", "2024-02-29"))
        XCTAssertTrue(complete("2024-02-15", "2024-03-01"))
        XCTAssertFalse(complete("2026-12-15", "2026-12-31"))
        XCTAssertTrue(complete("2026-12-15", "2027-01-01"))
        let january = FinancialReviewPeriod.month(
            anchor: d("2027-01-15"), asOf: d("2027-02-01")
        )
        XCTAssertTrue(january.isComplete)
        XCTAssertEqual(january.previousStart, d("2026-12-01"))
        XCTAssertEqual(january.previousEnd, d("2026-12-31"))
    }

    func testLastDayReportStillIncludesTheDayButDoesNotCompareUntilNextMonth() throws {
        let d = FinancialReviewTestSupport.date
        let lastDay = try FinancialReviewTestSupport.report(
            anchor: "2026-11-15", asOf: "2026-11-30",
            currentExpense: ["a": 100], previousExpense: ["a": 90]
        )
        XCTAssertFalse(lastDay.period.isComplete)
        XCTAssertEqual(lastDay.period.effectiveEnd, d("2026-11-30"))
        XCTAssertEqual(lastDay.totals.expenseMinor, 100)
        XCTAssertNil(lastDay.comparison)
        XCTAssertEqual(lastDay.comparisonUnavailableReason, .currentPeriodIncomplete)
        XCTAssertEqual(lastDay.streakInsight, .unavailable(.currentPeriodIncomplete))

        let nextMonth = try FinancialReviewTestSupport.report(
            anchor: "2026-11-15", asOf: "2026-12-01",
            currentExpense: ["a": 100], previousExpense: ["a": 90]
        )
        XCTAssertTrue(nextMonth.period.isComplete)
        XCTAssertEqual(nextMonth.comparison?.previousTotals.expenseMinor, 90)
        XCTAssertEqual(nextMonth.comparison?.expenseDeltaMinor, 10)
        if case .analysis(let value) = nextMonth.changeInsight {
            XCTAssertEqual(value.kind, .increase)
        } else {
            XCTFail("the month must compare once the next day starts")
        }
    }

    func testPreviousPeriodUnconvertedOnlyIsNotNoPreviousBills() throws {
        let bucket = UnconvertedCurrencyBucket(currencyCode: "USD", type: .expense,
                                               count: 2, amountMinor: 2_500)
        let only = try FinancialReviewTestSupport.report(
            currentExpense: ["a": 10], previousExpense: [:],
            previousUnconvertedCount: 2, previousUnconverted: [bucket]
        )
        XCTAssertNil(only.comparison)
        XCTAssertEqual(only.comparisonUnavailableReason, .previousPeriodUnconvertedOnly)
        XCTAssertEqual(only.previousUnconverted, [bucket])
        XCTAssertEqual(only.changeInsight,
                       .unavailable(.comparisonUnavailable(.previousPeriodUnconvertedOnly)))
        XCTAssertEqual(only.totals.expenseMinor, 10)

        let none = try FinancialReviewTestSupport.report(
            currentExpense: ["a": 10], previousExpense: [:]
        )
        XCTAssertEqual(none.comparisonUnavailableReason, .noPreviousEligibleRecords)
        XCTAssertTrue(none.previousUnconverted.isEmpty)
    }

    func testPreviousPartialUnconvertedComparesEligibleBaseAndKeepsExcludedBuckets() throws {
        let currentBucket = UnconvertedCurrencyBucket(currencyCode: "EUR", type: .expense,
                                                     count: 1, amountMinor: 900)
        let previousBucket = UnconvertedCurrencyBucket(currencyCode: "USD", type: .expense,
                                                       count: 2, amountMinor: 3_100)
        let report = try FinancialReviewTestSupport.report(
            currentExpense: ["food": 200], previousExpense: ["food": 100],
            currentUnconvertedCount: 1, previousUnconvertedCount: 2,
            currentUnconverted: [currentBucket], previousUnconverted: [previousBucket]
        )
        XCTAssertEqual(report.comparisonUnavailableReason, nil)
        XCTAssertEqual(report.comparison?.previousTotals.expenseMinor, 100,
                       "unconverted previous rows never enter the base comparison")
        XCTAssertEqual(report.comparison?.previousTotals.unconvertedCount, 2)
        XCTAssertEqual(report.comparison?.previousUnconverted, [previousBucket])
        XCTAssertEqual(report.unconverted, [currentBucket])
        XCTAssertEqual(report.totals.expenseMinor, 200)
        XCTAssertEqual(report.comparison?.expenseDeltaMinor, 100)
        XCTAssertEqual(report.comparison?.expenseChangeRate, Decimal(string: "100.0"))
    }
}
