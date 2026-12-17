import Foundation
import GRDB

struct SettingsRepository {
    let manager: DatabaseManager

    func fetch() throws -> AppSettingsRecord {
        if let existing = try manager.read({ db in
            try AppSettingsRecord.fetchOne(db, key: 1)
        }) { return existing }
        try manager.write { db in
            try SeedData.ensureSettings(db: db)
        }
        guard let created = try manager.read({ db in
            try AppSettingsRecord.fetchOne(db, key: 1)
        }) else {
            throw LedgerError.notFound("无法初始化用户设置。")
        }
        return created
    }

    @discardableResult
    func update(_ settings: AppSettingsRecord) throws -> AppSettingsRecord {
        try manager.write { db in
            var updated = settings
            updated.id = 1
            updated.currency = CurrencyCatalog.normalizedCode(updated.currency, fallback: "CNY")
            updated.updatedAt = LedgerDateFormat.now()
            try updated.update(db)
            return updated
        }
    }
}
