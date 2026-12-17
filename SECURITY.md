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

## Security model (v1.3.0)

- Personal Ledger is a **local-only** app. It has no account, server, sync,
  analytics SDK, advertising SDK or business network request. The optional
  StoreKit tip is the only Apple service used, and only after the user asks
  to load it.
- Ledger data is stored in SQLite in the app sandbox under
  `Library/Application Support/PersonalLedger/`. The app relies on the iOS
  app sandbox and device data protection; it does **not** implement separate
  application-level database encryption.
- JSON backups, safety backups and user-initiated file exports are plaintext
  files containing financial information. Treat them as sensitive and store
  them accordingly.
- The app does not log ledger contents and does not embed API keys or
  third-party credentials.
- Dependencies are limited and pinned in `project.yml` / SwiftPM resolution:
  GRDB (MIT), ZIPFoundation (MIT), plus Apple frameworks (SwiftUI, Swift
  Charts, StoreKit 2).

## Out of scope / known limitations

- Security of a jailbroken/compromised device, an unlocked device or a
  compromised iCloud/computer backup.
- Content of user-created categories, tags, merchant names or notes; this is
  user data and is never machine-translated or sent anywhere.
- Obfuscation of the binary: the source is public. Privacy controls must not
  rely on obfuscation.
