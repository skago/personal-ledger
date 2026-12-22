# App Store submission pack — 账页 / Ledger 1.8.8 (Build 21)

> **P0/P1 were implemented per the owner decision of 2026-12-20 (1.8.8): all current features are free; Pro is not for sale yet.** See the [product charter](../product/PRODUCT.md) and [engineering audit](../product/ENGINEERING-AUDIT.md).

> **English** · [简体中文](README.zh-CN.md) · Prepared 2026-12-22

This directory holds the copy-paste material for the **first** App Store submission. Nothing here has been entered into App Store Connect, uploaded, or submitted by this repository change. The app is not yet on the App Store or TestFlight.

## Files

| File | What it is for |
| --- | --- |
| [metadata.en-US.md](metadata.en-US.md) · [metadata.zh-Hans.md](metadata.zh-Hans.md) | App name, subtitle, promotional text, description, keywords, what's new, URLs, category and copyright, with character counts. |
| [app-review-notes.en.md](app-review-notes.en.md) · [app-review-notes.zh-Hans.md](app-review-notes.zh-Hans.md) | Reviewer walkthrough and the statements they need to test the app. |
| [privacy-label.md](privacy-label.md) · [privacy-label.zh-CN.md](privacy-label.zh-CN.md) | Recommended answers for App Privacy (“Data Not Collected”) and the evidence behind them. |
| [in-app-purchases.md](in-app-purchases.md) · [in-app-purchases.zh-CN.md](in-app-purchases.zh-CN.md) | Retained Pro StoreKit infrastructure, candidates and a future Sandbox matrix. **Pro is not for sale now; do not create/submit a product.** |
| [screenshot-plan.md](screenshot-plan.md) · [screenshot-plan.zh-CN.md](screenshot-plan.zh-CN.md) | Current screenshot requirement, shot list, captions and capture rules. |
| [privacy-manifest-audit.md](privacy-manifest-audit.md) · [privacy-manifest-audit.zh-CN.md](privacy-manifest-audit.zh-CN.md) | Required-reason API audit behind the manifest change. |

**The current public status is not submission evidence.** On 2026-12-22, `/privacy/`, `/support/` and the `/zh-Hans/` variants returned HTTP 200 but still showed **1.8.5 (Build 18)**; both `/zh-Hant/` pages returned **404**. Local sources in [`docs/privacy/`](../privacy/) and [`docs/support/`](../support/) are updated to 1.8.8 (21) but not yet pushed / redeployed. See [P7 release readiness](../product/P7-RELEASE-READINESS.md).

## URLs for App Store Connect

| Field | English (U.S.) | Simplified Chinese |
| --- | --- | --- |
| Privacy Policy URL | `https://skago.github.io/personal-ledger/privacy/` | `https://skago.github.io/personal-ledger/privacy/zh-Hans/` |
| Support URL | `https://skago.github.io/personal-ledger/support/` | `https://skago.github.io/personal-ledger/support/zh-Hans/` |
| Marketing URL (optional) | `https://skago.github.io/personal-ledger/` | `https://skago.github.io/personal-ledger/` |

Measured 2026-12-22: English / Simplified URLs are 200 with old 1.8.5 content; both zh-Hant URLs are 404. **Finish #P7-01 before entering URLs.**

## Values that come from App Store Connect

- **App Store ID**: unknown until the app record exists. Campaign links must use the real numeric ID; do not guess it.
- **Bundle ID**: `com.personalledger.ios` (must match the uploaded build).
- **SKU**: choose an internal, non-personal SKU (for example `ledger-ios-185`) when creating the record. It is not shown to users.
- **Primary language**: Simplified Chinese.
- **App name availability**: English “Ledger” is a generic word and several similar names are already public. If App Store Connect rejects “Ledger” (or a reviewer objects under Guideline 2.3.7), use “Ledger: Local-first ledger”. The in-app Home-screen name stays Ledger. A public iTunes Search API check on 2026-12-22 found no exact-name hit in the U.S. or China stores, but only App Store Connect's per-localization uniqueness check is authoritative.
- **Review contact**: the developer must enter a real name, phone and email in App Store Connect. None is stored in this repository.
- **In-App Purchase product**: Pro is not for sale now and there is no approved, accepted Pro-only benefit. Keep the planned ID `com.personalledger.ios.pro`; **do not create/submit an IAP in App Store Connect this round** (D-02/D-03).

## Order of work

1. Read the [product release audit](../product/RELEASE.md): P2/P3 items remain after P1, so this is not ready for submission.
2. Create the App Store Connect record; **do not create a Pro product**. Upload the signed 1.8.8 (21) build.
3. Update this directory’s copy, screenshots, privacy and review notes to the approved product decisions; the 1.8.5 materials must not be submitted as-is.
4. After TestFlight / P6 quality checks, the owner decides whether and when to submit.
5. Only after approval, publish and start community promotion using the [marketing kit](../marketing/README.md).
