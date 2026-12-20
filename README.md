# Personal Ledger

**Simple. Private. Yours.** A local-first personal ledger for iPhone. No account, no ads, no tracking — your records stay on this device unless you explicitly turn on a backup to a folder you choose.

[简体中文](README.zh-CN.md) · [Docs](docs/README.md) · [Architecture](ARCHITECTURE.md) · [UX specification V1.3](docs/ux-interaction-spec-v1.3.md) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [MIT License](LICENSE)

<p align="center">
  <img src="docs/screenshots/feature-tour.gif" width="340" alt="Animated tour of Personal Ledger: ledger, time spans, analytics, entry, multi-currency, search, automatic backup, app lock, and language switching">
</p>

*A 20-second tour of the main features · [static home screen](docs/screenshots/home-v1.3.png)*

## Highlights

- **Fast entry on one page** — income/expense, amount keypad with a Decimal expression calculator, a category-picker sheet, favourite/recent shortcuts, wheel date picker, tags, merchant and note.
- **Ledger** — mixed income/expense timeline; year, quarter, month, week and custom ranges with width-adaptive horizontal span shortcuts and an overflow menu; day/week/month/quarter/year grouping.
- **Analytics** — income and expense line-and-point trend, tap a bucket to focus totals/details, sortable detail list; full category statistics open from the always-visible top-right More menu in a dedicated sheet with type/level switches, legend, bar and pie views.
- **Search** — keyword, type, category, tag and amount filters, saved filter state across navigation, and paginated results.
- **Multi-currency** — ISO 4217 transaction currencies, per-currency decimal places, manual exchange-rate snapshots, saved rates, explicit unconverted amounts and safe base-currency migration (schema v7).
- **Your data** — JSON full backup/restore with validation and atomic replacement; custom category icons; favorites; merchant presets.
- **Automatic backups** — optional compressed snapshots to this device, iCloud Drive or another folder exposed by the system Files picker, with 5/10/20-backup retention, coalesced saves and a manual “Back Up Now” action. Restore accepts both JSON and `.plbackup`.
- **Custom export and selective restore** — export only a date range, one income/expense type or selected categories as a scoped backup (v2). With any backup, choose a range and either merge it into the current ledger (same-ID rows skipped by default, optional overwrite) or use the complete backup’s Full Replace path. Merge never deletes data outside the range or changes app settings.
- **App Lock** — require Face ID, Touch ID or the iPhone passcode when opening the app; lock immediately or after 1 or 5 minutes in the background; hide ledger content from the App Switcher. This uses iOS device authentication, not a separate app PIN.
- **In your language** — 简体中文 / English with immediate switching; dates and numbers follow the locale.
- **Customizable** — choose the top metrics on Me (1–4), restore display defaults without deleting data.
- **Optional tipping** — four StoreKit consumable tips. Tips unlock nothing; every feature works without paying.

## Requirements

- iOS 17.0 or later; built for iPhone.
- macOS with **Xcode 27.2** (the toolchain used for 1.6.0) and the iOS simulator runtime.
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.49.1 to generate the Xcode project from `project.yml`.
- Swift Package dependencies are resolved by Xcode: GRDB 7.12.1, ZIPFoundation (XLSX reader).

## Build and run

```bash
git clone https://github.com/skago/personal-ledger.git
cd personal-ledger
xcodegen generate
open PersonalLedger.xcodeproj
```

Choose a simulator and run the **PersonalLedger** scheme. `project.yml` is the source of truth for sources, resources and settings; re-run `xcodegen generate` after adding/removing files. The generated `PersonalLedger.xcodeproj` is committed for convenience.

For a simulator-only build from the command line:

```bash
xcodebuild build -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath .build/DerivedData CODE_SIGNING_ALLOWED=NO
```

For a real iPhone, select your own Development Team in Xcode (or pass `DEVELOPMENT_TEAM=<YOUR_TEAM> CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates` to xcodebuild). `DEVELOPMENT_TEAM` is intentionally empty in the repository. Change `PRODUCT_BUNDLE_IDENTIFIER` if `com.personalledger.ios` is already registered to someone else on your team. Never commit your Team ID, profiles or device identifiers.

## Tests

The current iOS Simulator suite passes **108 unit tests + 46 UI tests** (41 functional flows and 5 performance flows). The UI tests use an isolated temporary database via the `-uiTesting` launch arguments and do not touch a real ledger; automatic-backup and app-lock preferences also use an isolated test suite. See the [V1.6 Performance & UX report](docs/performance-and-ux-report-v1.6.md) for measured baselines and remaining device work.

```bash
# Unit tests (includes StoreKit Testing, performance baseline and migration/backup tests)
xcodebuild test -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath .build/DerivedData -only-testing:PersonalLedgerTests \
  CODE_SIGNING_ALLOWED=NO

# UI tests
xcodebuild test -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath .build/DerivedData -only-testing:PersonalLedgerUITests \
  CODE_SIGNING_ALLOWED=NO
```

Real-device UI testing also requires enabling **UI Automation** in iPhone Settings → Developer and an unlocked device. Our test device had an XCTest runner handshake issue (code 74), so physical-device UI automation is not claimed to work out of the box; the simulator suite is the project’s CI baseline.

## Technical structure

The app is a small SwiftUI + Observation project with one dependency direction:

```text
Features / Components  →  AppModel / AppRouter  →  Data / Services  →  Domain  →  SQLite (GRDB)
```

Personal data lives in a local SQLite database (`ledger.sqlite`, schema v7) in the app sandbox; a backup contains all records, settings, icons and exchange-rate history. There is no server, CloudKit or analytics SDK, and the app makes no business network request. If Automatic Backup is enabled, files are written only to this device or to the folder chosen through the system Files picker (iCloud Drive or another provider); sync is handled by iOS and the provider. StoreKit is queried only when the user opens the tip page.

See **[ARCHITECTURE.md](ARCHITECTURE.md)** for the file map, data flow, database invariants, common change recipes and known structural debt. The full interaction spec through v1.3 is in [UX Interaction Specification V1.3](docs/ux-interaction-spec-v1.3.md); the v1.4 additions are covered in [Automatic Backup and App Lock](docs/auto-backup-and-app-lock.md); selective backup/restore is described in [Custom Backup and Merge Restore](docs/custom-backup-and-merge-restore.md).

### Privacy and security

- No account, no ads, no analytics/tracking SDK, no developer server, no CloudKit and no business network request.
- Ledger entries stay on the device and are protected by the iOS app sandbox and device data protection. The app does not add separate database encryption. JSON exports and compressed `.plbackup` files are still plaintext data (compression is not encryption); iCloud Drive or a third-party folder is governed by that provider and your account.
- App Lock is an iOS device-authentication UI gate. It does not encrypt `ledger.sqlite`; see [SECURITY.md](SECURITY.md) for the threat model and how to report a vulnerability privately.

## Status and limitations

- This repository corresponds to **1.8.3 (Build 16)**, database schema v7. V1.8.0 unified amount/date presentation, restored category-statistics drilldown return state, added long-range trend expansion, badged built-in categories, made the entry currency field opt-in, and split top-metric options into shown/not shown. V1.8.1 aligned the Analytics date strip with Ledger. V1.8.3 makes category-chart colors category-specific and collision-safe (category colors first, unused palette colors for duplicates) instead of two income/expense tints. V1.8.2 followed the supplied 随手记 interaction: the pie rotates under a fixed pointer with the total at its center and the selected category/amount beneath; the bar mode is a ranked colored-progress-bar list whose rows open details directly. V1.7.0 refined the bookkeeping-first Home and V1.7.1 made quick entry a one-page workspace; V1.6.1 fixed a real-device Swift Charts crash; see the [V1.6.1 real-device acceptance report](docs/v1.6.1-device-acceptance-report.md) and the [development/testing conventions](docs/development-testing-conventions.md).
- Exchange rates are **manual only**; the app does not fetch rates automatically and makes no network request at launch. A future provider interface is reserved in `Domain/CurrencyModels.swift`.
- Legacy CSV/XLSX import and CSV export implementation and tests remain for compatibility, but they have no current user-facing entry points.
- There is no cloud sync or account system; automatic backups are snapshots, not multi-device merging. Folder backup uses the system Files picker (iCloud Drive or a third-party provider); compatibility with every provider should be checked on a real device.
- Selective Merge requires the backup and current ledger to use the same base currency, and only supports schema v7 backups. Older backups should be upgraded with Full Replace. Merge conflict detection is by transaction ID; it does not guess duplicates by amount/date.
- There is no App Store/TestFlight listing yet. Real App Store/Sandbox purchases and physical-device UI automation have not been fully verified.

## Contributing and license

Issues and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) before starting; the short version: keep changes focused, run the tests, and preserve backward compatibility for database backups.

**License:** [MIT](LICENSE) © 2026 skago. You may use, modify and redistribute the code, including commercially, provided the copyright and license notice are retained.
