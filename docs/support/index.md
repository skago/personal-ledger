---
layout: default
title: Support
description: Support for 账页 / Ledger, a local-first personal ledger for iPhone.
lang: en
---

# Support

<p class="small"><a href="{{ '/support/zh-Hans/' | relative_url }}" lang="zh-Hans">简体中文</a> · <a href="{{ '/support/zh-Hant/' | relative_url }}" lang="zh-Hant">繁體中文</a> · <a href="{{ '/privacy/' | relative_url }}">Privacy Policy</a></p>

账页 / Ledger is a spare-time project developed by one person. Chinese and English reports are welcome. This page covers the fastest ways to get an answer and the questions people ask most.

Current version: **账页 / Ledger 1.8.8 (Build 21)** · Last updated **23 December 2026**.

## Contact

- **Bug or feature request:** [open an issue](https://github.com/skago/personal-ledger/issues/new/choose). The templates ask for the app version and reproduction steps.
- **General question or idea:** [GitHub Discussions](https://github.com/skago/personal-ledger/discussions).
- **Security issue:** use the [private security advisory flow](https://github.com/skago/personal-ledger/security/advisories/new), not a public issue.

Please include the app version (Me → About), iOS version, the steps you took, what you expected and what happened. Please do **not** post a real ledger, backup, export, Apple Account details, device identifiers or signing credentials. A small synthetic example is enough. Replies are best effort; there is no guaranteed response time.

## Frequently asked questions

### Is there an account or a login?

No. The app opens directly to a local ledger and asks for no account. There is no developer server or cloud account to sign in to.

### Does the app sync my data between devices?

No. There is **no cloud sync**. You can optionally have automatic backups written to a folder in iCloud Drive or another provider through the Files picker, but those are file snapshots: there is no account-based merge, conflict resolution or live sync between devices. Copying or restoring a backup is a manual action.

### How do I back up and restore?

Me → Data management:

- **Export full JSON backup** writes a readable full backup through the system file exporter. This is free.
- **Restore from backup** accepts JSON and `.plbackup`; full replacement from a full backup is free.
- **Custom export** (scoped by date, type or category), **selective merge** and **Automatic Backup** are also free.
- **Automatic Backup** writes compressed `.plbackup` snapshots to this device or a folder you choose after you enable it, keeping the most recent 5, 10 or 20 snapshots as configured.

Backups are plaintext (compressed backups are not encrypted). Keep them somewhere safe.

### How do I delete all of my data?

To remove everything stored inside the app on this iPhone, delete the app. That removes the local ledger database, settings, local automatic backups and stored category icons. JSON exports and backups in iCloud Drive, on your Mac or in another folder remain until you delete them yourself in the Files app or that provider. The [privacy policy]({{ '/privacy/' | relative_url }}) explains the boundaries.

### Is the ledger encrypted by the app?

The app relies on the iOS app sandbox and device data protection. It does not add separate database encryption. **App Lock is a local UI gate, not database encryption.** Backups are not encrypted either. See the [security policy](https://github.com/skago/personal-ledger/blob/main/SECURITY.md) and the privacy policy.

### How do currencies work?

The base currency is chosen in Me → Currency & rates. Exchange rates are **maintained manually**; the app never fetches rates. Transaction-currency input is off by default and can be enabled in Me → Currency & rates → Show transaction currency when recording. Existing foreign-currency transactions are kept when the switch is off.

### How does App Lock work?

Me → App Lock lets you require Face ID, Touch ID or the device passcode after the app is reopened. It uses iOS LocalAuthentication. It is a visual gate only and does not encrypt the database.

### Is the app free? What is Ledger Pro?

The app is free to download, and **all current features are free**: one-page entry, ledger, search, income/expense and category charts, monthly review, manual multi-currency, full JSON backup and restore, scoped backup and selective merge, automatic backup, CSV export and import, custom category icons and headline metrics, App Lock, language and appearance. **Ledger Pro** keeps the one-time, non-subscription model. This version has no approved, accepted Pro-only benefit, so **Pro is not for sale yet** and no purchasable product is shown. If a paid Pro is offered in the future, Apple processes purchases and restores; see [Apple's report a problem page](https://reportaproblem.apple.com/).

### Is the app on the App Store or TestFlight?

As of 23 December 2026 there is **no public App Store or TestFlight listing yet**. Any build shared before a listing is a pre-release test. This page will be updated when a store listing exists. The source code and development docs live in the [GitHub repository](https://github.com/skago/personal-ledger).

### What are the known limitations?

No cloud sync or account; exchange rates are manual and never downloaded; automatic backups are snapshots rather than a sync engine. **Me → Data management supports exporting all bills as CSV and importing CSV bills.** CSV is for reading, organizing and moving bills between tools; it is **not a full app backup** and does not include every setting or preset. Use JSON / `.plbackup` for full backup and restore. The same import picker also accepts TSV and legacy XLSX spreadsheets for migration (first worksheet only); XLSX has no separate user-facing entry. The project's [README](https://github.com/skago/personal-ledger/blob/main/README.md) has the fuller list.
