# Personal Ledger — UX Interaction Specification V1.3

> **English** · [简体中文](ux-interaction-spec-v1.3.zh-CN.md)

- Status: **Current interaction baseline**, 2026-12-17
- Supersedes: [UX Interaction Specification V1.2](ux-interaction-spec-v1.2.md). The V1.0–V1.2 specifications, reports, and old screenshots are retained as history.
- Scope: The V1.3 globalization upgrade, covering refinements to Ledger/Analytics/Add/Me, Chinese–English switching, JSON-only data management, and multiple currencies and exchange rates. V1.2 and all other data/behavior constraints not rewritten by this document remain in effect.
- Version: `1.3.0 (Build 5)`; local database schema **v7**; iOS 17+.

## 0. Summary of This Round

- **Ledger**: A compact time-span quick menu is added next to the date button for one-step switching among year/quarter/month/week/custom, without changing the date button's own behavior of opening the date picker.
- **Analytics**: The trend becomes two income/expense lines + data points (side-by-side bars are no longer used); time spans match the ledger and are limited to year/quarter/month/week/custom; category statistics gain a type legend and amounts with signs/type colors.
- **Add**: The top "Cancel" (`取消`) is removed in favor of a top-left back arrow; going back returns to the original Tab and restores search/analytics filters; the bottom Tab bar remains visible at all times while adding a transaction. A transaction currency and manual exchange rate are added; unconverted transactions can be saved but are never counted in totals at 1:1.
- **Me**: Top metrics are customizable (0–4) and tappable for drill-down; sections are clearer.
- **Globalization**: The app language supports Follow System / Simplified Chinese (`简体中文`) / English, and switching immediately redraws the UI; date, number, and currency display follow the locale. "Restore Default Settings" (`恢复默认设置`) is provided; it resets display preferences only, preserving business data, custom icons, favorite categories, the base currency, and exchange-rate history.
- **Data Management**: The UI retains only Ledger Overview and full JSON backup/restore; CSV import/export and XLSX import entry points are removed from the UI (compatibility code and tests are retained).
- **Multi-currency**: Original-currency amount, base amount, exchange rate, source, and recorded time are all snapshotted per transaction; saved rates only prefill later transactions and never retroactively modify historical transactions; switching the base currency requires all necessary valid exchange rates and writes history snapshots in the same transaction.
- **StoreKit**: Continues V1.2's four one-time consumable tip tiers and manual lookup; V1.3 does not change products, prices, or unlock logic.

## 1. Ledger and Time Spans

### 1.1 Time Bar

- Only the five kinds **Year, Quarter, Month, Week, Custom** are still allowed (`HomeTimeRangePreference.allowedKinds`). The default is Month, and the last choice is remembered; natural-period anchors use today, while custom ranges keep their start and end dates.
- The date button on the left of `TimeRangeBar` opens the full `TimeRangePickerSheet` (with all five kinds and custom start/end dates).
- A compact `ellipsis` quick menu (`timeRange.quickMenu`) is added next to the date button, with items for the five kinds (`timeRange.quick.<kind>`). Selecting one applies and saves it and closes the menu immediately; tapping the date button still opens the full picker.
- The previous/next period arrows only shift the range; both arrows are disabled for custom ranges. Analytics also uses the same five kinds and no longer offers "All" (`全部`) or extra spans beyond the time range.
- Custom dates still use the three year/month/day wheels; confirmation is disabled when the start date is later than the end date; there is no result preview.

### 1.2 Transactions

- The summary remains income/expense/net across all types in the current time range; the type filter only narrows the list and groups below. List grouping, expand/collapse, mixed transactions, and grouping by day/week/month/quarter/year are retained.
- Summary amounts use the **base currency** and exclude unconverted amounts; ledger rows show each transaction's **original-currency amount**. Foreign-currency rows show "≈ base amount" (`≈ 基准金额`) below, and unconverted rows show "Not converted" (`未换算`).
- When the current range contains unconverted transactions, a separate "Not converted · Not included in totals" (`未换算 · 未计入合计`) section must appear below the summary area, listing original-currency amounts and counts by currency and income/expense type. It is not deducted from or mixed into totals, and it does not prevent transactions from being counted or displayed.
- Search amount lower/upper bounds and amount sorting are all interpreted in base currency; unconverted transactions have a NULL base amount and do not enter amount filtering or amount summaries. Search still shows the count of all matching records and the same unconverted section.

## 2. Analytics (Statistics)

- The page order is retained: Range and Summary → Income/Expense Trend → Current-Range Transaction Details → Category Statistics.
- The time range shares the same five allowed kinds and the same quick menu as the ledger; analytics trend granularity is still week/month/year only (default week).
- **The trend chart is a line-and-point chart**: income is green and expense is red, each a `LineMark` + `PointMark`; the X axis is ordered by each bucket's `bucket.id`. After tapping a bucket, the summary, transaction details, and category statistics narrow in sync, and the "Filtered to …" (`已筛选至 …`) notice and clear button are retained.
- Category statistics:
  - Level 1/Level 2, Expense/Income, and All scopes are retained;
  - In "All" (`全部`) mode, a type legend (`analytics.category.legend`) is shown below the title;
  - Each row's amount carries a plus/minus sign and a type color; income and expense do not offset each other;
  - Bar chart/pie chart are collapsed by default and expand exclusively.
- Analytics summaries likewise use only base amounts. Unconverted currencies within the current snapshot are shown with the same `UnconvertedCurrencySummary`.

## 3. Add and Edit

### 3.1 Navigation and Tabs

- The add page no longer has a top-right "Cancel" (`取消`). A clear back arrow (`quickEntry.back`) is used at the top left, returning to the original Tab and filter state; if the destination is Search/Analytics, its conditions and range are restored.
- The bottom four Tabs remain visible and switchable during entry. Saving still returns according to `returnTab`, preserving the state of whether to return to Search/Analytics.
- Editing a transaction follows the same form rules; the top left also uses a back arrow, not a right-side Cancel text button.

### 3.2 Amount, Currency, and Exchange Rate

- Add shows ISO codes such as `CNY`/`USD` and the current amount; the type (income/expense) selector and amount keyboard are centered in the amount editor. Amount parsing uses `CurrencyCatalog.fractionDigits` for decimal places: JPY 0, CNY/USD 2, KWD 3.
- Tapping `quickEntry.currency` opens a searchable ISO 4217 currency picker; the selection is written back to the transaction currency. It defaults to the current base currency.
- Foreign-currency transactions show the exchange-rate input `1 <原币> = ? <基准货币>` (`quickEntry.rate`), i.e. 1 unit of the original currency = ? units of the base currency. The rate must be a decimal number greater than 0; currency symbols or percent signs cannot be entered.
- **Saving without an exchange rate is allowed**: the original currency and original amount are preserved, `conversion_status='unconverted'` and `base_amount_minor=NULL`, with no implicit 1:1 conversion; it is counted in the transaction count but not in base-currency summaries.
- When a valid rate is entered: original-currency major × rate is rounded to the base currency's minor units; the saved `exchange_rate` is a string snapshot and `base_amount_minor` is the converted integer amount.
- A successful save using a manual foreign-exchange rate writes that rate to `exchange_rates(base_currency, currency)` as a saved rate (relative to the current base). Later changes to saved rates only affect prefill and do not change the `exchange_rate`/`base_amount_minor` of any saved transaction.
- Editing an existing transaction: when financial fields such as amount, type, original currency, or exchange rate change, the old snapshot is first archived in `transaction_rate_history`; changing only the note/category, etc. does not alter the original-currency or exchange-rate snapshot.

### 3.3 Transaction Details

- The primary amount is shown in the original currency. Foreign-currency transactions append "≈ base amount" (`≈ 基准金额`) or "Not converted (not yet included in totals)" (`未换算（尚未计入合计）`).
- Foreign-currency transaction details show: transaction currency, base currency, converted amount, transaction exchange rate, rate source, and rate recorded time.
- Rate sources: base currency 1:1, manual, set during base-currency change, historical transaction backfill, base currency at import, not set.

## 4. Me and App Settings

### 4.1 Metric Customization

- Available metrics: transaction count `transactions`, categories `categories`, tags `tags`, merchants `merchants`, income `income`, expense `expense`, and net `net`. The first four are the default; at least one and at most four must be kept.
- `ManageMetricsEditor` uses add/remove and move up/down to adjust order; the configuration is saved in `app_settings.metrics_config` (JSON) and preserved across backup restore.
- Top metrics remain tappable: transaction count goes to the ledger root; categories/tags/merchants open their management pages; income/expense/net open an all-time search for the corresponding type (using the base currency at that time).
- ManageHome removes the explanatory page footer; sections are "Transactions & Categories / Data & Privacy / App Settings" (`记账与分类 / 数据与隐私 / 应用设置`).

### 4.2 Language

- The new `AppLanguage`: Follow System `system`, Simplified Chinese `zh-Hans`, English `en`, stored in `app_settings.language` (schema v6).
- Resolution rule: when the system is Chinese → zh-Hans, otherwise → en; an explicit choice takes precedence.
- After switching, `AppModel` immediately updates `L10n.locale`, and `RootView` rebuilds the Tab roots with the locale as the id to refresh navigation bar/tab text; if the user is on a secondary page, they may be returned to that Tab's root (this is the explicit behavior of switching language).
- The string catalog `Localizable.xcstrings` (742 entries, all with English) is used for SwiftUI literals and dynamic templates; `LocalizationFallback.json` supports `L10n.localized`'s exact lookup and `%arg` templates. Date headers/weekdays/quarters, numbers, and currency display all follow the locale.
- Business data (user transactions, category names, tag names, etc.) is not machine-translated.

### 4.3 Restore Default Settings

- Located on the "Me → App Settings → Appearance & Preferences" (`我的 → 应用设置 → 外观与偏好`) page, with the button `settings.resetDefaults`; tapping first shows a confirmation whose text clearly lists what is affected.
- Only ordinary display preferences are reset: language = Follow System, appearance = Follow System, default transaction type = expense, top metrics = the default four, ledger time span = default month, home grouped state returns to day grouping, backup reminder days = 30. After display preferences are reset, the home page immediately returns to the default span/grouping.
- **Not reset**: all ledger data, categories/tags/merchants, custom icons, favorite categories, the base currency, saved rates and transaction-rate history, and tip records (local non-consumable state is managed by StoreKit itself). Therefore no business data is deleted, and the meaning of saved amounts is not changed.

## 5. Data Management (JSON-only)

- The UI offers only "Ledger Overview" (`账本概况`) and "Full JSON Backup" (`JSON 完整备份`) export/restore; CSV export buttons, CSV import, and XLSX import entry points are no longer provided.
- The "Backup Contents" (`备份内容`) explanation has 4 items: ledger, categories/tags/merchants, custom icons, and settings and exchange-rate data (the implementation includes v7's `exchange_rates` and `transaction_rate_history`).
- The restore flow is retained: file selection → structure/version/unique-constraint/foreign-key and exchange-rate validation → preview confirmation → write safety copy → atomic replacement → keep original data on failure.
- Old v1–v6 backups can still be restored; single-currency backups from before v7 backfill `original_currency/base_currency/base_amount_minor/exchange_rate/rate_source=legacy_backup/conversion_status=converted` from the top-level currency, without rewriting the original amount.
- For compatibility with older versions and internal tests, code and unit tests such as `ImportFlowView`, CSV/XLSX parsing, and `CSVExportService` are retained, but there is no user-reachable UI entry point.

## 6. Multi-Currency and Exchange Rates (schema v7)

### 6.1 Data Semantics

`transactions` gains add-only columns:

| Field | Semantics |
| --- | --- |
| `original_currency` | ISO 4217 code of the original currency actually used by the transaction |
| `base_currency` | The base currency when this snapshot was saved |
| `base_amount_minor` | Base amount converted at the exchange rate (integer minor units); NULL when unconverted |
| `exchange_rate` | 1 original-currency unit = ? base currency units, decimal string |
| `rate_source` | `base` / `manual` / `legacy` / `base_change` / `import` |
| `rate_recorded_at` | The recorded time at which this rate was used |
| `conversion_status` | `converted` / `unconverted`; old rows without it fall back to converted using the old amount |

- `amount_minor` always represents the **original-currency** integer amount and is not rewritten when the base currency changes. Pre-v7 historical transactions are backfilled once: original/base = the currency set at the time (default CNY), rate=1, base_amount_minor=amount_minor, source=legacy, status=converted.
- Added `exchange_rates(id, base_currency, currency, rate, source, updated_at)`: unique on `(base_currency, currency)`; holds the saved-rate prefills for each base currency.
- Added `transaction_rate_history(id, transaction_id FK CASCADE, base_currency, base_amount_minor, exchange_rate, rate_source, rate_recorded_at, archived_at)`: archives the old snapshot before editing financial fields or changing the base. The original-currency amount is not stored twice.
- Exchange-rate conversion uses `Decimal` and integer minor units: `Decimal(minor) / 10^原币小数位 × rate × 10^基准小数位` (the exponents are the original-currency and base-currency fraction digits), finally `.plain` rounded to an integer. Rejects 0, negative numbers, empty values, non-decimal values, and non-ISO codes; no binary floating point is introduced.

### 6.2 Currency Catalog and Display

- `CurrencyCatalog` comes from `Locale.Currency.isoCurrencies` (308 currencies), with common codes added; `fractionDigits` comes from the Foundation currency formatter; names are localized in the current UI language.
- A new database's setting is recommended by `CurrencyCatalog.recommendedBaseCurrency` according to the system region; existing settings **do not automatically** change the base.
- `CurrencyDisplay.baseCurrency` stays in sync with settings, and `Money.currency/grouped/signed...` supports an explicit `currencyCode`. Existing CNY test outputs such as `¥8,500.00` remain unchanged in the zh-Hans/CNY context; other currencies (JPY 0 decimals, KWD 3 decimals) display correctly.

### 6.3 Summaries and Search

- All totals (home/search/analytics/groups/categories) use `statisticalBaseMinor`; `nil` (unconverted) is not counted in income/expense/trend/categories/net.
- `SearchResultPage.unconverted` and `AnalyticsSnapshot.unconverted` are arrays of `UnconvertedCurrencyBucket`; they aggregate original-currency amounts and counts by currency and type. Home, search, and analytics all render a separate `UnconvertedCurrencySummary` and explicitly state "Not included in totals" (`未计入合计`).
- Counts/transaction counts still include unconverted records; users can open details or edit to add a rate. Search amount bounds and amount sorting use the converted base-amount SQL expression.
- Summaries are always displayed in the base currency; ledger rows/details' primary amounts are always in the original currency. Converted amounts are never conflated with original amounts.

### 6.4 Currency and Exchange-Rate Settings (Me → App Settings)

- New "Currencies & Rates" (`货币与汇率`) page (`manage.currency`): shows the current base; `currency.base.pick` opens base selection; shows the saved-rate list for that base, `currency.rate.add` adds a rate, and tapping a rate allows editing/deleting; `currency.rate.value` is the decimal rate, validated before saving.
- Saved-rate management only affects prefill values for future entries and prefills for subsequent base-currency conversion; it never changes existing transactions' rate snapshots.
- Base-currency switching (`CurrencyMigrationService.changeBase`):
  1. After selecting a new base, `BaseCurrencyChangeSheet` is shown;
  2. Every distinct original currency in the ledger other than the new base is required to have a valid rate; `currency.migrate.confirm` is disabled when a rate is missing/invalid. A missing rate must block the change;
  3. Only after the user sees "Change base currency?" (`确认切换基准货币？`) again does a single database write transaction archive old snapshots per transaction, recompute `base_amount_minor`/`exchange_rate` (source=`base_change`), write the new base's saved rates, and update `app_settings.currency`;
  4. Original-currency amounts, original-currency codes, categories, and other business data remain unchanged; exchange-rate records for the old base are retained; on error, the transaction rolls back and settings are unchanged;
  5. With no transactions, the base can be switched directly.
- The first version has no online exchange-rate API and does not connect automatically at launch; a future optional automatic-rate provider is reserved via the `ExchangeRateProvider` protocol (returns a decimal string; failure must not block entry).

## 7. Backup, Compatibility, and Acceptance

- `LedgerBackup.schemaVersion = 7`; the encoded fields append `exchange_rates` and `transaction_rate_history` (optional so old backups can be read). Validates ISO codes, that the base matches settings, that rates are unique/valid, and that history references existing transactions; import happens within a transaction, and after restore `quick_check`/foreign keys/counts are validated.
- Restoring old v1–v6 backups does not alter original amounts; legacy single-currency data is backfilled into v7 snapshot fields (values remain equal to amount). Schema assertions in all relevant tests are updated to 7.
- Acceptance lines that must pass:
  - Original-currency amounts and base amounts are separate; an unconverted 10,000 JPY is never treated as a base amount of 10,000;
  - Changing saved rates leaves historical transaction amounts and rates unchanged;
  - Editing amount/rate/original currency or switching the base writes the old snapshot to history;
  - A base switch missing any required rate is blocked and the original database is unchanged;
  - Currency decimal places, the unconverted section, JSON backup round-trip, and old-schema upgrades all have automated coverage.

## 8. Change Boundaries and Unfinished Items

- No network, account, sync, automatic exchange-rate API, OCR, ads/tracking, or new third-party SDK has been introduced.
- There is no real-device payment verification via App Store Connect / TestFlight / Sandbox, nor tap-to-install acceptance on a real iPhone; related pre-release items remain in the delivery report.
- Financial calculations support only one base currency and transaction snapshots; no budget/report recalculation, FX-gain accounting, or automatic data retrieval is provided.
