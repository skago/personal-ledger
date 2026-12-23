# 账页 / Ledger

> **P0–P3 are closed for 1.8.8: all current features are free; Pro is not for sale yet.** P4.0 / P4.0.1 passed independent review; the owner has approved P4.1. **P4.1.1 passed independent review; P4.1.2 monthly review UI (两个入口、相关账单、金额隐藏) is implemented and awaiting independent review. P4.1.3 engineering quality / three-language / privacy / full-regression closure is complete (2026-12-22) and awaits independent review.** See the [P4.1.3 quality report](docs/product/P4.1.3-QUALITY-REPORT.md), [test report](docs/product/P4.1.3-TEST-REPORT.md), [screenshot index](docs/product/P4.1.3-SCREENSHOT-INDEX.md), [P7 release readiness](docs/product/P7-RELEASE-READINESS.md), [P4.1.2 UI implementation](docs/product/P4.1.2-UI-IMPLEMENTATION.md), [P4.1.2 test report](docs/product/P4.1.2-TEST-REPORT.md), [P4.1.1 data engine](docs/product/P4.1.1-DATA-ENGINE.md), [P4.1 implementation plan](docs/product/P4.1-IMPLEMENTATION-PLAN.md), [P2 data-safety report](docs/product/P2-DATA-SAFETY.md), [P3 localization/support report](docs/product/P3-LOCALIZATION-SUPPORT.md) and [interactive prototype](docs/prototypes/p4-financial-review/index.html).

**A local-first personal ledger for iPhone. No account, no ads, no tracking.**
**本地优先的 iPhone 个人记账 App。没有账号、没有广告、没有追踪。**

[简体中文](README.zh-CN.md) · [Privacy Policy](docs/privacy/index.md) · [Support](docs/support/index.md) · [App Store submission pack](docs/app-store/README.md) · [Release readiness](docs/product/P7-RELEASE-READINESS.md) · [Changelog](CHANGELOG.md) · [Docs](docs/README.md) · [Architecture](ARCHITECTURE.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [MIT License](LICENSE)

> **Release status (2026-12-22): not yet available.** This is the **1.8.8 (Build 21)** release candidate, database schema v7. There is no public App Store or TestFlight listing yet, so there is no download link below. P4.1.3 local-simulator verification passed; P7 remains **NO-GO for submission** until the owner actions in [P7-OWNER-ACTIONS.md](docs/product/P7-OWNER-ACTIONS.md) are complete. The repository, Xcode project and target are still named `Personal Ledger`; the user-visible app name is 账页 / Ledger.

<p align="center">
  <a href="docs/screenshots/app-store/"><img src="docs/screenshots/app-store/01-ledger-home.png" width="250" alt="Ledger 1.8.6 home screen"></a>
  <a href="docs/screenshots/app-store/"><img src="docs/screenshots/app-store/02-one-page-entry.png" width="250" alt="Ledger 1.8.6 one-page quick entry"></a>
  <a href="docs/screenshots/app-store/"><img src="docs/screenshots/app-store/03-category-pie.png" width="250" alt="Ledger 1.8.6 category pie chart"></a>
</p>
<p align="center"><sub>Current UI · iPhone 17 Pro simulator · isolated demo data · <a href="docs/screenshots/v1.8.8/">P3 trilingual screenshots</a> · <a href="docs/screenshots/app-store/">older App Store set</a></sub></p>

## Why local-first

The ledger stays on this device by default. No account, no ads, no analytics or tracking SDK, no developer server, no CloudKit, and no business network request. Data leaves the app sandbox only when you export it or turn on a backup to a folder you choose.

Automatic backup is a **snapshot**, not cloud sync: full JSON backups and compressed `.plbackup` snapshots can be restored; when you choose an iCloud Drive or third-party folder, syncing and storage belong to iOS and your own cloud account. No developer server receives your ledger.

App Lock (Face ID / Touch ID / device passcode) is an iOS-authenticated UI gate, **not database encryption**. JSON and `.plbackup` backups are plaintext (compression is not encryption); the app relies on the iOS app sandbox and device data protection. Read the [Privacy Policy](docs/privacy/index.md) and [Security Policy](SECURITY.md) for the full boundaries.

## Features

- **One-page quick entry** — income/expense, an amount keypad that supports + and − expressions, a category picker with favourite/recent shortcuts, wheel date picker, tags, merchant and note. Opening Add starts with the amount, not a separate category-first page.
- **Ledger** — mixed income/expense timeline; year, quarter, month, week and custom ranges; day/week/month/quarter/year grouping.
- **Charts** — income/expense line-and-point trend; tap a bucket to focus totals and details. The always-visible **pie-chart button** at top right opens category statistics directly (it is not a More menu). Category statistics always show a chart with a visible Bar / Pie switch: the pie is a draggable rotatable ring with a six-o’clock pointer, the center always shows the total, and the selected category’s share, amount and detail link sit beneath; the bar view is an amount-ranked list with colored progress bars whose rows open that category’s transactions directly.
- **Category chart colors** — each category prefers its configured color. When colors collide in the current chart, amount order decides who keeps it and unused fallback palette colors are assigned. Colors distinguish categories, not income/expense.
- **Search** — keyword, type, category, tag and amount bounds; filter state survives detail navigation; paginated results.
- **Multi-currency** — ISO 4217 transaction currencies, per-currency decimal places, manual exchange-rate snapshots, saved rates, explicitly unconverted amounts and base-currency changes (schema v7). **Transaction-currency input is hidden by default**; enable it under Me → Currency & rates → “Show transaction currency when recording”. Until then new entries use the base currency.
- **Data and backup (free)** — full JSON export and full-replace restore; custom scoped backups and selective merge (same-ID rows skipped by default, with optional overwrite); `.plbackup` compressed snapshot restore. A full backup includes categories, tags, favourite configuration, settings, rates and category icons. Scope merge requires the same base currency and schema v7 backups, and resolves duplicates by transaction ID.
- **Safety copies and rollback (1.8.7)** — restore or import first writes a new safety copy; Data Management → Safety copies lists them with size, readable count, date range and details, and supports export, restore-from-copy and confirmed deletion. Corrupt files are isolated; old copies are never auto-deleted. Safety copies live only in this app sandbox and are not an independent backup.
- **CSV export / import (1.8.7, free)** — export keeps original / base amounts, currencies, historical rate snapshot and unconverted state; import offers field mapping, explicit default-currency confirmation, row-numbered errors, preview counts, certain-vs-suspected duplicate control, preserved record IDs, a pre-import safety copy and one atomic transaction. CSV is for readable migration, not a full application backup.
- **In-app backup reminder (1.8.7)** — a non-blocking Data Management card only, default 30 days (7 / 30 / 90 / off), 7-day snooze, direct export button. Local snapshots, CSV, scoped backups and safety copies do not count; no notification permission or remote push is requested.
- **Automatic backup (free)** — optional compressed snapshots to this device, iCloud Drive or another folder chosen with the system Files picker; retain the latest 5 / 10 / 20; coalesced saves and a manual “Back Up Now”. These are snapshots, not multi-device sync.
- **App Lock** — require Face ID, Touch ID or the device passcode when opening the app; lock immediately or after 1 / 5 minutes in the background; cover ledger content in the App Switcher. This is not an app-specific PIN and does not encrypt the database.
- **Language** — switch the interface between Simplified Chinese and English immediately; dates and numbers follow the locale. User data (including seeded category names) is not machine-translated.
- **Me** — customize 1–4 headline metrics; customize categories, tags, favourite merchants and photo category icons; restore display defaults without deleting business data.
- **All current features are free; one-time Pro is reserved for future additions** — entry, ledger, search, income/expense and category charts, manual multi-currency, full JSON backup/restore, scoped backup and selective merge, automatic backup, custom category icons, headline metrics, App Lock, language and appearance are all free. Pro is a one-time purchase, not a subscription; there is no approved, accepted Pro-only benefit yet, so **Pro is not for sale** and no purchasable product is shown in this release.

## Download and release status

| Channel | Current status |
| --- | --- |
| App Store | **Not listed yet**; there is no store link. Only a real link will be added when one exists. |
| TestFlight | **Not open yet**; no public invite link. |
| GitHub Releases | Records version notes and tags; does not distribute an installable iOS build. Build from source in Xcode. |
| Source | [github.com/skago/personal-ledger](https://github.com/skago/personal-ledger) |

Current version: **1.8.8 (Build 21)**. 1.8.8 includes the P3 trilingual / support work and P3.6 accessibility and copy fixes on the 1.8.7 free baseline. All current features remain free; Pro is kept for a future approved benefit and is not for sale. P4.0 / P4.0.1 add no Swift feature, paywall or schema change. See the [changelog](CHANGELOG.md) and [P4.0 / P4.0.1 decisions](docs/product/P4.0-DECISIONS.md).

> Device/store status: before this round, v1.8.3 (Build 16) was installed over the previous build on a physical iPhone 15 Pro and its version, ledger and crash logs were checked. A read-only recheck on 2026-12-20 found the device still on v1.8.3 (16); the copied `ledger.sqlite` still had 9,059 transactions / 163 categories and SHA-256 `39c753bc…728319`. Nothing wrote to the real ledger, and the temporary copy was deleted after checking. **Physical-device 1.8.8 acceptance has not been done**; the recent device acceptance did not include full UI automation, and real App Store Connect / StoreKit Sandbox purchases are **not verified**. The simulator regression baseline is below.

## Requirements and build

- macOS with **Xcode 27.2**, an iOS 17+ simulator; [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.49.1.
- SwiftPM dependencies: GRDB 7.12.1 and ZIPFoundation 0.9.21 (used by the legacy XLSX reader, which has no current user-facing entry).

```bash
git clone https://github.com/skago/personal-ledger.git
cd personal-ledger
xcodegen generate
open PersonalLedger.xcodeproj
```

`project.yml` is the source of truth for sources, resources and settings; re-run `xcodegen generate` after adding/removing files. Choose a simulator and run the **PersonalLedger** scheme. For a real iPhone, select your own Development Team in Xcode: `DEVELOPMENT_TEAM` is intentionally empty in the repository. Change `PRODUCT_BUNDLE_IDENTIFIER` if `com.personalledger.ios` is already registered to someone else on your team. Never commit your Team ID, profiles or device identifiers.

```bash
# Simulator-only build
xcodebuild build -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath .build/DerivedData CODE_SIGNING_ALLOWED=NO
```

## Tests

The 2026-12-23 post-review simulator baseline is **263 unit tests + 88 UI test methods**, all passing across the main run and the focused / matrix / device runs (see the [P4.1.3 test report](docs/product/P4.1.3-TEST-REPORT.md) and [review-fix report](docs/product/P4.1.3-REVIEW-FIX.md)). UI tests use an isolated temporary database and test preferences via `-uiTesting` and do not touch a real ledger; automatic-backup and App Lock preferences also use a separate suite. P4.0 / P4.0.1 are documentation + HTML prototype only and did not re-run these tests. See the [development/testing conventions](docs/development-testing-conventions.md) and [product release audit](docs/product/RELEASE.md) for the baseline and device work still pending. `PrivacyManifestTests` checks the privacy manifest bundled in the app.

```bash
# Unit tests (iPhone 17, iOS 26.2)
xcodebuild test -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.2' \
  -derivedDataPath .build/DerivedData -only-testing:PersonalLedgerTests \
  CODE_SIGNING_ALLOWED=NO

# UI tests (iPhone 17 Pro, iOS 26.5)
xcodebuild test -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -derivedDataPath .build/DerivedData -only-testing:PersonalLedgerUITests \
  CODE_SIGNING_ALLOWED=NO
```

Simulator full UI tests have long used iPhone 17 Pro (iOS 26.5) and unit tests use iPhone 17 (iOS 26.2). `.github/workflows/ci.yml` runs `xcodegen generate` and the unit suite on push/PR. The prior hosted v1.8.5 run on 2026-12-20 (Xcode 26.6, iOS 26.2 simulator, `-testLanguage zh-Hans -testRegion CN`) passed 110 tests: <https://github.com/skago/personal-ledger/actions/runs/50591263475>. v1.8.6 is local-only and was not pushed, so it has no hosted run. Real-device UI testing also requires enabling UI Automation in iPhone Settings → Developer and keeping the device unlocked. Earlier attempts hit XCTest runner handshake code 74 / auto-lock, so simulator results are not presented as physical-device UI verification.

## Technical structure

```text
Features / Components  →  AppModel / AppRouter  →  Data / Services  →  Domain  →  SQLite (GRDB)
```

Personal data lives in a local SQLite database (`ledger.sqlite`, schema v7) inside the app sandbox; a full backup contains the ledger, settings, icons and exchange-rate history. There is no account, developer server, CloudKit, advertising/analytics SDK or business network request. StoreKit is used only for the optional Pro entitlement check; this version does not offer Pro or load a product. Automatic-backup writes happen only in the destination the user chooses.

See **[ARCHITECTURE.md](ARCHITECTURE.md)** for the file map, data flow, database invariants and change recipes; the interaction spec through v1.3 is in [UX Interaction Specification V1.3](docs/ux-interaction-spec-v1.3.md); v1.4 additions are in [Automatic Backup and App Lock](docs/auto-backup-and-app-lock.md); scoped backup/merge is described in [Custom Backup and Merge Restore](docs/custom-backup-and-merge-restore.md).

## Privacy and security

- No account, ads/tracking SDK, developer server, CloudKit or business network request. Data stays on this device by default.
- Backups are written only after a user action; JSON / `.plbackup` are still plaintext data (compression is not encryption). iCloud Drive or a third-party folder is governed by that provider and your account.
- App Lock is an iOS device-authentication UI gate and **does not encrypt `ledger.sqlite`**. See [SECURITY.md](SECURITY.md) for the threat model and private vulnerability reporting. Do not post real ledger content or device identifiers in a public issue.
- The category-by-category required-reason API audit is in the [privacy manifest audit](docs/app-store/privacy-manifest-audit.md). The current privacy-label recommendation is “Data Not Collected”, but the final answer is whatever you confirm and enter in App Store Connect.

## Known limitations

- iOS 17+, iPhone only (`TARGETED_DEVICE_FAMILY = 1`), no iPad/Mac app; schema v7.
- **Exchange rates are manual**; the app does not fetch them. A future provider interface is reserved in `Domain/CurrencyModels.swift`.
- **No cloud sync or account system.** Automatic backup is a snapshot, not multi-device merge; folder backup relies on the system Files picker and provider compatibility needs checking on a real device.
- Legacy CSV/XLSX import and CSV export code/tests remain for compatibility but have **no current user-facing entry**. Manual export today is the full JSON backup and custom scoped backups.
- Selective merge requires the backup and current ledger to use the same base currency and only supports schema v7 backups; older backups need Full Replace. Duplicates are resolved by transaction ID, not guessed by amount/date.
- The interface switches languages immediately; user data (including seeded category names) is not automatically translated.
- **No App Store / TestFlight listing yet**; real App Store/Sandbox purchases and the latest real-device UI automation remain unverified. App Review still needs the owner to complete account, product, China filing and submission actions.
- Data safety: do not uninstall the main app or wipe a real ledger for testing. UI tests use only their isolated `-uiTesting` database.

## Documentation

- [Privacy Policy](docs/privacy/index.md) · [隐私政策](docs/privacy/zh-Hans/index.md) · [Support](docs/support/index.md) · [支持](docs/support/zh-Hans/index.md)
- [App Store submission pack](docs/app-store/README.md) · [Product release audit](docs/product/RELEASE.md) · [Marketing kit](docs/marketing/README.md)
- [Docs index](docs/README.md) · [Architecture](ARCHITECTURE.md) · [Changelog](CHANGELOG.md) · [Development / testing conventions](docs/development-testing-conventions.md)

The public site is live (GitHub Pages; all five URLs returned 200 on 2026-12-20): <https://skago.github.io/personal-ledger/>; privacy <https://skago.github.io/personal-ledger/privacy/>; support <https://skago.github.io/personal-ledger/support/>.

## Contributing and license

Issues and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) before starting; keep changes focused, run the affected tests, and preserve backward compatibility for database and backups.

**License:** [MIT](LICENSE) © 2026 skago. You may use, modify and redistribute the code, including commercially, provided the copyright and license notice are retained.
