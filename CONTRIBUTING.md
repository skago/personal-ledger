# Contributing to 账页 / Ledger

> **English** · [简体中文](CONTRIBUTING.zh-CN.md)

Thanks for your interest. Issues and pull requests are welcome. The project is
maintained in spare time, so focused changes with clear notes are easiest to
review.

## Before you start

- Read [ARCHITECTURE.md](ARCHITECTURE.md) for the layers, data invariants and
  common change recipes.
- Read [Development & Testing Conventions](docs/development-testing-conventions.md) before changing UI behavior, amount/date presentation or drilldown navigation.
- Small bug fixes and documentation improvements can go straight to a PR.
  For a larger feature or data-model change, open an issue first so the scope
  and migration impact can be discussed.
- By submitting a contribution you agree that it is provided under the
  project's [MIT License](LICENSE). There is no CLA to sign.

## Development

Requirements: macOS, Xcode 27.2 (the version used for the 1.8.6 build),
iOS 17+ simulator and [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(2.49.1 was used for the checked-in project).

```bash
xcodegen generate
open PersonalLedger.xcodeproj
```

`project.yml` is the source of truth for targets and sources. Do not edit the
generated `PersonalLedger.xcodeproj` by hand; regenerate it. Keep
`DEVELOPMENT_TEAM` empty in committed files. In Xcode, select your own team
locally, or pass `DEVELOPMENT_TEAM=<YOUR_TEAM>` on the command line. Never
commit personal signing identities, provisioning profiles or device UDIDs.

## Tests

```bash
# Unit tests (115 at v1.8.6; includes StoreKit Testing, 10k-row performance baseline)
xcodebuild test -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath .build/DerivedData -only-testing:PersonalLedgerTests \
  CODE_SIGNING_ALLOWED=NO

# UI tests (48 at v1.8.6; uses the isolated -uiTesting data directory)
xcodebuild test -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath .build/DerivedData -only-testing:PersonalLedgerUITests \
  CODE_SIGNING_ALLOWED=NO
```

Run the full simulator suite before a release. UI tests depend on the existing
accessibility identifiers; do not rename them without updating tests. StoreKit
successful-purchase tests use the local `LedgerPro.storekit` configuration.

## Change rules

- **Money stays integer minor units; no binary floating point.** Keep
  `amount_minor` as the original-currency amount and `base_amount_minor` as
  the converted base amount. Never silently count an `unconverted` transaction
  as 1:1 in a total. Use `statisticalBaseMinor` for read-side aggregation.
- **Schema changes are append-only.** Add a new `vN_…` migration in
  `Data/Migrations.swift`, update `currentSchemaVersion`, `LedgerBackup` schema
  expectations, and the schema assertions in tests. Add an old-schema migration
  test and a JSON backup round-trip. Do not modify an existing migration.
- **Backup compatibility matters.** Old ledgers and old backups must still
  restore. Update `Services/BackupService.swift` and its tests with any field
  change.
- **Localization:** add an English value for every new visible string in
  `Resources/Localizable.xcstrings` and keep `Resources/LocalizationFallback.json`
  in sync for dynamic/template strings. Business data is not translated.
- **UI flow:** use the existing back/navigation conventions and keep the
  view's state in SwiftUI with `AppModel.dataDidChange` as the refresh bus.
  Do not add a second architecture layer just for its own sake.
- **Privacy/network:** do not add analytics, tracking or new network calls.
  The app is local-first; The optional StoreKit Pro entitlement check is the only optional Apple service (Pro is not for sale in this version).

## Pull requests

- Keep changes focused; explain what changed, how it was tested, and any
  migration/compatibility impact. Screenshots or a short clip help for UI
  changes.
- Include test updates. If a test could not be run (for example a real device
  UI automation permission issue), say so explicitly.
- Do not commit generated/build artifacts (`dist/`, `build/`, `.build/`),
  personal team IDs or captured user data.
- For API naming and file splits, follow `ARCHITECTURE.md` and prefer small,
  mechanical refactors tested separately from feature changes.
