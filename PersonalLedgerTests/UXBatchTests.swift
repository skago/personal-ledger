import XCTest
@testable import PersonalLedger

final class UXTimeAndGroupingTests: XCTestCase {
    func testLedgerDayKeepsCrossYearContext() {
        let date = DateOnly(string: "2026-12-28")!
        for kind in [StatisticsPeriodKind.year, .quarter] {
            XCTAssertEqual(DateDisplay.ledgerDay(date, in: .make(kind: kind, anchor: date)), DateDisplay.shortDay(date))
        }
        XCTAssertEqual(DateDisplay.ledgerDay(date, in: .make(kind: .month, anchor: date)), DateDisplay.dayLabel(28))
        let crossing = AnalyticsPeriod.make(kind: .custom, anchor: date, customStart: date, customEnd: date.adding(days: 10))
        XCTAssertEqual(DateDisplay.ledgerDay(date, in: crossing), DateDisplay.fullDayTitle(date))
        XCTAssertEqual(DateDisplay.ledgerDay(date, in: .make(kind: .week, anchor: date)), DateDisplay.fullDayTitle(date))
    }

    func testQuarterAllAndLeapBoundaries() {
        let q4 = AnalyticsPeriod.make(kind: .quarter, anchor: DateOnly(string: "2026-11-15")!)
        XCTAssertEqual(q4.start.string, "2026-10-01")
        XCTAssertEqual(q4.end.string, "2026-12-31")
        XCTAssertEqual(q4.title, "2026 Q4")
        let previous = q4.shifted(by: -1)
        XCTAssertEqual(previous.start.string, "2026-07-01")
        XCTAssertEqual(previous.end.string, "2026-09-30")
        let leapQuarter = AnalyticsPeriod.make(kind: .quarter, anchor: DateOnly(string: "2028-02-29")!)
        XCTAssertEqual(leapQuarter.start.string, "2028-01-01")
        XCTAssertEqual(leapQuarter.end.string, "2028-03-31")

        let all = AnalyticsPeriod.make(kind: .all, anchor: DateOnly(string: "2026-11-15")!,
                                       customStart: DateOnly(string: "2024-01-01")!,
                                       customEnd: DateOnly(string: "2026-12-31")!)
        XCTAssertEqual(all.start.string, "2024-01-01")
        XCTAssertEqual(all.end.string, "2026-12-31")
        XCTAssertEqual(all.title, "全部时间")
        XCTAssertEqual(all.shifted(by: 3), all)
        XCTAssertEqual(all.granularity, .year)
    }

    func testTimeRangeInferenceShiftingAndSearchFilter() {
        let quarter = TimeRangeSelection.infer(
            start: DateOnly(string: "2026-10-01")!, end: DateOnly(string: "2026-12-31")!
        )
        XCTAssertEqual(quarter.kind, .quarter)
        XCTAssertEqual(quarter.anchor, DateOnly(string: "2026-10-01")!)
        let next = quarter.shifted(by: 1)
        XCTAssertEqual(next.period().start.string, "2027-01-01")
        XCTAssertEqual(next.period().end.string, "2027-03-31")

        let all = TimeRangeSelection.infer(start: nil, end: nil)
        XCTAssertEqual(all.kind, .all)
        XCTAssertTrue(all.isAll)
        let sorted = all.searchFilter(type: .expense)
        XCTAssertNil(sorted.startDate)
        XCTAssertNil(sorted.endDate)

        let weekStart = DateOnly(string: "2025-12-29")!
        let weekEnd = DateOnly(string: "2026-01-04")!
        let week = TimeRangeSelection.infer(start: weekStart, end: weekEnd)
        XCTAssertEqual(week.kind, .week)
        XCTAssertEqual(week.shifted(by: 1).period().start.string, "2026-01-05")

        let custom = TimeRangeSelection.infer(
            start: DateOnly(string: "2026-02-10")!, end: DateOnly(string: "2026-02-20")!
        )
        XCTAssertEqual(custom.kind, .custom)
        XCTAssertEqual(custom.shifted(by: 1), custom,
                       "Custom ranges disable period shifting in V1.2")
    }

    func testGroupingBuildsHierarchyWithMixedIncomeExpense() throws {
        let manager = try TestSupport.manager()
        _ = try TestSupport.addTransaction(manager: manager, type: .income, amount: 1000,
                                           date: "2026-03-31", categoryId: "cat-income-salary")
        _ = try TestSupport.addTransaction(manager: manager, amount: 100,
                                           date: "2026-03-31", categoryId: "cat-expense-breakfast")
        _ = try TestSupport.addTransaction(manager: manager, amount: 200,
                                           date: "2026-03-01", categoryId: "cat-expense-lunch")
        _ = try TestSupport.addTransaction(manager: manager, amount: 300,
                                           date: "2026-02-28", categoryId: "cat-expense-fun")
        _ = try TestSupport.addTransaction(manager: manager, type: .income, amount: 500,
                                           date: "2025-12-31", categoryId: "cat-income-bonus")
        let details = try TransactionRepository(manager: manager).allDetails(matching: SearchFilter())

        let days = TimeGroupingBuilder.build(details: details, grouping: .day)
        XCTAssertEqual(days.count, 4)
        let mar31 = try XCTUnwrap(days.first { $0.start.string == "2026-03-31" })
        XCTAssertEqual(mar31.title, "2026年3月31日 周二")
        XCTAssertEqual(mar31.incomeMinor, 1000)
        XCTAssertEqual(mar31.expenseMinor, 100)
        XCTAssertEqual(mar31.netMinor, 900)
        XCTAssertEqual(mar31.count, 2)
        XCTAssertEqual(mar31.transactions.map(\.transaction.type).sorted(by: { $0.rawValue < $1.rawValue }),
                       [.expense, .income])

        let months = TimeGroupingBuilder.build(details: details, grouping: .month)
        let march = try XCTUnwrap(months.first { $0.start.string == "2026-03-01" })
        XCTAssertEqual(march.children.count, 2)
        XCTAssertEqual(march.incomeMinor, 1000)
        XCTAssertEqual(march.expenseMinor, 300)
        XCTAssertEqual(march.count, 3)
        XCTAssertEqual(march.children.reduce(Int64(0)) { $0 + $1.expenseMinor }, march.expenseMinor)
        XCTAssertEqual(march.children.map(\.start).sorted(by: >), [mar31.start, DateOnly(string: "2026-03-01")!])

        let years = TimeGroupingBuilder.build(details: details, grouping: .year)
        XCTAssertEqual(years.map(\.start.year), [2026, 2025])
        let y2026 = years[0]
        XCTAssertEqual(y2026.children.count, 1)
        XCTAssertEqual(y2026.children[0].level, .quarter)
        XCTAssertEqual(y2026.children[0].children.count, 2)
        XCTAssertEqual(y2026.incomeMinor, 1000)
        XCTAssertEqual(y2026.expenseMinor, 600)
        XCTAssertEqual(y2026.count, 4)
    }

    func testWeekGroupingStartsMondayAndCrossesYearBoundary() throws {
        let manager = try TestSupport.manager()
        _ = try TestSupport.addTransaction(manager: manager, amount: 300,
                                           date: "2026-01-01", categoryId: "cat-expense-breakfast")
        let details = try TransactionRepository(manager: manager).allDetails(matching: SearchFilter())
        let week = try XCTUnwrap(TimeGroupingBuilder.build(details: details, grouping: .week).first)
        XCTAssertEqual(week.start.string, "2025-12-29")
        XCTAssertEqual(week.end.string, "2026-01-04")
        XCTAssertEqual(week.children.first?.start.string, "2026-01-01")
        XCTAssertTrue(week.title.contains("2025年"))
    }

    func testPrimaryAndSecondaryCategoriesAreConsistent() throws {
        let manager = try TestSupport.manager()
        _ = try TestSupport.addTransaction(manager: manager, amount: 1000, categoryId: "cat-expense-breakfast")
        _ = try TestSupport.addTransaction(manager: manager, amount: 2000, categoryId: "cat-expense-lunch")
        _ = try TestSupport.addTransaction(manager: manager, amount: 500, categoryId: "cat-expense-bus")
        _ = try TestSupport.addTransaction(manager: manager, amount: 300, categoryId: "cat-expense-fun")
        let period = AnalyticsPeriod.make(kind: .month, anchor: DateOnly(string: "2026-03-15")!)
        let snapshot = try AnalyticsRepository(manager: manager).snapshot(for: period)

        let primary = snapshot.categories(type: .expense, level: .primary)
        let secondary = snapshot.categories(type: .expense, level: .secondary)
        XCTAssertEqual(primary.reduce(Int64(0)) { $0 + $1.amountMinor },
                       secondary.reduce(Int64(0)) { $0 + $1.amountMinor })
        XCTAssertEqual(primary.reduce(Int64(0)) { $0 + $1.amountMinor }, 3800)
        let dining = try XCTUnwrap(primary.first { $0.id == "cat-expense-dining" })
        XCTAssertEqual(dining.amountMinor, 3000)
        XCTAssertEqual(dining.children.reduce(Int64(0)) { $0 + $1.amountMinor }, dining.amountMinor)
        XCTAssertFalse(secondary.contains { $0.id == "cat-expense-dining" })
        XCTAssertTrue(secondary.contains { $0.id == "cat-expense-breakfast" })
        XCTAssertTrue(secondary.contains { $0.id == "cat-expense-fun" })
        XCTAssertEqual(secondary.reduce(0.0) { $0 + $1.share }, 1.0, accuracy: 0.0001)
        XCTAssertEqual(Set(secondary.map(\.id)).count, secondary.count)
    }
}

final class TemplateRepositoryTests: XCTestCase {
    func testTemplateCRUDAndValidation() throws {
        let manager = try TestSupport.manager()
        let repository = TemplateRepository(manager: manager)
        XCTAssertEqual(try repository.fetchAll().count, 0)

        let draft = TemplateDraft(name: "工作日早餐", type: .expense, amountMinor: 1800,
                                  categoryId: "cat-expense-breakfast", defaultNote: "豆浆",
                                  tagIds: ["tag-work"], isActive: true)
        let saved = try repository.save(draft)
        XCTAssertEqual(saved.template.name, "工作日早餐")
        XCTAssertEqual(saved.category?.id, "cat-expense-breakfast")
        XCTAssertEqual(saved.tags.map(\.id), ["tag-work"])
        XCTAssertEqual(try repository.fetchActive(type: .expense).count, 1)

        var changed = draft
        changed.name = "周末早餐"
        changed.amountMinor = nil
        changed.categoryId = "cat-expense-snack"
        changed.defaultNote = "咖啡"
        changed.tagIds = ["tag-family"]
        try repository.save(changed, editing: saved.id)
        let fetched = try XCTUnwrap(try repository.fetch(id: saved.id))
        XCTAssertEqual(fetched.template.name, "周末早餐")
        XCTAssertNil(fetched.template.amountMinor)
        XCTAssertEqual(fetched.tags.map(\.id), ["tag-family"])
        try repository.setActive(id: saved.id, isActive: false)
        XCTAssertTrue(try repository.fetchActive(type: .expense).isEmpty)
        XCTAssertEqual(try repository.fetchAll().count, 1)

        var invalid = changed
        invalid.name = " "
        XCTAssertThrowsError(try repository.save(invalid))
        invalid = changed
        invalid.amountMinor = 0
        XCTAssertThrowsError(try repository.save(invalid))
        invalid = changed
        invalid.categoryId = "cat-expense-dining"
        XCTAssertThrowsError(try repository.save(invalid))
        invalid = changed
        invalid.categoryId = "cat-income-salary"
        XCTAssertThrowsError(try repository.save(invalid))
        invalid = changed
        invalid.tagIds = ["tag-does-not-exist"]
        XCTAssertThrowsError(try repository.save(invalid))

        try repository.delete(id: saved.id)
        XCTAssertNil(try repository.fetch(id: saved.id))
    }

    func testTemplateRoundTripsThroughBackupAndRestore() throws {
        let directory = try TestSupport.makeTemporaryDirectory(prefix: "PLTemplateBackup")
        let manager = try DatabaseManager(url: directory.appendingPathComponent("ledger.sqlite"))
        let repository = TemplateRepository(manager: manager)
        let saved = try repository.save(TemplateDraft(
            name: "咖啡", type: .expense, amountMinor: 1800,
            categoryId: "cat-expense-snack", defaultNote: "拿铁",
            tagIds: ["tag-work"], isActive: true
        ))
        let backup = try BackupService.makeBackup(manager: manager)
        XCTAssertEqual(backup.schemaVersion, 7)
        XCTAssertEqual(backup.counts.templates, 1)
        XCTAssertEqual(backup.templates?.first?.name, "咖啡")
        XCTAssertEqual(backup.templateTags?.count, 1)
        let data = try BackupService.encode(backup)
        try repository.delete(id: saved.id)
        XCTAssertEqual(try repository.fetchAll().count, 0)
        _ = try BackupService.restore(data: data, manager: manager)
        let restored = try XCTUnwrap(try TemplateRepository(manager: manager).fetch(id: saved.id))
        XCTAssertEqual(restored.template.name, "咖啡")
        XCTAssertEqual(restored.template.amountMinor, 1800)
        XCTAssertEqual(restored.category?.id, "cat-expense-snack")
        XCTAssertEqual(restored.tags.map(\.id), ["tag-work"])
    }
}
