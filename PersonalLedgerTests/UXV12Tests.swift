import XCTest
import UIKit
@testable import PersonalLedger

final class UXTimeSpanV12Tests: XCTestCase {
    func testHomeSpanPreferenceRemembersKindAndCustomBounds() {
        let suite = "PersonalLedgerTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        HomeTimeRangePreference.save(TimeRangeSelection(kind: .quarter, anchor: DateOnly(string: "2026-02-10")!), defaults: defaults)
        let quarter = HomeTimeRangePreference.load(defaults: defaults)
        XCTAssertEqual(quarter.kind, .quarter)
        XCTAssertEqual(quarter.anchor, .today(), "Natural periods re-anchor to today on next launch")

        let start = DateOnly(string: "2026-02-10")!
        let end = DateOnly(string: "2026-02-20")!
        HomeTimeRangePreference.save(TimeRangeSelection(kind: .custom, anchor: start, customStart: start, customEnd: end), defaults: defaults)
        let custom = HomeTimeRangePreference.load(defaults: defaults)
        XCTAssertEqual(custom.kind, .custom)
        XCTAssertEqual(custom.customStart, start)
        XCTAssertEqual(custom.customEnd, end)

        HomeTimeRangePreference.reset(defaults: defaults)
        XCTAssertEqual(HomeTimeRangePreference.load(defaults: defaults).kind, .month)
        XCTAssertEqual(HomeTimeRangePreference.allowedKinds, [.year, .quarter, .month, .week, .custom])
    }

    func testHomeAllowedKindsExcludeDayAndAll() {
        XCTAssertFalse(HomeTimeRangePreference.allowedKinds.contains(.day))
        XCTAssertFalse(HomeTimeRangePreference.allowedKinds.contains(.all))
    }
}

final class AnalyticsTrendV12Tests: XCTestCase {
    private var manager: DatabaseManager!
    private var repository: AnalyticsRepository!

    override func setUpWithError() throws {
        manager = try TestSupport.manager()
        repository = AnalyticsRepository(manager: manager)
        _ = try TestSupport.addTransaction(manager: manager, type: .income, amount: 500,
                                           date: "2026-03-31", categoryId: "cat-income-salary")
        _ = try TestSupport.addTransaction(manager: manager, amount: 100,
                                           date: "2026-03-01", categoryId: "cat-expense-breakfast")
        _ = try TestSupport.addTransaction(manager: manager, amount: 200,
                                           date: "2026-03-15", categoryId: "cat-expense-lunch")
        _ = try TestSupport.addTransaction(manager: manager, amount: 300,
                                           date: "2026-03-31", categoryId: "cat-expense-fun")
    }

    override func tearDownWithError() throws {
        manager = nil
    }

    func testWeeklyBucketsStartMondayClipToRangeAndReconcileWithTotals() throws {
        let march = AnalyticsPeriod.make(kind: .month, anchor: DateOnly(string: "2026-03-10")!)
        let snapshot = try repository.snapshot(for: march, trendGranularity: .week)
        XCTAssertEqual(snapshot.trend.count, 6)
        XCTAssertEqual(snapshot.trend.first?.startDate, "2026-03-01")
        XCTAssertEqual(snapshot.trend.first?.endDate, "2026-03-01")
        XCTAssertEqual(snapshot.trend[1].startDate, "2026-03-02")
        XCTAssertEqual(snapshot.trend[1].endDate, "2026-03-08")
        XCTAssertEqual(snapshot.trend.last?.startDate, "2026-03-30")
        XCTAssertEqual(snapshot.trend.last?.endDate, "2026-03-31")

        XCTAssertEqual(snapshot.trend.reduce(Int64(0)) { $0 + $1.incomeMinor }, snapshot.incomeMinor)
        XCTAssertEqual(snapshot.trend.reduce(Int64(0)) { $0 + $1.expenseMinor }, snapshot.expenseMinor)
        XCTAssertEqual(snapshot.incomeMinor, 500)
        XCTAssertEqual(snapshot.expenseMinor, 600)
        XCTAssertEqual(snapshot.trend.reduce(Int64(0)) { $0 + $1.expenseMinor }, 600)
        XCTAssertEqual(snapshot.trend.last?.incomeMinor, 500)
        XCTAssertEqual(snapshot.trend.last?.expenseMinor, 300)
    }

    func testMonthAndYearBucketsReplaceDailyTrend() throws {
        let year = AnalyticsPeriod.make(kind: .year, anchor: DateOnly(string: "2026-03-10")!)
        let byMonth = try repository.snapshot(for: year, trendGranularity: .month)
        XCTAssertEqual(byMonth.trend.count, 12)
        XCTAssertEqual(byMonth.trend[2].label, "3月")
        XCTAssertEqual(byMonth.trend[2].expenseMinor, 600)
        XCTAssertEqual(byMonth.trend.reduce(Int64(0)) { $0 + $1.expenseMinor }, 600)

        let multiYear = AnalyticsPeriod.make(kind: .custom, anchor: DateOnly(string: "2025-01-01")!,
                                             customStart: DateOnly(string: "2025-01-01")!,
                                             customEnd: DateOnly(string: "2027-12-31")!)
        let byYear = try repository.snapshot(for: multiYear, trendGranularity: .year)
        XCTAssertEqual(byYear.trend.count, 3)
        XCTAssertEqual(byYear.trend.map(\.label), ["2025年", "2026年", "2027年"])
        XCTAssertEqual(byYear.trend[1].expenseMinor, 600)
        XCTAssertEqual(TrendBucketGranularity.allCases.map(\.rawValue), ["week", "month", "year"])
    }

    func testCategoryStatsAllScopeNeverNetsIncomeAndExpense() throws {
        let march = AnalyticsPeriod.make(kind: .month, anchor: DateOnly(string: "2026-03-10")!)
        let snapshot = try repository.snapshot(for: march, trendGranularity: .week)
        let all = snapshot.categoryStats(scope: nil, level: .primary)
        XCTAssertEqual(all.reduce(0.0) { $0 + $1.share }, 1.0, accuracy: 0.0001)
        XCTAssertEqual(all.reduce(Int64(0)) { $0 + $1.breakdown.amountMinor },
                       snapshot.incomeMinor + snapshot.expenseMinor)
        XCTAssertTrue(all.contains { $0.type == .income && $0.breakdown.id == "cat-income-salary" })
        XCTAssertTrue(all.contains { $0.type == .expense && $0.breakdown.id == "cat-expense-dining" })
        let salary = try XCTUnwrap(all.first { $0.type == .income && $0.breakdown.id == "cat-income-salary" })
        XCTAssertEqual(salary.share, 500.0 / 1100.0, accuracy: 0.0001)
        XCTAssertTrue(salary.displayName.contains("收入"))

        let expenseOnly = snapshot.categoryStats(scope: .expense, level: .primary)
        XCTAssertEqual(expenseOnly.reduce(0.0) { $0 + $1.share }, 1.0, accuracy: 0.0001)
        XCTAssertTrue(expenseOnly.allSatisfy { $0.type == .expense })
        XCTAssertEqual(expenseOnly.reduce(Int64(0)) { $0 + $1.breakdown.amountMinor }, snapshot.expenseMinor)
        let incomeOnly = snapshot.categoryStats(scope: .income, level: .primary)
        XCTAssertTrue(incomeOnly.allSatisfy { $0.type == .income })
        XCTAssertEqual(incomeOnly.reduce(Int64(0)) { $0 + $1.breakdown.amountMinor }, snapshot.incomeMinor)

        let primary = snapshot.categoryStats(scope: nil, level: .primary)
        let secondary = snapshot.categoryStats(scope: nil, level: .secondary)
        XCTAssertEqual(primary.reduce(Int64(0)) { $0 + $1.breakdown.amountMinor },
                       secondary.reduce(Int64(0)) { $0 + $1.breakdown.amountMinor })
        XCTAssertTrue(secondary.contains { $0.breakdown.id == "cat-expense-breakfast" })
        XCTAssertFalse(secondary.contains { $0.breakdown.id == "cat-expense-dining" })
    }
}

final class CategoryIconV12Tests: XCTestCase {
    func testNormaliseSquareCompressPersistAndBackup() throws {
        let directory = try TestSupport.makeTemporaryDirectory(prefix: "PLIconTests")
        let url = directory.appendingPathComponent("ledger.sqlite")
        let manager = try DatabaseManager(url: url)
        let store = CategoryIconStore(manager: manager)
        let repository = CategoryRepository(manager: manager)

        let source = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 200)).image { context in
            UIColor.systemRed.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x: 200, y: 0, width: 200, height: 200))
        }
        let normalized = try XCTUnwrap(CategoryIconStore.normalisedIconData(from: source))
        let jpeg = try XCTUnwrap(UIImage(data: normalized))
        XCTAssertEqual(jpeg.size.width, 256, accuracy: 0.1)
        XCTAssertEqual(jpeg.size.height, 256, accuracy: 0.1)
        XCTAssertLessThan(normalized.count, 100_000)

        let filename = try store.saveIconData(normalized)
        XCTAssertTrue(CategoryIconStore.isSafeFilename(filename))
        XCTAssertNotNil(store.image(named: filename))
        let original = try XCTUnwrap(try repository.fetch(id: "cat-expense-fun"))
        let draft = CategoryDraft(name: original.name, type: original.type, parentId: original.parentId,
                                  icon: original.icon, color: original.color,
                                  isActive: original.isActive, customIcon: filename)
        try repository.update(id: original.id, draft: draft)
        XCTAssertEqual(try repository.fetch(id: original.id)?.customIcon, filename)

        let backup = try BackupService.makeBackup(manager: manager)
        XCTAssertEqual(backup.schemaVersion, 7)
        XCTAssertEqual(backup.categoryIcons?[filename], normalized)
        let data = try BackupService.encode(backup)
        XCTAssertTrue(String(data: data, encoding: .utf8)?.contains("category_icons") == true)
        _ = try BackupService.validate(data: data)

        var cleared = draft
        cleared.customIcon = nil
        try repository.update(id: original.id, draft: cleared)
        XCTAssertNil(try repository.fetch(id: original.id)?.customIcon)

        _ = try BackupService.restore(data: data, manager: manager)
        let restored = try XCTUnwrap(try repository.fetch(id: original.id))
        XCTAssertEqual(restored.customIcon, filename)
        let restoredStore = CategoryIconStore(manager: manager)
        XCTAssertNotNil(restoredStore.image(named: filename))
        XCTAssertGreaterThan(restoredStore.data(for: filename)?.count ?? 0, 0)
    }

    func testMissingIconFileDoesNotBreakBackupOrCrashLookup() throws {
        let directory = try TestSupport.makeTemporaryDirectory(prefix: "PLIconMissing")
        let manager = try DatabaseManager(url: directory.appendingPathComponent("ledger.sqlite"))
        let store = CategoryIconStore(manager: manager)
        XCTAssertNil(store.image(named: "../not-a-file"))
        XCTAssertNil(store.image(named: "missing.jpg"))
    }
}

final class FavoriteBackupV12Tests: XCTestCase {
    func testLegacyFavoritesRemainManualAfterSecondBackup() throws {
        let directory = try TestSupport.makeTemporaryDirectory(prefix: "PLLegacyFavorites")
        let manager = try DatabaseManager(url: directory.appendingPathComponent("ledger.sqlite"))
        let repository = CategoryRepository(manager: manager)
        try repository.replaceFavoriteCategories(type: .expense, orderedIds: ["cat-expense-fun"])
        var legacy = try BackupService.makeBackup(manager: manager)
        legacy.favoriteCustomizedTypes = nil
        _ = try BackupService.restore(data: try BackupService.encode(legacy), manager: manager)
        let next = try BackupService.makeBackup(manager: manager)
        XCTAssertEqual(next.favoriteCustomizedTypes, ["expense"])
        _ = try BackupService.restore(data: try BackupService.encode(next), manager: manager)
        XCTAssertEqual(try repository.fetchFavoriteCategories(type: .expense).map(\.id), ["cat-expense-fun"])
    }

    func testCustomEmptyFavoriteStateRoundTripsThroughBackup() throws {
        let directory = try TestSupport.makeTemporaryDirectory(prefix: "PLFavoriteBackup")
        let manager = try DatabaseManager(url: directory.appendingPathComponent("ledger.sqlite"))
        let repository = CategoryRepository(manager: manager)
        try repository.replaceFavoriteCategories(type: .expense, orderedIds: [])
        try repository.updatePins(type: .income, ids: ["cat-income-bonus"])
        let backup = try BackupService.makeBackup(manager: manager)
        XCTAssertTrue(backup.favoriteCustomizedTypes?.contains("expense") == true)
        try repository.replaceFavoriteCategories(type: .expense, orderedIds: ["cat-expense-fun"])
        _ = try BackupService.restore(data: try BackupService.encode(backup), manager: manager)
        let income = try repository.fetchFavoriteCategories(type: .income)
        XCTAssertEqual(income.first?.id, "cat-income-bonus")
        XCTAssertEqual(income.count, 5)
        XCTAssertEqual(try CategoryRepository(manager: manager).fetchFavoriteCategories(type: .expense), [])
    }
}
