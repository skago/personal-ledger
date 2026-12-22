# App Store screenshot plan — 账页 / Ledger 1.8.8

> **P4.1.3 (2026-12-22):** use the refreshed [P4.1.3 screenshot index](../product/P4.1.3-SCREENSHOT-INDEX.md) (38+ local images: natural copy, help, large-amount five currencies, AXL/XXXL, small-screen device). The old 1.8.6/1.8.8 files remain historical evidence only.

> **P0/P1 were implemented per the owner decision of 2026-12-20 (1.8.8): all current features are free; Pro is not for sale yet.** See the [product charter](../product/PRODUCT.md) and [engineering audit](../product/ENGINEERING-AUDIT.md).

> [简体中文](screenshot-plan.zh-CN.md) · Prepared 2026-12-20

## Current requirements (checked 2026-12-20)

Apple's [Screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications) now require at least one screenshot for **iPhone with Dynamic Island (medium display)**. Accepted portrait sizes for that class include **1206 × 2622** (iPhone 17 Pro, 16 Pro, 15 Pro etc.). The older “6.9-inch” size is now listed as a large-display class, not the minimum required class. Re-check this page before submission; Apple changes screenshot requirements.

- Format: PNG or JPEG, **no alpha/transparency**.
- Count: at least 1 and at most 10 per device class and localization.
- Size used here: **1206 × 2622**, captured on the iPhone 17 Pro simulator (iOS 26.5) with the app's isolated `-uiTesting -seedDemo` data.
- No device frames, marketing badges, App Store awards, prices or fake UI. If captions are added later, they must describe the real screen and not cover the app's own controls.
- The App Store listing is not live, so the store link is not included in any screenshot.

## Recommended upload set (Simplified Chinese)

Images are in [`docs/screenshots/app-store/`](../screenshots/app-store/). They are raw simulator screenshots at 1206×2622; a caption layer is optional.

| Order | File | Screen | Optional short caption |
| ---: | --- | --- | --- |
| 1 | `01-ledger-home.png` | Ledger home with monthly totals and demo entries | 账本留在本机，一页看清本月 |
| 2 | `02-one-page-entry.png` | 记一笔 with category and amount filled | 常用分类 + 金额键盘，少几步记一笔 |
| 3 | `03-category-pie.png` | 分类统计, rotatable donut selected | 拖动圆环，选中你的分类 |
| 4 | `04-category-bars.png` | 分类统计, bar ranking | 分类排行，点一行直达明细 |
| 5 | `05-analytics-trend.png` | 统计分析 income/expense trend | 收支趋势和分类统计一起看 |
| 6 | `06-data-management.png` | 数据管理, JSON export and backup entry points | 备份由你掌握，不是云同步 |

Good optional additions if a 7th–10th slot helps: search filters, automatic-backup settings, app-lock settings. Automatic backup, scoped export/merge, custom photo icons and headline-metric customization are all free now; capture the current 1.8.8 free build and do not label them Pro. All current features are free.

### What these screenshots deliberately do NOT say

No “cloud sync”, “auto exchange rates”, “AI”, “budget”, “bank sync”, “subscription” or “free forever”. Automatic backup is a snapshot to a folder the user chooses; App Lock is a UI gate and not database encryption.

## English (U.S.) localization

App Store Connect allows a separate screenshot set per localization. If there is no English set, the English listing may fall back to the primary-language (Simplified Chinese) screenshots. Capture English screens with the same six scenes after switching the app language to English (Me → Language). Default category names in the demo fixture stay Chinese because category names are user data; do not edit the database to make them English for marketing.

## Capture procedure

1. Use the **isolated** UI-test database: launch with `-uiTesting YES -resetStore YES -seedDemo YES -AppleLanguages (zh-Hans) -AppleLocale zh_CN`. Never use a real ledger.
2. Use the iPhone 17 Pro simulator, 1206×2622. Set a clean status bar if desired (`simctl status_bar … override --time 9:41`), then clear it after capture. Do not add operator or notification text that misrepresents the app.
3. Run the relevant UI tests (`PersonalLedgerUITests`), let XCTest save attachments, export them with `xcrun xcresulttool export attachments --path <xcresult> --output-path <dir>`, and inspect each image. The current set is from the full UI regression run on 2026-12-20.
4. Verify size, no alpha, no personal data, no truncated critical numbers. Do not ship old V1.3 screenshots: they show the pre-V1.7 UI and outdated `+¥` amounts.
5. Upload the six screens in the order above, then enter the localized listing metadata.

## Old assets

`docs/screenshots/home-v1.3.png` and `docs/screenshots/feature-tour.gif` are historical V1.3 assets. They must not be used as current App Store screenshots.
