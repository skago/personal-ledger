# In-App Purchases — setup sheet

> [简体中文](in-app-purchases.zh-CN.md) · Prepared 2026-12-20 · Four consumable tips

The app has **no subscriptions and no non-consumable unlocks**. All four products are **Consumable** tips and unlock nothing. The local Xcode StoreKit configuration (`PersonalLedger/Resources/TipTiers.storekit`) is for StoreKit Testing only; it does not create App Store Connect products.

## Product IDs must match exactly

`Info.plist` → `TipProductIDs` (also duplicated as `TippingConfiguration.fallbackProductIDs`) contains, in display order:

| Product ID | Type | Reference name | en-US display name | zh-Hans display name |
| --- | --- | --- | --- | --- |
| `coffee.small` | Consumable | Coffee Small | Buy me a coffee | 一杯咖啡 |
| `coffee.medium` | Consumable | Coffee Medium | Two cups of coffee | 两杯咖啡 |
| `coffee.large` | Consumable | Coffee Large | Three cups of coffee | 三杯咖啡 |
| `coffee.support` | Consumable | Coffee Support | Support development | 支持开发 |

Use these descriptions for both localizations: `打赏完全自愿，不会解锁任何功能。` (zh-Hans) or “A voluntary [small/medium/large/ongoing-support] tip. It unlocks nothing.” (en-US). The app shows StoreKit's localized product name, description and display price; it does not hard-code RMB amounts in the UI.

The local test configuration uses CNY 6 / 18 / 30 / 68 display prices. Those are StoreKit Testing prices, not a price commitment. Choose the actual price points in App Store Connect; the prices are not included in App Store metadata copy.

## App Store Connect setup

1. Complete the Paid Applications agreement, tax and banking information if you have not already. In-App Purchases cannot be tested in Sandbox until the account/product setup is valid.
2. In your app record: **In-App Purchases → +**. Choose **Consumable**. Enter the exact product ID from the table, a reference name, and the price. Do this for all four.
3. Add the zh-Hans and en-US localizations (display name and description). Do not translate a user's own data.
4. Set availability and verify each product is **Cleared for Sale** / ready for testing. Check the status in App Store Connect; a product with missing metadata or waiting for review may not be returned by StoreKit Sandbox.
5. When submitting version 1.8.4, add **all four In-App Purchases** to the version’s “In-App Purchases and Subscriptions” section. New products are reviewed with the app version.
6. Create Sandbox Testers under **Users and Access → Sandbox → Testers** (or the current App Store Connect path). Use dedicated test accounts, never the developer's personal Apple Account credentials in a repo or bug report.

## Test matrix (real device + Sandbox, before TestFlight)

| Case | How | Expected in the current app |
| --- | --- | --- |
| All four load | Me → About → View tip tiers, with a valid Sandbox account and ready products | Four products in the configured order with localized names and storefront prices; `coffee.small`, `coffee.medium`, `coffee.large`, `coffee.support` in logs/QA evidence. |
| Purchase success, each product | Buy each tip via the App Store confirmation sheet | Success notice: “谢谢你的支持！打赏已收到，不会解锁任何额外功能。” / thank-you message; transaction finishes; buying a consumable again is allowed; no feature becomes locked/unlocked based on tip state. |
| Cancel | Open the purchase sheet, then Cancel | No success message, no error message; app remains usable. |
| Failure | Prefer a reproducible StoreKit error (for example, a configuration that simulates `productUnavailable`). On a real Sandbox only, a forced network failure is a weaker substitute. | Error notice “购买失败：…” (or the relevant existing localized error), no thanks message. Record exactly what you did and the result. |
| Products not configured | A build/storefront where StoreKit returns no products (before products are ready, or an unavailable storefront). For local verification, the StoreKit Testing configuration can be adapted. | “当前 App Store 地区没有返回可用的打赏项目，不影响任何功能。” and the rest of the app still works. Do not change production product IDs just to force this test. |

Existing unit tests use **StoreKit Testing**, not App Store Connect Sandbox: they verify four-product loading, successful purchase and transaction creation, a simulated failure error path, cancellation state and storefront display-price changes. They do **not** prove real Sandbox purchase success. Record real-device Sandbox results in the release checklist with device OS, app build, storefront, tester account type (not the account), and screenshot/log evidence.

## Do not

- Do not add subscriptions, non-consumable unlocks, ads, external payment links or “tips unlock X”.
- Do not change a product ID after submitting if it has already been used; Info.plist/App Store Connect must stay identical.
- Do not put real Sandbox credentials, Apple Account details, device identifiers or receipts in the repository.
