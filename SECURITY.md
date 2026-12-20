# Security Policy

> **English** · [简体中文](SECURITY.zh-CN.md)

## Reporting a vulnerability

Please do **not** open a public issue for a suspected vulnerability. Use the
repository's **Security → Report a vulnerability** private advisory flow:

https://github.com/skago/personal-ledger/security/advisories/new

Include the app version, iOS version and minimal reproduction details. Do not
attach a real ledger, export, backup, Apple ID, device identifier or developer
signing credentials. This is a spare-time project; there is no bug bounty or
guaranteed response time.

## Security model (v1.8.6)

- Personal Ledger is a **local-first** app. It has no account, developer
  server, CloudKit container, sync engine, analytics SDK, advertising SDK or
  business network request. The optional StoreKit Pro entitlement check and the user-selected
  Files folders (iCloud Drive or another provider) are the only Apple/OS
  facilities involved.
- Ledger data is stored in SQLite in the app sandbox under
  `Library/Application Support/PersonalLedger/`. The app relies on the iOS
  app sandbox and device data protection; it does **not** implement separate
  application-level database encryption.
- **Automatic Backup** is opt-in. It writes full snapshots to
  `Documents/AutoBackups` on this device or to a folder the user chooses
  through the system Files picker (iCloud Drive or a third-party provider).
  The chosen folder is accessed through a device-local security-scoped
  bookmark; it is not included in `LedgerBackup`. Cloud files are encrypted
  in transit/at rest only to the extent offered by iOS and that provider.
- App Backup files are zlib-compressed JSON (`.plbackup`), **not encrypted**.
  JSON exports, safety copies and automatic backups are all plaintext data
  containing financial information; treat them as sensitive and store them
  accordingly.
- **Scoped backups** (format_version 2) and selective merge restore are still
  plaintext. Selective restore validates first, writes a full safety copy and
  commits atomically; it never deletes data outside the selected scope and
  refuses to merge backups with a different base currency. The same
  ID/path/name resolution rules are described in the feature note.
- **App Lock** uses `LocalAuthentication`'s `.deviceOwnerAuthentication`
  (Face ID / Touch ID with the device passcode fallback) as a UI gate. The
  app stores only the enabled flag and grace-period choice in UserDefaults;
  it receives no biometric data, stores no app-specific password, and does
  not encrypt the database. The App Switcher is covered while the app is
  inactive.
- The app does not log ledger contents and does not embed API keys or
  third-party credentials.
- Dependencies are limited and pinned in `project.yml` / SwiftPM resolution:
  GRDB (MIT), ZIPFoundation (MIT), plus Apple frameworks (SwiftUI, Swift
  Charts, StoreKit 2).

## Out of scope / known limitations

- Security of a jailbroken/compromised device, an unlocked device, or an
  iCloud/third-party account or provider that the user chooses for backups.
- Forgot/removed device passcode while App Lock is enabled: App Lock relies on
  the system authentication the user configured; it has no separate recovery
  secret. Restoring the device or app data is outside the App Lock model.
- Content of user-created categories, tags, merchant names or notes; this is
  user data and is never machine-translated or sent anywhere.
- Obfuscation of the binary: the source is public. Privacy controls must not
  rely on obfuscation.
