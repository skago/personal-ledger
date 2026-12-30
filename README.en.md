# Community Ledger

[简体中文](README.md) · [Developer guide](docs/DEVELOPMENT.md) · [Contributing](CONTRIBUTING.md)

An iPhone expense tracker that keeps your ledger on your device. Record income and expenses, organize categories and tags, search transactions, and explore trends without an account. The interface supports English, Simplified Chinese and Traditional Chinese.

| Transactions | Quick entry | Charts | Settings |
| :---: | :---: | :---: | :---: |
| [![Transactions](docs/screenshots/01-details.png)](docs/screenshots/01-details.png) | [![Quick entry](docs/screenshots/02-quick-entry.png)](docs/screenshots/02-quick-entry.png) | [![Charts](docs/screenshots/03-charts.png)](docs/screenshots/03-charts.png) | [![Settings](docs/screenshots/04-account.png)](docs/screenshots/04-account.png) |

iPhone 17e simulator · iOS 26.5 · Sample data in Simplified Chinese. Select an image to enlarge it.

## First run

1. Open [PersonalLedger.xcodeproj](PersonalLedger.xcodeproj) in Xcode. We recommend Xcode 27.2. Earlier versions have not been verified. Let Swift Package Manager resolve the two public dependencies. XcodeGen is only needed to regenerate the project.
2. Select the **PersonalLedger** scheme and an iPhone simulator running iOS 17 or later. Press ⌘R.
3. Record a sample breakfast expense. Search for its note and check the spending chart for the same period. Use ⌘U to run tests on a disposable simulator.

Before installing on a phone, [set up your own identifiers and signing](docs/DEVELOPMENT.md#identity) to avoid replacing another installation.

## Protect your ledger

Use CSV for spreadsheets. For a device transfer, manually export a full JSON backup and keep it outside the app. Automatic backups use `.plbackup`. **A full restore replaces the current ledger.** Preview a selective merge to bring in only some transactions. Check your exported copy before uninstalling. Both JSON and compressed backups are unencrypted.

[Report issues](https://github.com/skago/personal-ledger/issues) using synthetic examples. Keep real financial records private. The [MIT license](LICENSE) permits modification and redistribution with the copyright and license notices intact. See [Contributing](CONTRIBUTING.md) for dependencies and release guidance.
