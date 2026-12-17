import Foundation
import GRDB

enum Migrations {
    static let currentSchemaVersion = 7

    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1_initial") { db in
            try db.execute(sql: """
                CREATE TABLE categories (
                    id TEXT PRIMARY KEY NOT NULL,
                    name TEXT NOT NULL,
                    type TEXT NOT NULL CHECK (type IN ('expense', 'income')),
                    parent_id TEXT REFERENCES categories(id) ON DELETE RESTRICT,
                    icon TEXT NOT NULL,
                    color TEXT NOT NULL,
                    sort_order INTEGER NOT NULL DEFAULT 0,
                    is_active INTEGER NOT NULL DEFAULT 1,
                    is_system INTEGER NOT NULL DEFAULT 0,
                    created_at TEXT NOT NULL,
                    updated_at TEXT NOT NULL,
                    CHECK (id <> parent_id)
                );

                CREATE UNIQUE INDEX idx_categories_root_name
                    ON categories(type, name) WHERE parent_id IS NULL;
                CREATE UNIQUE INDEX idx_categories_child_name
                    ON categories(parent_id, name) WHERE parent_id IS NOT NULL;
                CREATE INDEX idx_categories_parent_sort
                    ON categories(parent_id, sort_order);
                CREATE INDEX idx_categories_type_sort
                    ON categories(type, sort_order);

                CREATE TABLE transactions (
                    id TEXT PRIMARY KEY NOT NULL,
                    type TEXT NOT NULL CHECK (type IN ('expense', 'income')),
                    amount_minor INTEGER NOT NULL CHECK (amount_minor > 0),
                    transaction_date TEXT NOT NULL
                        CHECK (transaction_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    category_id TEXT NOT NULL REFERENCES categories(id) ON DELETE RESTRICT,
                    merchant TEXT,
                    note TEXT,
                    created_at TEXT NOT NULL,
                    updated_at TEXT NOT NULL,
                    import_batch_id TEXT REFERENCES import_batches(id) ON DELETE SET NULL,
                    source_record_id TEXT
                );

                CREATE INDEX idx_transactions_date ON transactions(transaction_date DESC);
                CREATE INDEX idx_transactions_type_date ON transactions(type, transaction_date);
                CREATE INDEX idx_transactions_category ON transactions(category_id);
                CREATE INDEX idx_transactions_amount ON transactions(amount_minor);
                CREATE INDEX idx_transactions_batch ON transactions(import_batch_id);
                CREATE INDEX idx_transactions_source_id ON transactions(source_record_id);

                CREATE TABLE tags (
                    id TEXT PRIMARY KEY NOT NULL,
                    name TEXT NOT NULL COLLATE NOCASE UNIQUE,
                    color TEXT NOT NULL,
                    sort_order INTEGER NOT NULL DEFAULT 0,
                    created_at TEXT NOT NULL,
                    updated_at TEXT NOT NULL
                );

                CREATE TABLE transaction_tags (
                    transaction_id TEXT NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
                    tag_id TEXT NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
                    PRIMARY KEY (transaction_id, tag_id)
                );
                CREATE INDEX idx_transaction_tags_tag ON transaction_tags(tag_id);

                CREATE TABLE templates (
                    id TEXT PRIMARY KEY NOT NULL,
                    name TEXT NOT NULL,
                    type TEXT NOT NULL CHECK (type IN ('expense', 'income')),
                    amount_minor INTEGER CHECK (amount_minor IS NULL OR amount_minor > 0),
                    category_id TEXT REFERENCES categories(id) ON DELETE RESTRICT,
                    default_note TEXT,
                    sort_order INTEGER NOT NULL DEFAULT 0,
                    is_active INTEGER NOT NULL DEFAULT 1,
                    created_at TEXT NOT NULL,
                    updated_at TEXT NOT NULL
                );
                CREATE INDEX idx_templates_type_sort ON templates(type, sort_order);

                CREATE TABLE template_tags (
                    template_id TEXT NOT NULL REFERENCES templates(id) ON DELETE CASCADE,
                    tag_id TEXT NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
                    PRIMARY KEY (template_id, tag_id)
                );
                CREATE INDEX idx_template_tags_tag ON template_tags(tag_id);

                CREATE TABLE app_settings (
                    id INTEGER PRIMARY KEY CHECK (id = 1),
                    currency TEXT NOT NULL DEFAULT 'CNY',
                    appearance TEXT NOT NULL DEFAULT 'system'
                        CHECK (appearance IN ('system', 'light', 'dark')),
                    default_type TEXT NOT NULL DEFAULT 'expense'
                        CHECK (default_type IN ('expense', 'income')),
                    backup_reminder_days INTEGER NOT NULL DEFAULT 30,
                    created_at TEXT NOT NULL,
                    updated_at TEXT NOT NULL
                );

                CREATE TABLE import_batches (
                    id TEXT PRIMARY KEY NOT NULL,
                    source TEXT NOT NULL,
                    file_name TEXT NOT NULL,
                    imported_at TEXT NOT NULL,
                    total_count INTEGER NOT NULL,
                    imported_count INTEGER NOT NULL,
                    skipped_duplicate_count INTEGER NOT NULL,
                    error_count INTEGER NOT NULL,
                    result_summary TEXT
                );
                CREATE INDEX idx_import_batches_imported_at ON import_batches(imported_at DESC);
                """)
        }

        migrator.registerMigration("v2_frequent_configuration") { db in
            try db.execute(sql: """
                -- Templates are intentionally removed from the product and schema.
                -- Backups written by v1.0 still decode for recovery; their legacy
                -- template fields are ignored by the current app.
                DROP TABLE IF EXISTS template_tags;
                DROP TABLE IF EXISTS templates;

                CREATE TABLE favorite_categories (
                    category_id TEXT PRIMARY KEY NOT NULL
                        REFERENCES categories(id) ON DELETE CASCADE,
                    sort_order INTEGER NOT NULL,
                    created_at TEXT NOT NULL
                );
                CREATE INDEX idx_favorite_categories_sort
                    ON favorite_categories(sort_order);

                CREATE TABLE merchant_presets (
                    id TEXT PRIMARY KEY NOT NULL,
                    name TEXT NOT NULL COLLATE NOCASE UNIQUE,
                    sort_order INTEGER NOT NULL,
                    created_at TEXT NOT NULL,
                    updated_at TEXT NOT NULL
                );
                CREATE INDEX idx_merchant_presets_sort
                    ON merchant_presets(sort_order);
                """)
            // Seed data is handled by DatabaseManager.prepare after migrations,
            // never inside a migration (restore builds an empty migrated schema
            // and must insert the backup's own merchant presets).
        }

        migrator.registerMigration("v3_template_restore") { db in
            // v1.1 removed templates at the product's request. A later UX
            // iteration explicitly keeps templates as a secondary quick-entry
            // aid, so restore empty tables without touching any ledger rows.
            // Old v1.0 template rows cannot be resurrected after the v2 drop.
            try db.execute(sql: """
                CREATE TABLE templates (
                    id TEXT PRIMARY KEY NOT NULL,
                    name TEXT NOT NULL,
                    type TEXT NOT NULL CHECK (type IN ('expense', 'income')),
                    amount_minor INTEGER CHECK (amount_minor IS NULL OR amount_minor > 0),
                    category_id TEXT REFERENCES categories(id) ON DELETE SET NULL,
                    default_note TEXT,
                    sort_order INTEGER NOT NULL DEFAULT 0,
                    is_active INTEGER NOT NULL DEFAULT 1,
                    created_at TEXT NOT NULL,
                    updated_at TEXT NOT NULL
                );
                CREATE INDEX idx_templates_type_sort ON templates(type, sort_order);

                CREATE TABLE template_tags (
                    template_id TEXT NOT NULL REFERENCES templates(id) ON DELETE CASCADE,
                    tag_id TEXT NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
                    PRIMARY KEY (template_id, tag_id)
                );
                CREATE INDEX idx_template_tags_tag ON template_tags(tag_id);
                """)
        }

        migrator.registerMigration("v4_category_custom_icon") { db in
            // Additive only: existing categories keep their SF Symbol and all
            // historical data. No table is dropped or rebuilt.
            try db.execute(sql: "ALTER TABLE categories ADD COLUMN custom_icon TEXT")
            // Distinguish "never customized" (derive fallback) from an
            // explicit empty favorite list per type.
            try db.execute(sql: """
                CREATE TABLE favorite_category_state (
                    type TEXT PRIMARY KEY NOT NULL CHECK (type IN ('expense', 'income')),
                    is_customized INTEGER NOT NULL DEFAULT 0
                );
                """)
        }

        migrator.registerMigration("v5_manage_metrics") { db in
            // Additive: NULL means legacy defaults; "[]" is an explicit empty
            // top-metrics selection. No existing preference is rewritten.
            try db.execute(sql: "ALTER TABLE app_settings ADD COLUMN metrics_config TEXT")
        }

        migrator.registerMigration("v6_app_language") { db in
            // Additive app preference. NULL means "follow system"; older
            // backups and rows decode to that default without rewriting data.
            try db.execute(sql: "ALTER TABLE app_settings ADD COLUMN language TEXT")
        }

        migrator.registerMigration("v7_multi_currency") { db in
            // Additive snapshots. amount_minor keeps the ORIGINAL amount and
            // original_currency; base_amount_minor is the deliberately converted
            // amount in base_currency. Nothing is dropped or rewritten except
            // the one-time legacy snapshot rows, which exactly equal the old
            // amount because the V1.2 base was CNY and rates were implicitly 1.
            try db.execute(sql: "ALTER TABLE transactions ADD COLUMN original_currency TEXT")
            try db.execute(sql: "ALTER TABLE transactions ADD COLUMN base_currency TEXT")
            try db.execute(sql: "ALTER TABLE transactions ADD COLUMN base_amount_minor INTEGER")
            try db.execute(sql: "ALTER TABLE transactions ADD COLUMN exchange_rate TEXT")
            try db.execute(sql: "ALTER TABLE transactions ADD COLUMN rate_source TEXT")
            try db.execute(sql: "ALTER TABLE transactions ADD COLUMN rate_recorded_at TEXT")
            try db.execute(sql: "ALTER TABLE transactions ADD COLUMN conversion_status TEXT")
            let legacyCurrency = try String.fetchOne(db, sql: "SELECT currency FROM app_settings WHERE id = 1") ?? "CNY"
            try db.execute(sql: """
                UPDATE transactions SET
                    original_currency = ?, base_currency = ?,
                    base_amount_minor = amount_minor,
                    exchange_rate = '1', rate_source = 'legacy',
                    rate_recorded_at = COALESCE(updated_at, created_at),
                    conversion_status = 'converted'
                """, arguments: [legacyCurrency, legacyCurrency])
            try db.execute(sql: """
                CREATE TABLE exchange_rates (
                    id TEXT PRIMARY KEY NOT NULL,
                    base_currency TEXT NOT NULL,
                    currency TEXT NOT NULL,
                    rate TEXT NOT NULL,
                    source TEXT NOT NULL,
                    updated_at TEXT NOT NULL,
                    UNIQUE(base_currency, currency)
                );
                CREATE INDEX idx_exchange_rates_base ON exchange_rates(base_currency, currency);
                CREATE TABLE transaction_rate_history (
                    id TEXT PRIMARY KEY NOT NULL,
                    transaction_id TEXT NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
                    base_currency TEXT NOT NULL,
                    base_amount_minor INTEGER,
                    exchange_rate TEXT,
                    rate_source TEXT,
                    rate_recorded_at TEXT,
                    archived_at TEXT NOT NULL
                );
                CREATE INDEX idx_rate_history_transaction ON transaction_rate_history(transaction_id);
                """)
        }

        return migrator
    }
}
