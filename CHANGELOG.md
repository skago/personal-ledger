# Changelog

> **English** · [简体中文](CHANGELOG.zh-CN.md)

All notable user-visible changes to Personal Ledger. Version numbers follow
`MARKETING_VERSION` in `project.yml`; database schema versions are called out
separately.

## 1.4.0 — 2026-12-17

- Automatic backups: optional compressed full snapshots to this device, iCloud Drive or a folder chosen through the system Files picker. Device-local bookmarks, coalesced data-change triggers, foreground catch-up, BGAppRefresh, retention of 5/10/20 backups and a manual “Back Up Now” action.
- Backup format: automatic `.plbackup` files use a `PLB1` header and zlib-compressed JSON. Existing JSON restore remains compatible; restore accepts both formats. No database schema change (still v7).
- App Lock: optional system authentication (Face ID / Touch ID / iPhone passcode) when opening the app, immediate or 1/5-minute background relock, and an App Switcher privacy shield. Not an app-specific PIN and not database encryption.
- Documentation, Chinese/English localization, and tests: 93 unit tests + 36 UI tests on iOS Simulator.

## 1.3.0 — 2026-12-17

- Ledger: five time spans (year / quarter / month / week / custom), a compact
  quick-span menu next to the date button, and grouping/filter fixes.
- Analytics: revenue/expense line-and-point trend, five shared ranges,
  category type legend, signed amounts, and a separate "not converted" bucket.
- Entry: back arrow instead of cancel, Tab bar remains visible, customizable
  top metrics (1–4), per-currency decimal places and manual exchange rates.
- Localization: system / 简体中文 / English with immediate language switching.
- Currency (schema v7): original and base amounts stored separately, manual
  exchange-rate snapshots, saved rates, safe base-currency migration, history
  table, and explicit unconverted totals (never counted 1:1).
- Data: JSON-only backup/restore UI, including exchange rates and transaction
  rate history; CSV/XLSX UI entry points removed, compatibility code retained.
- Settings: "Restore Default Settings" resets display preferences only and
  preserves ledger data, icons and currencies.
- Tests: 83 unit tests + 33 UI tests on iOS Simulator.

## 1.2.0 — 2026-12-17

- Flexible five-span ledger time navigation, redesigned analytics flow,
  favorite categories, custom category icons, rewrote About and tip UX,
  StoreKit Testing-based tipping, schema v4.

## 1.1.0

- Unified navigation, ledger-focused search/filter flow, favorite categories
  and initial app polish.

## 1.0.0

- Initial local-first ledger release for iPhone.
