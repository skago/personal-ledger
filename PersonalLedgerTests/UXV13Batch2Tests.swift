import XCTest
import GRDB
@testable import PersonalLedger

final class LanguagePreferenceV13Tests: XCTestCase {
    func testLanguagePreferencePersistsInBackupAndRestores() throws {
        let directory = try TestSupport.makeTemporaryDirectory(prefix: "PLV13Language")
        let manager = try DatabaseManager(url: directory.appendingPathComponent("ledger.sqlite"))
        let repository = SettingsRepository(manager: manager)
        var settings = try repository.fetch()
        XCTAssertNil(settings.language)
        settings.language = AppLanguage.english.rawValue
        settings.metricsConfig = ManageMetric.encode([.income, .tags])
        _ = try repository.update(settings)

        let backup = try BackupService.makeBackup(manager: manager)
        XCTAssertEqual(backup.schemaVersion, 7)
        XCTAssertEqual(backup.appSettings.language, "en")
        XCTAssertEqual(backup.appSettings.metricsConfig, ManageMetric.encode([.income, .tags]))
        let data = try BackupService.encode(backup)
        settings.language = AppLanguage.simplifiedChinese.rawValue
        settings.metricsConfig = nil
        _ = try repository.update(settings)
        _ = try BackupService.restore(data: data, manager: manager)
        let restored = try SettingsRepository(manager: manager).fetch()
        XCTAssertEqual(restored.language, "en")
        XCTAssertEqual(ManageMetric.decode(restored.metricsConfig), [.income, .tags])
    }

    func testOldSettingsWithoutLanguageFieldDecodeAsFollowSystem() throws {
        var settings = AppSettingsRecord(id: 1, currency: "CNY", appearance: "system",
                                         defaultType: .expense, backupReminderDays: 30,
                                         createdAt: LedgerDateFormat.now(), updatedAt: LedgerDateFormat.now())
        settings.language = nil
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettingsRecord.self, from: data)
        XCTAssertEqual(AppLanguage.normalize(decoded.language), .system)
        XCTAssertEqual(ManageMetric.decode(decoded.metricsConfig), ManageMetric.defaultSelection)
    }
}
