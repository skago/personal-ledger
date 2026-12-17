# Custom Backup and Merge Restore (v1.5.0)

> **English** · [简体中文](custom-backup-and-merge-restore.zh-CN.md)

This note covers the scoped custom export and selective merge restore added
in 1.5.0. The database schema is still v7. Full backups from 1.4.0 remain
valid and restore through the existing Full Replace path.

## Custom export (format_version 2)

From **Me → Data management → Export custom backup…**, filter by:

- **Date range** — optional inclusive start/end dates.
- **Income / expense type** — all, expenses only, or income only.
- **Categories** — all, or multi-select leaf categories. Selecting a top-level
  category includes its direct subcategories, matching ledger search semantics.

The screen shows a live preview before export: transactions, income/expense
totals, date span, and referenced category/tag counts. A zero-result filter
cannot export.

A custom backup contains only the selected transactions and the records they
need:

- the selected categories, their ancestors, and the two required system
  categories;
- referenced tags and transaction-tag links;
- category icon payloads for included categories;
- referenced import batches and transaction rate history.

It does **not** carry user preferences, favorites, merchant presets, templates,
exchange-rate presets, or unreferenced categories/tags/icons. The structurally
required `app_settings` field is a neutral placeholder (system defaults and
only the base currency); merge never applies it. The file records its original
filter in `export_scope` and is marked `format_version = 2`.
`BackupService.validate` validates the scope and the usual counts/references.

Format 2 is deliberate: older App versions only accept format 1 and will
refuse it rather than treating a subset as a complete backup and wiping the
rest of a ledger.

## Restore

After choosing a backup file, its summary shows whether it is a full or
scoped backup. A format 1 complete backup offers two methods:

### Full Replace (existing behaviour)

Available only for format 1 complete backups. It replaces the whole database
with the backup. A v2 scoped backup is rejected by this path with a clear
message; use Selective Merge instead. Full Replace still creates the automatic
pre-restore safety copy and validates in a temporary database before the
atomic swap.

### Selective Merge

Available for format 1 complete backups and format 2 scoped backups. The user
can further choose dates, type and categories inside the restore screen. The
preview shows:

- transactions in range, to add, to overwrite, and to skip;
- new categories, tags and import batches;
- selected income/expense totals and any unconverted rows.

Merge rules:

- **Existing same-ID transactions are skipped by default.** An opt-in toggle
  (“Overwrite same-ID records with the backup”) switches to overwriting those
  rows from the backup. Transactions not in the backup are never deleted.
- **Data outside the selected range is never changed.** All app settings,
  favorites, merchant presets, templates, exchange-rate presets and other
  out-of-scope data stay as they are.
- Missing categories are resolved in this order: same ID → same
  type + category path → create new. Missing tags are matched by ID, then
  case-insensitive name, then created. Missing import batches and referenced
  transaction rate-history rows are inserted as needed.
- The backup and current ledger must use the **same base currency**;
  otherwise merging is stopped (different base amounts must not be mixed). Use
  Full Replace or a same-currency backup.
- Selective merge supports schema v7 backups only. Older backups should be
  opened with Full Replace to upgrade them.
- Conflict detection is by transaction ID only; no heuristic duplicate
  detection by date/amount is applied.
- Merge validates first, writes a complete safety backup, then runs all
  inserts/updates in one transaction. On error the transaction rolls back and
  the current ledger is unchanged.

The automatic backup feature remains full-scope (format 1): it is disaster
recovery, not a partial sync.

## Verification

At 1.5.0: 100 unit tests + 37 UI Simulator tests. New coverage includes scoped
filtering and reference closure, v2 rejection by Full Replace, merge preview
and skip/overwrite policy, no deletion outside the range, settings unchanged,
missing category/tag creation, base-currency guard, and date/type/category
scope filtering of merge input.
