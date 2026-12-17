# Personal Ledger — UX Interaction Specification V1.2

> **English** · [简体中文](ux-interaction-spec-v1.2.zh-CN.md)

- Status: **Current interaction baseline**, 2026-12-17
- Supersedes: UX Interaction Specification V1.1. The V1.0/V1.1 documents and old screenshots are retained as historical records.
- Scope: This round only refines existing pages and adds no new business modules. Product principles and amount/date/category data constraints continue from V1.0; this document prevails in case of conflict.
- Version: `1.2.0 (4)`, local database schema **v4**.

## 0. This Round in One Sentence

**Ledger** keeps only the five time spans of year/quarter/month/week/custom and remembers the last choice; **Analytics** becomes "Range → Summary → Trend → Range Transaction Details → Category Statistics" (`范围 → 汇总 → 趋势 → 范围账单明细 → 分类统计`), with trends only by week/month/year and tap-to-link selection; **Add** removes templates, offers 0–5 favorite categories each for expense/income, and supports setting category icons from the photo library; **Me** makes top statistics tappable, merges three sections, and removes promises from About and tipping; the whole app uniformly uses the top-left system back button and preserves the context it came from.

## 1. Ledger Tab

### 1.1 Time Spans

- Default is **Month**. The only available choices are **Year, Quarter, Month, Week, Custom** (fixed order: yearly → quarterly → monthly → weekly → custom dates).
- The ledger time picker no longer shows "All Time" (`全部时间`) or "Daily" (`按日`); the reference date is still interpreted by natural year/quarter/month/week periods (Monday starts the week).
- The selection is persisted via `HomeTimeRangePreference` (`ledger.home.timeRange.kind/customStart/customEnd`). On next launch, the previous span kind is restored; natural-period anchors take today again, while custom spans keep their original start and end dates.
- The previous/next period arrows only shift the range and **never jump to Search**; Day and All do not appear in the ledger. For custom ranges both arrows are disabled, keeping a non-tappable dimmed style.
- The central "Add" (`记一笔`) Tab is always present and tappable under All/Expense/Income and Year/Quarter/Month/Week/Custom; the empty state has an additional "Add" (`记一笔`) button.
- A new transaction inherits the current income/expense type and time range, without automatically resetting filters. If the saved transaction is not in the current filtered results, the ledger shows a bottom toast explicitly stating "The current income/expense type or time range does not include this transaction; the filter conditions are unchanged" (`当前收支类型或时间范围不包含这笔账单；筛选条件未改变`), preserving the original filters and counts.
- Income/expense/net summaries are still all-type summaries for the current time range; All/Expense/Income only narrow the list and group statistics below (as in V1.1).

### 1.2 Custom Dates

- Custom does not use the system `DatePicker` as range input. After selecting Custom, "Start date" (`开始日期`) and "End date" (`结束日期`) are each a one-row button that opens a three-wheel picker (year/month/day). Initial values are the current actual range's start and end dates when switching to Custom.
- The year wheel shows no thousands separator, displaying `2026年` rather than `2,026年`; the number of days per month changes with the year/month (February 29 in leap years).
- There is no "Result Preview" (`结果预览`); the selected start and end dates are in the two picker rows. When start date > end date, a red error is shown and "Confirm" (`确认`) is disabled; both start and end are included in the range.
- After the start date is selected, the month/day wheels remain fully usable, so the end date can still be selected.

### 1.3 Other

- The ledger's existing mixed transactions, day/week/month/quarter/year grouping, group expand/collapse, and type filter are retained.
- The edit entry continues to use the current NavigationStack (`pushInCurrentTab`); drilling into details from Search/Analytics and returning preserves the filter state.

## 2. Analytics (Statistics)

**The single top-to-bottom information order:**

1. Time range and summary (income/expense/net; all three are tappable and open Search for the current range + corresponding type)
2. Income/expense trend
3. Current-range transaction details
4. Category statistics

### 2.1 Income/Expense Trend

- Granularity is **weekly / monthly / yearly** only, default **weekly**; no daily granularity is offered. The time-range picker can still filter the page by the previous All/Year/Quarter/Month/Week/Day/Custom options; Day is only a range, not a trend granularity.
- Weekly trends start on Monday, with bucket start/end clipped to the current range; month buckets crossing a year carry a year prefix, and year buckets are labeled `2026年`.
- The chart adapts to available width, with at most 7 buckets visible; beyond that it scrolls horizontally without squeezing labels. Income is green and expense is red, as **side-by-side bars** (not stacked) with a legend.
- After tapping the bucket corresponding to a bar (`SpatialTapGesture` + `ChartProxy`), that bucket becomes the "current active period": **the summary, the transaction details below, and category statistics all narrow at once**. The trend chart still shows the full range, with a "Filtered to …" (`已筛选至 …`) notice and a "Clear" (`清除`) button; tapping the same bucket again also clears the filter. Changing the time range or trend granularity clears the trend bucket selection.

### 2.2 Current-Range Transaction Details

- The order is "Transaction Details / Selected-Period Transaction Details — N transactions total — Sort menu" (`账单明细/所选周期账单明细 — 共 N 笔 — 排序菜单`).
- The 4 sort options are: Time · Newest first (`时间·最新优先`, default), Time · Oldest first (`时间·最早优先`), Amount · High to low (`金额·从高到低`), Amount · Low to high (`金额·从低到高`).
- Rows reuse the ledger's `TransactionRowView` and tapping a row opens transaction details directly; data comes from the same range's `TransactionDetails` (including tag/category info), not a separate calculation.
- When the current range is empty, an explicit empty state is shown without hiding the title/sort.

### 2.3 Category Statistics

- The income/expense scope switch becomes **All / Expense / Income**, default **All**. Level 1/Level 2 are still retained.
- All mode **does not net income against expense**: the scope counts the two types separately, and same-named income/expense categories are distinguished by a type badge and stable id; the bar chart prefixes the name with the type and uses color by income/expense type.
- The basis for each share is shown explicitly:
  - All: `分类金额 ÷（收入 + 支出）总发生额` (category amount ÷ total gross amount of income + expense);
  - Expense: `分类金额 ÷ 当前范围的总支出` (category amount ÷ total expense in the current range);
  - Income: `分类金额 ÷ 当前范围的总收入` (category amount ÷ total income in the current range).
- Bar chart/pie chart are **collapsed by default**. The two icon buttons are mutually exclusive: tap one to expand its chart, tap the same again to collapse it, or tap the other to switch directly. Category rows remain visible when charts are not shown.
- Category rows/charts still drill down to Search results for that category, that type, and that active range (including the trend bucket). All amounts come from the local `AnalyticsSnapshot`; the pie chart reads only the same `AnalyticsCategoryStat` array.

## 3. Add

- **Templates: removed from the entire UI.** The add page's top template button, template selection page, and Me page's template management no longer exist; only the underlying template table and old backup fields are retained for v1–v3 data/backup compatibility. A new ledger starts with no template data. Existing features such as favorite categories and Search are unaffected.
- The category grid shows only selectable leaf categories and **does not show the "Uncategorized" (`待分类`) system category**. A "Category settings" (`分类设置`) entry is added at the end of the root grid, shown with a gear icon; it is only a management entry, is not counted in category statistics, and does not appear in income/expense selection results.
- Tapping "Category settings" (`分类设置`) from Add pushes "Manage categories" (`分类管理`) in the same NavigationStack, using the **top-left system back button**. Returning lands on the category selection page with the previously entered amount, date, note, type, and selected category all preserved; a category can be tapped again to return to the amount page and continue; no transaction is created.
- **Favorite categories**: expense and income each independently have 0–5, with add, delete, and drag-to-reorder for each. Until a type is customized, its favorites continue to be derived from recent usage; once that type is saved (including explicitly clearing it to 0), the user's configuration takes precedence and is no longer overwritten by usage counts. The other type is unaffected. The management page uses a segmented control to switch between "Expense / Income" (`支出 / 收入`).
- The entry amount keyboard, expression evaluation, three-wheel date picker (Yesterday/Today/Tomorrow shortcuts), note, and tag/merchant entry points remain as in V1.1. Switching category or income/expense type still does not lose entered amounts, dates, or notes.
- **Custom category icons**: The "Category icon" (`分类图标`) section on the category edit/new page provides a photo button that invokes `PhotosPicker` to choose a photo-library image. The image is automatically **center-cropped to a square** and compressed to **256×256 JPEG** (quality 0.82), saved under `CategoryIcons/` in the database's directory; the database stores only the relative `custom_icon` filename. Icons appear everywhere: category management, entry grid, favorite-category capsules, search/statistics rows, and chart drill-downs; after choosing an image, "Revert to system icon" (`恢复为系统图标`) is available; the old SF Symbol and color are retained as the fallback when the file is missing.
- Icon files are not uploaded, use no remote URLs, and do not keep temporary paths. JSON backups retain icon bytes and write them to disk again on restore.

## 4. Me

- All four top statistics are tappable: **Transactions → ledger root** (clear the ledger stack, then switch Tabs, rather than pushing Search/Details); **Categories / Tags / Frequent Merchants → their management pages** (pushed in the "Me" (`我的`) tab's own stack, with system back).
- Content is merged into three sections in a fixed order:
  1. **Transactions & Categories** (`记账与分类`) — favorite categories, favorite merchants, category management, tag management
  2. **Data & Privacy** (`数据与隐私`) — data management (import, export, JSON backup/restore)
  3. **App Settings** (`应用设置`) — appearance & preferences, About Personal Ledger
- No template management entry or "Template" (`模板`) wording appears.
- The About page keeps only verifiable facts: local storage, no account required, no ads, backups controlled by the user, no membership tiers / no paying to unlock core features, and tipping is entirely voluntary. Unverifiable permanent promises such as "free forever" (`永久免费`) or "valid forever" (`永久有效`) are not used; the version number is read from the Bundle (`1.2.0 (4)`).
- Tipping page: prices are not hard-coded amounts and all come from StoreKit `Product.displayPrice` / `displayName` / `description`; product IDs are configured by `TipProductIDs` in Info.plist (currently `coffee.small/medium/large/support`). Products are requested only after the user taps **"View tip options"** (`查看打赏档位`); the App Store is not accessed automatically at launch or when entering the page.
- Once four tiers are loaded, they display in local configuration order. Cancelling a purchase **clears prior thank-you messages and adds no success message**; on success, a thank-you is shown and `finish` is called only after a verified transaction (`.verified`); unverified, failed, and pending states each have their own message; load failure / no products available in the region has an inline error.
- The local StoreKit Testing configuration `TipTiers.storekit` (4 consumable products, en_US/zh_CN localization) is used for automated tests. Real App Store Connect products and Sandbox transactions have not been verified; configured real product IDs must match App Store Connect.

## 5. Unified Back Navigation and Context Preservation

- All pushed pages use the **top-left system back button**; no custom text back buttons, and Search/Analytics layers are not redirected to another Tab's stack.
- Ledger → Search → Transaction Details → Back: returns to Search with keyword, type/category/tag/amount, time range, and sort preserved.
- Analytics → (category or summary/trend drill-down) Search → Transaction Details → Back → Search → Back: returns to Analytics with the same granularity, range, category scope, level, chart expansion, and scroll state.
- Me → Manage categories → Edit Category → Back: returns to Manage categories; Cancel/Save only exits the editor.
- Ledger → Add → Category settings → Back: returns to the same entry form draft.
- Analytics uses its own `analyticsPath` NavigationStack; the ledger uses `billsPath`; edits pushed from Search go into the current stack. Switching Tabs preserves each navigation stack; the sole intentional exception is the "Me → Transactions" (`我的 → 账单`) quick metric, which returns to the ledger root page.
- The category editor uses a custom Cancel/Save toolbar; the top left is "Cancel" (`取消`), not system back; it is a modal sheet, not part of the push back chain.

## 6. Data, Schema, and Backup

- schema 3 → 4, with only additive migrations: `categories.custom_icon TEXT NULL`; add `favorite_category_state(type TEXT PK, is_customized INTEGER)` to distinguish "never customized" from "explicitly cleared favorite categories". No tables are dropped/rebuilt and no data is cleared; template tables and records still exist but are not shown.
- JSON backup schemaVersion=4, with optional additions:
  - `category_icons: {filename: Data(base64)}` — in schema 4, `custom_icon` filenames must be safe and their resources must exist; old v1–v3 backups can be decoded and restored with a nil custom-icon fallback.
  - `favorite_customized_types: [String]` — preserves explicitly empty favorite-category settings.
- Old v1/v2/v3 backups remain restorable; old backups have no template UI and the data is retained only. Update `BackupService`'s generation, validation, restore, and safety-copy paths.
- CSV and XLSX import/export still follow the V1.0 conventions; the full JSON backup is the only transfer format that includes category icon resources.

## 7. Test Mapping (V1.2)

- Unit: `UXTimeSpanV12Tests` (preference persistence, five spans), `AnalyticsTrendV12Tests` (week/month/year buckets, boundary/total conservation, All/Expense/Income category shares and non-offsetting), `CategoryIconV12Tests` (square compression/center scaling/write to disk/backup restore/old-file fallback), `FavoriteBackupV12Tests` (restoring explicitly empty state), `TippingStoreTests` (StoreKit Testing products, USD/GBP localized prices, success/failure/cancel/pending logic).
- UI (`PersonalLedgerUITests`, 24 tests, all passing): `testHomeTimeSpanArrowNeverOpensSearch`, `testHomeCustomDateRangeSupportsYearMonthDayAndDisablesArrows`, `testHomeTimeSpanPersistsAfterRelaunch`, `testQuickEntryTabStaysAvailableAndFilterSurvivesExcludedSave`, `testCategorySettingsFromEntryReturnsWithFormInputPreserved`, `testCustomCategoryIconPickedFromPhotosPersistsAndCanBeCleared`, `testAnalyticsTrendSelectionDrivesDetailsAndGranularityHasNoDay`, `testAnalyticsDetailSortMenuSwitchesTimeAndAmount`, `testAnalyticsCategoryScopeAndChartToggle`, `testAnalyticsDrilldownReturnsToChartWithStatePreserved`, `testMyMetricsNavigateAndAboutIsConcise`, etc.
- Evidence and screenshots: `docs/15-delivery-report-v1.2.md`, `docs/screenshots-v1.2/`.

## 8. Explicitly Unchanged / Known Boundaries

- The **time range picker** on Search and Analytics still keeps V1.1's All/Day options to satisfy existing query capabilities; only the ledger time picker is limited to five kinds. Trend granularity is independent and always only week/month/year.
- Underlying template tables, records, backup fields, and repository tests are retained, but there is no reachable UI; this is a data-compatibility trade-off, not a feature entry point.
- The "Uncategorized" (`待分类`) system category remains in Manage categories to protect historical transactions, but does not appear in the selectable leaf-category grid used for entry.
- No real device was connected this round, and tap-to-install acceptance on a physical device was not completed; StoreKit was verified only with Xcode's local StoreKit Testing, and real App Store Connect or Sandbox products have not been configured/verified.
