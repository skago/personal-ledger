# Ledger Pro / StoreKit infrastructure and future IAP setup sheet

> **Current state (2026-12-20, after P1 in 1.8.6): Pro is not for sale; do not create or submit an IAP product in App Store Connect.** All current features are free. There is no approved, implemented, accepted Pro-only benefit yet. See the [product charter](../product/PRODUCT.md) and [P1 audit](../product/ENGINEERING-AUDIT.md).
>
> [简体中文](in-app-purchases.zh-CN.md) · Retained one-time model: D-02; target price D-05; any new Pro feature needs separate approval and release-quality acceptance (product lifecycle).

## What to do now / what not to do

- **Do not** create or submit `com.personalledger.ios.pro` in App Store Connect, recreate the four old consumable tips, or add a purchase / Restore Purchases button to 1.8.6.
- `1.8.6` has **no Pro sales entry**. `ProUpgradeView` is a “Pro plan / not for sale yet” explanation — no purchase, restore, price or product loading.
- The retained `ProStore` / `LedgerPro.storekit` / `com.personalledger.ios.pro` are for a future approved real Pro benefit only; they are not a basis for revenue or a purchasable product today.
- No real old tips or Pro product were ever created. The local StoreKit Testing price of 28.00 is a test value, not the App Store price.

## Retained identifiers (do not change)

| Field | Retained value |
| --- | --- |
| Product ID | `com.personalledger.ios.pro` |
| Type | **Non-Consumable** |
| Reference name | Ledger Pro |
| Display name | en-US: Ledger Pro; zh-Hans: 账页 Pro |

- `ProProductID` in Info.plist and the fallback in `ProStore.swift` must match.
- `PersonalLedger/Resources/LedgerPro.storekit` is local StoreKit Testing data only and creates no App Store Connect product.
- **Do not use old product descriptions for P1.** Old copy called automatic backup, scoped backup/merge, custom photo icons and headline metrics Pro; all are now free and that copy is obsolete (D-01/D-03/D-04).
- Any future real Pro product name / description / price must describe the specifically approved new benefit that is completed and accepted. Do not substitute “support the developer” for a concrete benefit or advertise unfinished work.

## Target price and precondition (not effective yet)

- D-05 target: Mainland China **CNY 28**, U.S. **USD 3.99**; other regions later according to App Store pricing. The official price is set in App Store Connect; not set this round.
- Necessary conditions before sale: owner approves a candidate → development / internal validation → release-quality acceptance (G-12) → a real sellable benefit exists. Never use TestFlight, tester status or unfinished code as a Pro selling point.
- Only after those conditions may an IAP be created, purchase / restore UI restored, and product attached to a version submission.
- A real sellable benefit and removal of old free-feature `.pro` gates are required; there are no `.pro` rows now. Compliance, ICP, DSA and brand are independent tracks; see [ROADMAP](../product/ROADMAP.md).

## Future App Store Connect steps (when activated)

1. Confirm Paid Applications agreement, tax and banking are valid (owner action).
2. In-App Purchases → + → **Non-Consumable** with the exact ID, reference name and price; localized names/descriptions describe only the approved **new** Pro benefit.
3. Set storefront availability; the owner decides whether Mainland China etc. are included. Do not select a storefront before its ICP/compliance is confirmed.
4. Add the product to that version’s In-App Purchases submission section; create Sandbox testers.
5. Update App Store metadata, Review notes, privacy/support pages and the in-app Pro page to describe that benefit exactly. Never present now-free features as Pro.

## Retained StoreKit infrastructure (P1)

- `ProStore`: non-consumable, `Transaction.currentEntitlements` for entitlement, `Transaction.updates` observation, `AppStore.sync()` restore, `Product.purchase()` and cancel/pending/failure handling.
- `RootView` still starts entitlement observation but no current free feature or automatic backup waits for StoreKit.
- Five StoreKit Testing `ProStoreTests` pass (single non-consumable load, purchase unlock, fresh instance entitlement restore, failure, cancel, storefront display price). **Not real Sandbox.**
- All current features use `FeatureAccessPolicy` `.everyone` and do not depend on that entitlement. Before enabling sales, approved `.pro` benefits must be added and accepted.

## Future real Silicon / Sandbox matrix

| Scenario | Expected |
| --- | --- |
| Product loads | One `com.personalledger.ios.pro` Non-Consumable with localized name/description and storefront price |
| Purchase success | Approved new benefit unlocks; current free features unchanged; Pro survives relaunch; not a subscription |
| Cancel / failure / pending / offline / unavailable | Correct state, no false unlock, free features unaffected |
| Reinstall restore | App Store.sync restores; no second charge |
| Restore with nothing owned | No purchase found; still free |
| Refund / revocation | currentEntitlements + updates re-read entitlement; future Pro stops, but all current free features and existing data continue to work |
| Free legacy features | automatic backup (including 5/10/20), scoped backup / merge / retrieval, headline metrics, category photo icons remain free and entitlement-independent |
| Partial Pro groups | Evaluated only, not implemented; local no-account/no-server cannot reliably identify the same subset across devices |

## Do not

- Do not create/submit IAP products or show Restore Purchases “for now”; do not show a purchasable product without an approved benefit.
- Do not put any currently free feature back behind Pro (D-14).
- Do not add subscriptions, tips, external payment links, ads or non-local services.
- Never store real Sandbox credentials, Apple Account, receipts or device identifiers in the repo.
