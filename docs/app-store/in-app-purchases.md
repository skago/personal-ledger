# In-App Purchase — Ledger Pro setup sheet

> [简体中文](in-app-purchases.zh-CN.md) · Prepared 2026-12-20 for 1.8.5 (Build 18) · **one non-consumable product**
>
> This supersedes the earlier four-consumable tip sheet. The four tip products were never created in App Store Connect and are no longer referenced by the app.

## Replacement decision

The app is a **free download**. Core bookkeeping stays free: one-page entry, ledger, search, income/expense and category charts, manual multi-currency, full JSON backup and full-replace restore, App Lock, language and appearance.

**Ledger Pro** is one optional **non-consumable, one-time In-App Purchase**. It is **not a subscription** and unlocks only convenience features: automatic backup, scoped backup and selective merge, custom category icons, and headline-metric customization. Keep these boundaries when editing copy or code.

## Product ID must match exactly

| Field | Value |
| --- | --- |
| Product ID | `com.personalledger.ios.pro` |
| Type | **Non-Consumable** |
| Reference name | Ledger Pro |
| en-US display name | Ledger Pro |
| zh-Hans display name | 账页 Pro |
| en-US description | One-time purchase for automatic backup, scoped backup and merge, custom category icons and headline-metric customisation. Not a subscription. |
| zh-Hans description | 一次购买，解锁自动备份、范围备份与合并、自定义分类图标和顶部指标自定义。不是订阅。 |

The product ID is stored in `Info.plist` as `ProProductID` (and as `LedgerProConfiguration.fallbackProductID` in `ProStore.swift`). `PersonalLedger/Resources/LedgerPro.storekit` is the local StoreKit Testing configuration only; it does not create an App Store Connect product. It currently uses a 28.00 test price. **That is not a price commitment** — choose the actual App Store price in App Store Connect (the earlier advice suggested a one-time price around CNY 28 / US$3.99 as a starting point; you decide).

## App Store Connect setup

1. Complete the Paid Applications agreement, tax and banking information if you have not already. The app has a paid IAP, so these are required even though the download is free.
2. In the app record: **In-App Purchases → +**. Choose **Non-Consumable**. Enter the exact product ID above, the reference name, and the price.
3. Add zh-Hans and en-US localizations (display name and description).
4. Set availability for every storefront where you will sell the app — the planned set includes Mainland China, the U.S., Canada, the U.K./EU storefronts, Hong Kong, Taiwan, Japan and other countries where the app is available. A free app can be available in a storefront without the IAP; if you want Ledger Pro available there, include it.
5. When submitting 1.8.5, add the **Ledger Pro** In-App Purchase to the version’s “In-App Purchases and Subscriptions” section. New IAPs are reviewed with the app version.
6. Create Sandbox Testers under **Users and Access → Sandbox → Testers** (or the current App Store Connect path). Use dedicated test accounts; never store real Apple Account credentials in the repo or in a bug report.

## Implementation contract

- `ProStore` reads `Transaction.currentEntitlements` at launch and observes `Transaction.updates`. The product page is loaded only when the Ledger Pro screen opens (`Product.products`).
- The purchase uses StoreKit 2 `Product.purchase()`; success finishes the verified transaction and refreshes current entitlements.
- `AppStore.sync()` backs the visible **Restore Purchases** button. The UI must keep this button available to a free user, including after a reinstall.
- Do not use a UserDefaults boolean as the source of entitlement. StoreKit current entitlements are the source of truth; an override exists only in the DEBUG UI-test app (`-proUnlocked YES`).
- Refunds/revocations arrive through `Transaction.updates`; the store refreshes entitlements and hides the Pro features again if the entitlement disappears.
- Automatic backup checks the entitlement closure in `AutoBackupController`; without it, enabling, scheduled snapshots, foreground/background triggers and manual backup all do nothing.
- Gated UI entry points: Data management → Automatic Backup; Data management → Custom backup; restore sheet → selective merge; Category editor → photo icon; Me → customize headline metrics. Free UI paths remain: full JSON export, full-replace restore, system category icons, default headline metrics.

## Test matrix (real device + Sandbox, before TestFlight)

| Case | How | Expected in the current app |
| --- | --- | --- |
| Product loads | Open Me → Ledger Pro (also linked from About) with a valid Sandbox account and the product ready | One product with ID `com.personalledger.ios.pro`, localized name/description and storefront price. |
| Purchase success | Tap Buy Pro and confirm in Sandbox | “账页 Pro 已解锁” state; Pro gates disappear; **free core remains free**. The UI reports the purchase; relaunching keeps Pro. |
| Cancel | Open the purchase sheet, then Cancel | Still free; no success message; app usable. |
| Failure | Use a reproducible StoreKit error such as simulated `productUnavailable` for local testing; a real network failure is a weaker Sandbox substitute | Error message; no unlock. Record exactly what happened. |
| Restore after reinstall | Delete/reinstall the app (test device only), open Me → Ledger Pro → Restore Purchases with the same Apple Account | Pro returns; no second purchase. |
| Restore with nothing owned | A Sandbox account with no purchase; tap Restore Purchases | “没有找到可恢复的购买。”; still free. |
| Product unavailable | A storefront where the product is not available; or local StoreKit Testing with no matching product | “当前 App Store 地区没有返回可用的 Pro 商品，不影响任何功能。”; the free app still works. |
| Free core | Free account, without buying | Entry, ledger, search, trend, category charts, manual multi-currency, full JSON export/full-replace restore, App Lock, language and appearance work. |

Existing unit tests use **StoreKit Testing**, not App Store Connect Sandbox: `ProStoreTests` verify one non-consumable product, purchase unlock, a fresh store reading the entitlement, a simulated failure, cancellation state and storefront display-price changes. They do **not** prove real Sandbox purchase success. Record real-device Sandbox results in the release checklist with OS, build, storefront, tester account type (not the account) and screenshots/logs.

## Do not

- Do not create the old four tip products or reuse the old IDs.
- Do not add subscriptions, non-consumable tips, ads, external payment links, or lock core/data-portability features behind Pro.
- Do not change the product ID after submission; `Info.plist`, the local `.storekit` file and App Store Connect must stay identical.
- Do not put real Sandbox credentials, Apple Account details, device identifiers or receipts in the repository.
