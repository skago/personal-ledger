import XCTest
import GRDB
@testable import PersonalLedger

final class ManageMetricV13Tests: XCTestCase {
    func testDecodeDefaultsAndNormalisesOrderDeduplicatesAndCapsAtFour() {
        XCTAssertEqual(ManageMetric.decode(nil), ManageMetric.defaultSelection)
        XCTAssertEqual(ManageMetric.decode("not-json"), ManageMetric.defaultSelection)
        XCTAssertEqual(ManageMetric.decode("[]"), [])
        let decoded = ManageMetric.decode("[\"income\",\"unknown\",\"income\",\"expense\",\"tags\",\"net\"]")
        XCTAssertEqual(decoded, [.income, .expense, .tags, .net])
    }

    func testEncodeRoundTripsAndCapsAtFour() {
        let metrics: [ManageMetric] = [.net, .income, .income, .expense, .tags, .merchants]
        let raw = ManageMetric.encode(metrics)
        XCTAssertEqual(ManageMetric.decode(raw), [.net, .income, .expense, .tags])
        XCTAssertEqual(ManageMetric.decode(ManageMetric.encode([])), [])
    }

    func testMigrationV5AddsNullablePreferenceAndBackupPreservesIt() throws {
        let directory = try TestSupport.makeTemporaryDirectory(prefix: "PLV13MetricMigration")
        let url = directory.appendingPathComponent("ledger.sqlite")
        let queue = try DatabaseQueue(path: url.path)
        try Migrations.migrator.migrate(queue, upTo: "v4_category_custom_icon")
        try queue.close()

        let manager = try DatabaseManager(url: url)
        let repository = SettingsRepository(manager: manager)
        let initial = try repository.fetch()
        XCTAssertNil(initial.metricsConfig)
        XCTAssertEqual(ManageMetric.decode(initial.metricsConfig), ManageMetric.defaultSelection)

        var updated = initial
        updated.metricsConfig = ManageMetric.encode([.income, .transactions])
        _ = try repository.update(updated)
        XCTAssertEqual(ManageMetric.decode(try repository.fetch().metricsConfig), [.income, .transactions])

        let backup = try BackupService.makeBackup(manager: manager)
        XCTAssertEqual(backup.schemaVersion, 7)
        XCTAssertEqual(backup.appSettings.metricsConfig, ManageMetric.encode([.income, .transactions]))
        let data = try BackupService.encode(backup)
        updated.metricsConfig = nil
        _ = try repository.update(updated)
        _ = try BackupService.restore(data: data, manager: manager)
        XCTAssertEqual(ManageMetric.decode(try repository.fetch().metricsConfig), [.income, .transactions])
    }
}

final class TimeRangeQuickSwitchV13Tests: XCTestCase {
    func testChangingKindPrefillsCustomWithCurrentVisibleRange() {
        let month = TimeRangeSelection(kind: .month, anchor: DateOnly(string: "2026-03-15")!)
        let custom = month.changingKind(to: .custom)
        XCTAssertEqual(custom.kind, .custom)
        XCTAssertEqual(custom.customStart, DateOnly(string: "2026-03-01")!)
        XCTAssertEqual(custom.customEnd, DateOnly(string: "2026-03-31")!)

        let twoWeeks = TimeRangeSelection(kind: .custom, anchor: DateOnly(string: "2026-03-01")!,
                                          customStart: DateOnly(string: "2026-03-01")!,
                                          customEnd: DateOnly(string: "2026-03-14")!)
        let week = twoWeeks.changingKind(to: .week)
        XCTAssertEqual(week.kind, .week)
        XCTAssertEqual(week.period().start, DateOnly(string: "2026-02-23")!)
        XCTAssertEqual(week.period().end, DateOnly(string: "2026-03-01")!)
        XCTAssertEqual(week.changingKind(to: .week), week)
    }

    func testQuickShiftNeverChangesCustom() {
        let custom = TimeRangeSelection(kind: .custom, anchor: DateOnly(string: "2026-03-01")!,
                                        customStart: DateOnly(string: "2026-03-01")!,
                                        customEnd: DateOnly(string: "2026-03-14")!)
        XCTAssertEqual(custom.shifted(by: 1), custom)
        XCTAssertEqual(custom.shifted(by: -1), custom)
    }
}

final class LocalizationV13Tests: XCTestCase {
    func testLanguageResolutionAndStableStorageValues() {
        XCTAssertEqual(AppLanguage.normalize(nil), .system)
        XCTAssertEqual(AppLanguage.normalize("xx"), .system)
        XCTAssertEqual(AppLanguage.normalize("en"), .english)
        XCTAssertEqual(AppLanguage.resolvedLocale(stored: AppLanguage.english.rawValue).identifier, "en")
        XCTAssertEqual(AppLanguage.resolvedLocale(stored: AppLanguage.simplifiedChinese.rawValue).identifier, "zh-Hans")
    }

    func testEnglishCatalogAndDynamicTemplateFallback() {
        let previous = L10n.locale
        L10n.locale = Locale(identifier: "en")
        defer { L10n.locale = previous }
        XCTAssertEqual(L10n.localized("明细"), "Transactions")
        XCTAssertEqual(L10n.localized("支出"), "Expense")
        XCTAssertEqual(L10n.localized("共 16 笔"), "16 transactions")
        XCTAssertEqual(L10n.localized("已记录 ¥25.50，可在账单详情中继续修改"),
                       "Recorded ¥25.50. You can still edit it in the transaction details.")
        XCTAssertEqual(L10n.localized("还没有被翻译的文本"), "还没有被翻译的文本")
    }
}
