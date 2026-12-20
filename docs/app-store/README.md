# App Store submission pack — 账页 / Ledger 1.8.4 (Build 17)

> **English** · [简体中文](README.zh-CN.md) · Prepared 2026-12-20

This directory holds the copy-paste material for the **first** App Store submission. Nothing here has been entered into App Store Connect, uploaded, or submitted by this repository change. The app is not yet on the App Store or TestFlight.

## Files

| File | What it is for |
| --- | --- |
| [metadata.en-US.md](metadata.en-US.md) · [metadata.zh-Hans.md](metadata.zh-Hans.md) | App name, subtitle, promotional text, description, keywords, what's new, URLs, category and copyright, with character counts. |
| [app-review-notes.en.md](app-review-notes.en.md) · [app-review-notes.zh-Hans.md](app-review-notes.zh-Hans.md) | Reviewer walkthrough and the statements they need to test the app. |
| [privacy-label.md](privacy-label.md) · [privacy-label.zh-CN.md](privacy-label.zh-CN.md) | Recommended answers for App Privacy (“Data Not Collected”) and the evidence behind them. |
| [in-app-purchases.md](in-app-purchases.md) · [in-app-purchases.zh-CN.md](in-app-purchases.zh-CN.md) | Four consumable tip IDs, localizations, setup and the real-device Sandbox test matrix. |
| [screenshot-plan.md](screenshot-plan.md) · [screenshot-plan.zh-CN.md](screenshot-plan.zh-CN.md) | Current screenshot requirement, shot list, captions and capture rules. |
| [privacy-manifest-audit.md](privacy-manifest-audit.md) · [privacy-manifest-audit.zh-CN.md](privacy-manifest-audit.zh-CN.md) | Required-reason API audit behind the manifest change. |

The public policy and support pages are [privacy policy](https://skago.github.io/personal-ledger/privacy/) and [support](https://skago.github.io/personal-ledger/support/) (plus `/zh-Hans/` variants once GitHub Pages is live). The local sources are in [`docs/privacy/`](../privacy/) and [`docs/support/`](../support/).

## URLs for App Store Connect

| Field | English (U.S.) | Simplified Chinese |
| --- | --- | --- |
| Privacy Policy URL | `https://skago.github.io/personal-ledger/privacy/` | `https://skago.github.io/personal-ledger/privacy/zh-Hans/` |
| Support URL | `https://skago.github.io/personal-ledger/support/` | `https://skago.github.io/personal-ledger/support/zh-Hans/` |
| Marketing URL (optional) | `https://skago.github.io/personal-ledger/` | `https://skago.github.io/personal-ledger/` |

These URLs only resolve after GitHub Pages has built the `docs/` folder. Confirm all four with a browser before entering them; a 404 is a blocker for submission.

## Values that come from App Store Connect

- **App Store ID**: unknown until the app record exists. Campaign links must use the real numeric ID; do not guess it.
- **Bundle ID**: `com.personalledger.ios` (must match the uploaded build).
- **SKU**: choose an internal, non-personal SKU (for example `ledger-ios-184`) when creating the record. It is not shown to users.
- **Primary language**: Simplified Chinese.
- **App name availability**: English “Ledger” is a generic word and several similar names are already public. If App Store Connect rejects “Ledger” (or a reviewer objects under Guideline 2.3.7), use “Ledger: Local-first ledger”. The in-app Home-screen name stays Ledger. A public iTunes Search API check on 2026-12-20 found no exact-name hit in the U.S. or China stores, but only App Store Connect's per-localization uniqueness check is authoritative.
- **Review contact**: the developer must enter a real name, phone and email in App Store Connect. None is stored in this repository.
- **In-App Purchase products**: four consumables, IDs exactly `coffee.small`, `coffee.medium`, `coffee.large`, `coffee.support` (see the checklist).

## Order of work

1. Fix any remaining P0 items and run the real-device/StoreKit checks in [the release checklist](../release-checklist-v1.8.4.md).
2. Create the App Store Connect record and the four consumable products; upload the signed 1.8.4 (17) build.
3. Enter the metadata from this directory, upload the screenshots and attach the build to a TestFlight group.
4. After TestFlight, submit for review with the notes. Do not change sales regions or submit before the user decides to.
5. Only after approval, publish and start community promotion using the [marketing kit](../marketing/README.md).
