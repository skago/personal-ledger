# App Store metadata — English (U.S.)

> [简体中文元数据](metadata.zh-Hans.md) · Version 1.8.5 (Build 18) · 2026-12-20

Plain UTF-8 text ready to paste into App Store Connect. Counts are Unicode character counts (not bytes). Apple's limits: name 30, subtitle 30, promotional text 170, keywords 100, description 4000, what's new 4000.

## Field summary

| Field | Value | Count |
| --- | --- | ---: |
| App Name (localized) | `Ledger` | 6 / 30 |
| Subtitle | `Your ledger stays on-device` | 27 / 30 |
| Primary language | Simplified Chinese | — |
| Primary category | Finance | — |
| Secondary category (optional) | Productivity | — |
| Copyright | `© 2026 skago` | 12 |
| Age-rating suggestion | 4+ (subject to the App Store Connect questionnaire) | — |

If App Store Connect rejects `Ledger` as already in use (or too similar to another app), use **`Ledger: Local-first ledger`** (26 / 30). The Home-screen name stays Ledger. App names must be unique per localization. See the [submission pack README](README.md) for the 2026-12-20 name check caveat.

## Promotional text (170)

```text
A local-first ledger: no account, no ads, no tracking. Core bookkeeping is free; optional Ledger Pro is a one-time purchase with automatic backup. Not a subscription.
```

## Description (4000)

```text
Ledger is a local-first personal bookkeeping app for iPhone.
No account, no ads, no tracking SDK, and no developer server. Your ledger stays on your device by default; it is written elsewhere only when you choose to export it or enable a backup to a folder you select.

One-page entry
• Income and expenses with an amount keypad that supports addition and subtraction.
• Category picker, favourite and recent category shortcuts, tags, merchant and note.
• Wheel date picker; transaction-currency and manual-rate input is opt-in under Currency & Rates (off by default).

See your ledger
• Transactions grouped by day, week, month, quarter or year; year, quarter, month, week and custom ranges.
• Search by keyword, type, category, tag and amount range.
• Income/expense trend; category statistics as a rotatable donut chart or a colored progress-bar ranking. Tap a category to see its transactions.
• Me shows common headline metrics by default; customizing 1–4 metrics is part of Pro.

Your data, your choice
• The ledger is stored in local SQLite; categories, tags, rate snapshots and system category icons stay on-device too.
• The free version exports a full JSON backup and restores it with full replacement.
• Ledger Pro unlocks automatic backup, scoped backups by date / type / category with selective merge, custom category icons and headline-metric customization.
• Automatic backup writes compressed .plbackup snapshots to this device, iCloud Drive or another folder chosen with the system Files picker; keep 5, 10 or 20. It is a snapshot, not cloud sync.

Free and Pro
• Free download; core entry, ledger, search, income/expense trend, category charts, manual multi-currency, full JSON backup and restore, App Lock, language and appearance are available without paying.
• Ledger Pro is a one-time, non-consumable In-App Purchase — not a subscription. Restore it on a new device with the same Apple Account.

Privacy and security
• No account, no ads, no analytics/tracking SDK, no developer server and no business network request.
• Face ID, Touch ID or device-passcode App Lock, with immediately / 1 minute / 5 minutes re-authentication and an App Switcher privacy cover.
• App Lock is a UI gate, not database encryption.
• Everyday bookkeeping needs no network. StoreKit is used only to check, purchase or restore optional Ledger Pro, and to load the product when you open the Pro screen.

Language
• Switch between Simplified Chinese and English instantly.

Notes
• Exchange rates are manual; the app does not fetch them.
• JSON and .plbackup backups are plaintext; compression is not encryption. Keep them safe.
• There is no cloud sync or account system.
```

## Keywords (100)

```text
expense tracker,bookkeeping,personal finance,offline,privacy,local first,multi currency,backup
```

## What's New in This Version (4000)

```text
Replaced the four consumable tips with one non-consumable, one-time Ledger Pro purchase: the free version keeps core bookkeeping; Pro unlocks automatic backup, scoped backup and merge, custom category icons and headline-metric customization. Pro entitlement is read from StoreKit current entitlements and supports Restore Purchases. No ledger format or business-data changes.
```

## URLs

| Field | Value |
| --- | --- |
| Privacy Policy URL | `https://skago.github.io/personal-ledger/privacy/` |
| Support URL | `https://skago.github.io/personal-ledger/support/` |
| Marketing URL | `https://skago.github.io/personal-ledger/` |

## Review information and screenshots

- App Review notes: use [app-review-notes.en.md](app-review-notes.en.md). Also useful in the App Store Connect review-information field.
- Screenshots: see [screenshot-plan.md](screenshot-plan.md); at least 1 and up to 10 per device size. Apple currently requires at least one “iPhone with Dynamic Island (medium display)” screenshot (1206×2622, 1179×2556 and similar).
- App Privacy: after confirming, use [privacy-label.md](privacy-label.md) — “Data Not Collected”.

## Do not claim

No cloud sync, AI, automatic exchange-rate downloads, subscriptions, budgeting, bank connections or an iPad app. Do not add unverified rankings, user counts, awards, or absolute security promises such as “unreadable by anyone”.
