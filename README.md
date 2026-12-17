# Personal Ledger

**Simple. Private. Yours.** A local-first personal ledger for iPhone. No account, no ads, no tracking, no cloud upload — your records stay on your device.

[简体中文](README.zh-CN.md) · [Docs](docs/README.md) · [Architecture](ARCHITECTURE.md) · [UX specification V1.3](docs/ux-interaction-spec-v1.3.md) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [MIT License](LICENSE)

<p align="center">
  <img src="docs/screenshots/feature-tour.gif" width="340" alt="Animated tour of Personal Ledger: ledger, five time spans, quick time-span menu, analytics, category picker, entry keypad, multi-currency, search, metrics, and language switching">
</p>

*A 16-second tour of the main features · [static home screen](docs/screenshots/home-v1.3.png)*

## Highlights

- **Fast entry on one page** — expense/income, four-column category grid, amount keypad with a Decimal expression calculator, wheel date picker, tags, merchant and note.
- **Ledger** — mixed income/expense timeline; year, quarter, month, week and custom ranges with a compact quick menu; day/week/month/quarter/year grouping.
- **Analytics** — income and expense line-and-point trend, tap a bucket to focus totals/details/category breakdown, sortable detail list, category type legend, bar and pie views.
- **Search** — keyword, type, category, tag and amount filters, saved filter state across navigation, and paginated results.
- **Multi-currency** — ISO 4217 transaction currencies, per-currency decimal places, manual exchange-rate snapshots, saved rates, explicit unconverted amounts and safe base-currency migration (schema v7).
- **Your data** — JSON full backup/restore with validation and atomic replacement; custom category icons; favorites; merchant presets.
- **In your language** — 简体中文 / English with immediate switching; dates and numbers follow the locale.
- **Customizable** — choose the top metrics on Me (1–4), restore display defaults without deleting data.
- **Optional tipping** — four StoreKit consumable tips. Tips unlock nothing; every feature works without paying.

## Requirements

- iOS 17.0 or later; built for iPhone.
- macOS with **Xcode 27.2** (the toolchain used for 1.3.0) and the iOS simulator runtime.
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

As of 1.3.0, the iOS Simulator suite passes **83 unit tests + 33 UI tests**. The UI tests use an isolated temporary database via the `-uiTesting` launch arguments and do not touch a real ledger.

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

Personal data lives in a local SQLite database (`ledger.sqlite`, schema v7) in the app sandbox; a JSON backup contains all records, settings, icons and exchange-rate history. No server or analytics SDK is involved. The only optional external service is StoreKit; it is only queried when the user opens the tip page.

See **[ARCHITECTURE.md](ARCHITECTURE.md)** for the file map, data flow, database invariants, common change recipes and known structural debt. The public UX rules are in [UX Interaction Specification V1.3](docs/ux-interaction-spec-v1.3.md).

### Privacy and security

- No account, no ads, no analytics/tracking SDK, no business network request.
- Ledger entries stay on the device and are protected by the iOS app sandbox and device data protection. The app does not add separate database encryption; JSON exports and backups are plaintext files and should be stored carefully.
- See [SECURITY.md](SECURITY.md) for the security model and how to report a vulnerability privately.

## Status and limitations

- This repository corresponds to **1.3.0 (Build 5)**, database schema v7.
- Exchange rates are **manual only**; the app does not fetch rates automatically and makes no network request at launch. A future provider interface is reserved in `Domain/CurrencyModels.swift`.
- Legacy CSV/XLSX import and CSV export implementation and tests remain for compatibility, but they have no current user-facing entry points.
- There is no cloud sync, account system or App Store/TestFlight listing yet. Real App Store/Sandbox purchases and physical-device UI automation have not been fully verified.

## Contributing and license

Issues and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) before starting; the short version: keep changes focused, run the tests, and preserve backward compatibility for database backups.

**License:** [MIT](LICENSE) © 2026 skago. You may use, modify and redistribute the code, including commercially, provided the copyright and license notice are retained.
