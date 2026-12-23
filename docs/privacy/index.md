---
layout: default
title: Privacy Policy
description: Privacy policy for 账页 / Ledger, a local-first personal ledger for iPhone.
lang: en
---

# Privacy Policy

**Effective 23 December 2026 · Applies to 账页 / Ledger 1.8.8 (Build 21) and this website**

<p class="small"><a href="{{ '/privacy/zh-Hans/' | relative_url }}" lang="zh-Hans">简体中文</a> · <a href="{{ '/privacy/zh-Hant/' | relative_url }}" lang="zh-Hant">繁體中文</a> · <a href="{{ '/support/' | relative_url }}">Support</a></p>

账页 / Ledger is an iPhone personal ledger developed by **skago, an individual developer**. This policy explains what the app does with data. It is a short policy because the app has a short data story: **it does not collect your data.**

## The short version

- No account or login.
- No advertising, analytics, attribution or tracking SDK.
- No developer-operated server, no CloudKit container and no business network request.
- Ledger data stays in this app's sandbox on your device, unless **you** export it or turn on a backup to a folder you choose.
- We do not sell, rent or share personal data. We do not have it to sell.

## 1. Data stored on your device

The app stores your ledger and its settings locally: transactions, categories, tags, merchant presets, notes, amounts and currency snapshots, exchange-rate settings, app preferences, and any custom category icon you choose.

They live in the app's sandbox, including a local SQLite database (`ledger.sqlite`) in `Library/Application Support/PersonalLedger/`. The app relies on the iOS app sandbox and the device's data protection. **The app does not add separate database encryption.**

If you choose a custom category icon from Photos, the system photo picker gives the app only the image you select. The image is copied into the app's local category-icon storage; it is not uploaded.

## 2. What we do not collect

We do not collect an account, name, email address, phone number, contacts, location, device identifier, advertising identifier, usage analytics, diagnostics or crash logs. The app contains no third-party analytics, advertising, attribution or crash-reporting SDK.

The app has no developer server to receive data. Normal bookkeeping does not need a network connection and the app makes no business network request. The only network-related function is StoreKit: the app checks its optional Ledger Pro entitlement at launch. This version has no Pro benefit for sale, does not load a product and does not show a purchasable product. If a paid Pro is offered in the future, purchases and restores are handled by Apple.

## 3. Backups and exports happen only when you choose them

In **Me → Data management**, you can export a full JSON backup, create a scoped backup from selected transactions, and restore a backup. You can optionally turn on **Automatic Backup**. While enabled, the app writes compressed full snapshots (`.plbackup`) to:

- this device's app Documents folder, or
- a folder you select with the system Files picker, such as a folder in iCloud Drive or another provider.

This is **backup of your data, not cloud sync**: snapshots are not merged between devices, and there is no account or sync service. When a backup goes to iCloud Drive or another provider, the transfer and storage are handled by iOS and that provider under your account and their terms; the developer cannot access those files. Retaining 5, 10 or 20 recent snapshots is configurable, and the app only removes the old automatic backups it created.

**Backups are plaintext data.** JSON is readable text; `.plbackup` is zlib-compressed JSON, and compression is not encryption. Treat exports and backups as sensitive financial records.

## 4. Optional Ledger Pro (StoreKit; not for sale yet)

Ledger Pro keeps the **non-consumable, one-time purchase** model. It is **not a subscription**. This version has no approved, accepted Pro-only benefit for sale, so there is no purchase offering, no purchasable product and no price loaded. All current features are free to use.

If a paid Pro benefit is offered in the future, **Apple processes the purchase** through the App Store. We do not receive your name, Apple Account credentials or payment-card details; Apple may provide the developer with aggregate sales information that does not identify an individual customer. The app reads its Pro entitlement from StoreKit; there is no account, receipt server or developer copy of that purchase record. Apple's handling of App Store transactions is governed by Apple's privacy policy.

## 5. Face ID, Touch ID and device passcode

If you enable **App Lock**, iOS LocalAuthentication asks for Face ID, Touch ID or your device passcode. Authentication happens in the operating system; the app receives only the result. No biometric data is stored by the app or sent anywhere. App Lock is a local UI gate, not encryption of the ledger database.

## 6. Export, restore and delete your data

- **Export:** Me → Data management → Export full JSON backup. You choose where the system stores the file.
- **Restore:** Me → Data management → Restore from a backup. A full backup can replace the current ledger; a scoped backup can be selectively merged. Review the confirmation screen before proceeding.
- **Delete some records:** you can delete transactions, categories (where not in use), tags and merchant presets inside the app.
- **Delete all app data on this device:** delete the app from your iPhone. That removes its sandbox, including the local ledger database, preferences, local automatic backups in Documents and locally stored category icons.
- **Files outside the app sandbox remain** until you delete them: this includes full JSON exports and any automatic backups in iCloud Drive or another folder you selected. Delete those from the Files app or the relevant provider. Deleting the app does not remove them.

We have no developer-side account or copy of your ledger, so there is nothing for us to delete on a server.

## 7. Website

This site is published with GitHub Pages. We add no cookies, analytics or advertising to it. GitHub may process standard technical information (such as request logs) to operate and secure GitHub Pages under [GitHub's privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement).

## 8. Children

The app is a general bookkeeping tool, is not directed to children, and does not collect personal information from anyone.

## 9. Changes

If this policy changes, we will update the effective date at the top and describe the change in the project changelog. A material change will be reviewed before the affected release. The current version always lives at this URL.

## 10. Contact

Questions about privacy or this policy can be raised through [GitHub Discussions](https://github.com/skago/personal-ledger/discussions) or by opening an issue in the [repository](https://github.com/skago/personal-ledger/issues). For a security report, please use the [private security advisory flow](https://github.com/skago/personal-ledger/security/advisories/new) instead. Do not include real ledger content, exports, Apple Account details or device identifiers in a public report. This is a spare-time project; replies are best effort.
