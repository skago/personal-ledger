# App Privacy label — recommended answers

> **P0/P1 were implemented per the owner decision of 2026-12-20 (1.8.8): all current features are free; Pro is not for sale yet.** See the [product charter](../product/PRODUCT.md) and [engineering audit](../product/ENGINEERING-AUDIT.md).

> [简体中文](privacy-label.zh-CN.md) · Recommendation as of 2026-12-20 · Review before the App Store Connect questionnaire

## Recommended answer

**Data Not Collected.**

In App Store Connect → App Privacy:

- “Do you or your third-party partners collect data from this app?” → **No**.
- Data types: none.
- Tracking: **No**. No App Tracking Transparency prompt is needed; the app has no tracking domains and its privacy manifest sets `NSPrivacyTracking=false`.
- Third-party partners: none.

The developer must still complete the questionnaire and confirm that the answers describe the submitted build. This file is a recommendation, not a completed App Store Connect record.

## Why “Data Not Collected” matches the current code

1. **No account or developer backend.** The app has no sign-up, no login, no developer-operated server, no CloudKit container and no business network request. Ledger data is stored locally in SQLite (schema v7) under the app sandbox.
2. **No analytics, ads, attribution, crash-reporting SDK or tracking domain.** The SwiftPM dependencies are GRDB and ZIPFoundation; neither is an analytics SDK. The manifest declares no collected data types and no tracking.
3. **Backups are user-initiated, not collection by the developer.** JSON exports and `.plbackup` snapshots are written to the device or a folder the user selects with the system Files picker (iCloud Drive or another provider). The developer has no server and cannot access those files. Provider handling is the user's own cloud account and the provider's terms.
4. **StoreKit handles the optional Ledger Pro entitlement; it is not for sale yet.** The app reads StoreKit current entitlements at launch. This version has no Pro benefit for sale and does not load a product. If paid Pro is offered in the future, Apple processes the purchase; the developer does not receive a customer's name, Apple Account credentials or payment details. Apple may provide aggregate sales reports that do not identify a customer. No developer server receives purchase data.
5. **Face ID / Touch ID / device passcode stay in the system.** LocalAuthentication returns only an authentication result; the app stores no biometric data.
6. **Photos for a custom category icon.** The system PhotosPicker gives the app only the chosen image; the app stores that image locally and never uploads it. The app has no photo-library browsing permission or upload path.
7. **No user data is logged or embedded credentials.** The source contains no API keys or third-party credentials.

## If App Store Connect asks follow-ups

- “Data linked to the user”: not applicable when no data is collected.
- “Data used for tracking”: none. The privacy manifest has no tracking domains.
- “Data not collected” does not mean “the app has no data”; it means no data leaves the device to the developer or a third party in a way covered by Apple's definition. User-controlled backups to a provider chosen by the user are not developer collection. Review this boundary carefully if the product later adds any server, sync, crash SDK or analytics.

## Re-check triggers

Re-open this questionnaire if any of the following changes: adding a server, cloud sync, analytics, crash reporting, remote config, ads, attribution, an App Group shared with another app, a new third-party SDK, or any automatic upload of ledger content. Also re-run the required-reason audit and update the privacy policy at the same time.
