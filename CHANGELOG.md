# Changelog

> **English** · [简体中文](CHANGELOG.zh-CN.md)

All notable user-visible changes to Personal Ledger. Version numbers follow
`MARKETING_VERSION` in `project.yml`; database schema versions are called out
separately.

## 1.8.8 — 2026-12-22

- **Entry and trend interaction fixes (2026-12-22).** Success confirmations after saving, deleting, category/tag changes and backups now use the app's warm card style (theme surface, border, primary text and semantic icon) instead of white text on black. Each successful action type shows its stable-key confirmation only once; the marker is device-local and excluded from backups. Errors, warnings, filter-exclusion explanations and “copied” feedback still show every time. A quick entry saved without a category now records into the system 「待分类」 for its income/expense type instead of being blocked; edits that lose a category follow the same rule. The income/expense trend now selects with `chartGesture` instead of a `chartOverlay` tap layer that stole native scrolling, keeping tap-to-select while fixing horizontal swipe on iOS 18+, and exposes its visible bucket range. Schema, backup format and version are unchanged. Follow-up review fixes: toast cards no longer intercept taps and are localized once; enabling/disabling App Lock or a category use separate one-time toast keys; trend taps round to the nearest bucket; the review view now uses `FinancialReviewDateState`; wrapped amount sentences drop only leading whitespace at a line start; related-bill `loadMore` is generation-guarded against same-tab stale responses; Localizable.xcstrings was restored with only the 3 new translated keys and unrelated pbxproj churn was removed. Unit **263 / 263** pass; all **88 UI test methods** pass (49 main-class + 18 focused + 24 remaining classes). See docs/product/P4.1.3-REVIEW-FIX.md.
- **P4.1.3 quality / UX / privacy closure (2026-12-22, awaiting independent review).** Pagination failure now uses an explicit idle/loading/failed state: preserved loaded rows, no automatic retry loop or repeated toast, manual retry, period-switch cleanup, and stale-request isolation. Added an injectable review clock and system time-change/day/timezone notifications; a historical month selected by the user is not reset across midnight. Large amounts (CNY/USD 12,345,678.90, JPY/KRW 123,456,789, KWD 123,456.789, negative net, long symbols and English labels) use a measured 3/2/1-column grid plus atomic amount-token wrapping; AXL/XXXL screenshots found and fixed split digits, truncated related-bill rows and clipped period tabs. Natural copy replaces “本月变化”, “反向变化” and mechanical count wording; month-aware headlines, two leading sources + “等 N 个分类”, one scope note and a “查看完整统计说明” help topic were added. Completed 3 language × 3 type size × 2 appearance matrix on iPhone 17, plus 16e / 17 Pro Max condition runs; fault injection, data-refresh, full old-60 + P4.1.2 14 + P4.1.3 12 = 86 UI test methods (255 unit tests) pass. Fixed the missed `FileTimestamp` / `C617.1` privacy-manifest declaration and its test. Release build excludes all DEBUG fixtures. See docs/product/P4.1.3-QUALITY-REPORT.md, P4.1.3-TEST-REPORT.md, P4.1.3-PERFORMANCE-REPORT.md, P4.1.3-SCREENSHOT-INDEX.md and P7-RELEASE-READINESS.md.
- **P4.1.2 monthly financial review (2026-12-22, awaiting independent review).** Added the formal monthly review from 统计 → 月度回顾 and 我的 → 月度回顾, with previous/next month, a month picker, current-month cutoff, exact report-driven change insight and basis, four-month streak, and empty / single / unconverted / insufficient-history / snapshot-error states. Related bills switch between current and previous (or the four streak months), paginate the eligible-only queries and reuse the existing detail / edit / delete flow. A session-level amount-hide switch covers every amount, percentage, original-currency value and accessibility label; entering an existing detail page from hidden mode requires an explicit confirmation. Fixed the month-end completion boundary (`asOf > end`) and added a distinct previous-period-unconverted-only comparison state. Localized in Simplified Chinese, Traditional Chinese and English; Dynamic Type reflow verified. 251 unit tests (15 new) and 14 new P4.1.2 UI tests (functional, screenshot, 50k performance) pass; Release build excludes the DEBUG review fixtures. Version, schema v7, permissions, StoreKit and dependencies are unchanged. See docs/product/P4.1.2-UI-IMPLEMENTATION.md and P4.1.2-TEST-REPORT.md.
- **CSV column-count guard (P2.6).** A record with a different number of fields from the CSV header is rejected before table normalization (with logical record number, physical line, expected and actual columns). Quoted commas, multiline notes, empty fields and trailing empty fields still work; XLSX is unchanged. The service and UI now both exclude same-ID content conflicts unless a per-row decision explicitly keeps them; keeping one assigns a new ID and never overwrites the original.
- **Help, feedback, privacy and open source (P3.1).** Me → Help & feedback has 13 offline topics plus GitHub Issues / Discussions / private security routes with a privacy reminder. About now exposes privacy, support page, source, and the Ledger MIT / GRDB.swift 7.12.1 / ZIPFoundation 0.9.21 license texts. The feedback form shows a preview, copies the text and (if a real mailbox is configured later) opens the system mail composer; the support email is still unset, so no fake address or dead button is shown.
- **Three languages (P3.2).** Added Traditional Chinese (zh-Hant) alongside Simplified Chinese and English, with system-following and manual switching. 1,533 string-catalog entries have en and zh-Hant values; runtime fallback templates now keep placeholders and choose the most specific match. Fixed many pre-existing interpolated `Text` strings that had been showing source Chinese in English.
- **Preset categories and regions (P3.3).** Seeded categories are translated for display only by stable ID when the stored name is still the seed name; renamed, user-created, imported and same-name-different-ID categories stay verbatim. CSV export, import matching and backups keep canonical names. Device region is composed with the selected interface language for date, number and currency formatting (ten-region matrix tested).
- **Accessibility and evidence (P3.4).** Fixed English category-tile truncation and accessibility-size clipping of home totals. Added trilingual 16-screen screenshot sets, plus dark and accessibility-large-text evidence. VoiceOver on a real device remains an owner verification item.
- **P3.6 accessibility and review fixes.** AccessibilityXL/XXXL entry flow now reflows the type switch, favorite categories, category grid and keypad; Delete and Done get full-width rows, all actions stay above the floating tab bar and were exercised by real income/expense save/delete/clear/back UI tests in all three languages. Preset category editor shows the localized name but saves the stored seed name unless the text is really changed. Copy audit removes `%argth` and internal database/record jargon, uses count-neutral English, and localizes DEBUG demo merchants/tags/notes plus the import fixture. The backup reminder is compact and links to its offline help topic. See [P3.6-UX-REVIEW-FIX.md](docs/product/P3.6-UX-REVIEW-FIX.md).
- **P4 engineering study (not implemented).** Annual review report and bulk transaction edit were assessed separately; annual report is recommended first. See [P4-FEATURE-ASSESSMENT.md](docs/product/P4-FEATURE-ASSESSMENT.md).
- **Version and tests.** `1.8.8 (21)`, schema v7 unchanged. Full local suite: **186 unit tests + 60 simulator UI tests pass**. See docs/product/P3.6-UX-REVIEW-FIX.md, P3-LOCALIZATION-COVERAGE.md and P3-HISTORICAL-COMPATIBILITY.md.

## 1.8.7 — 2026-12-20

- **Safety-copy management and user-controlled rollback.** Data Management → Safety copies lists each pre-restore copy's creation time, size, readable transaction count, date range and details; supports export, restore from that copy and explicit deletion with confirmation. Corrupt or incompatible files are isolated and explained without hiding others. Every restore or import first writes a fresh, uniquely named, atomic safety copy; a failed safety write stops before any destructive restore. Full restore, scoped merge and CSV import are serialized in-process. Restoring a safety copy adds exactly one new safety copy and does not recurse. Existing safety copies are never deleted automatically.
- **CSV export now preserves v7 multi-currency data.** The export has 15 stable columns: record ID, date, direction, original amount / currency, base currency / amount, historical rate, conversion status, two category levels, tags, merchant, note and source record ID. Original amounts use each currency's real decimal places (CNY / USD / JPY / KRW / KWD tested); unconverted foreign rows keep base amount / rate blank and use `unconverted`; no current rate is substituted. UTF-8 BOM, CRLF, CSV quoting, exact decimal formatting and reversible spreadsheet-formula protection are covered. CSV is explicitly not a full application backup.
- **CSV import is a reviewable, transactional flow again.** Mapping detects the new currency fields plus record ID / source record ID. Files without a currency column require a visibly chosen and confirmed default currency; conflicting base currency, invalid currencies, wrong decimal places and inconsistent rate / base amount produce row-numbered issues. Preview shows valid / invalid / certain / suspected / unconverted counts. Certain duplicate IDs are always skipped; content-only suspects are shown but not skipped by default, so genuine identical purchases remain importable. Imported record IDs are preserved, the pre-import safety copy is created first, every write happens in one transaction and failure rolls back the batch, new categories, tags and bills together. Large-file parsing, analysis and writing run off the main actor.
- **In-app backup reminder (no notifications).** Data Management shows a lightweight inline card when real transactions exist and there has been no independent full backup for 7 / 30 / 90 days (default 30, can be off). It has direct full-backup export and “remind later (7 days)”, never blocks entry or opening a screen, and does not request notification / push / background permission. Local automatic snapshots, CSV, scoped backups and in-app safety copies do not count; a successful external-folder write or confirmed full JSON / exported-safety-copy write does, without claiming cloud sync is verified.
- **Version and tests.** `1.8.7 (20)`, schema v7 unchanged. Added safety-copy, reminder, multi-currency CSV and performance tests; **139 unit tests and 49 simulator UI tests pass**. Full counts and performance evidence are in `docs/product/P2-DATA-SAFETY.md`.

## 1.8.6 — 2026-12-20

- **Per the owner decision, all old Pro gates are removed.** Custom headline metrics, photo category icons, automatic backup (including 5/10/20 retention and Back Up Now), scoped backup export, selective merge and restoring already-generated scoped backups are all free. Free and Pro users no longer differ on these features. D-01–D-04, D-14.
- **Central feature-access table.** Added `LedgerFeature` / `FeatureAccessPolicy` / `AppModel.canUse(_:)` (`Domain/FeatureAccess.swift`). StoreKit entitlement and feature access are separate; all five legacy gates are `.everyone` now. Future approved features can move to `.pro` and later to `.everyone` by changing this table and tests, without rewriting business code or data.
- **Automatic backup no longer depends on entitlement.** `AutoBackupController` no longer uses a purchase check; old settings, folders, bookmarks and backup files stay intact. `RootView` no longer waits for StoreKit; StoreKit being unavailable, offline or absent does not affect current features.
- **No empty Pro sale.** The `manage.pro` sales row is removed. The Pro page is now a “Pro plan / not for sale yet” explanation without purchase or restore buttons, product loading, or claims that now-free features are Pro. `ProStore`, the local `com.personalledger.ios.pro` non-consumable test configuration, currentEntitlements / Transaction.updates / AppStore.sync / purchase / restore and all five StoreKit Testing tests remain.
- **Copy and tests.** About, data management, restore confirmation, category editor, Me and zh-Hans/English resources now reflect the actual free behaviour. Added central-policy tests, a no-entitlement auto-backup test and a free scoped-backup-restore test; replaced the old “entitlement blocks auto backup” assertion. **115 unit tests and 48 simulator UI tests pass**; the `v1.8.5` tag/history is unchanged.
- **Not done in this pass:** CSV UI, safety-copy rollback UI, backup reminders, help/feedback, full Traditional Chinese, brand rename, new Pro features, tipping, user segmentation, App Store submission — all deferred.

> The 1.8.5 Pro split was an unapproved pre-release experiment and is corrected by this version. The 1.8.5 tag, commit and public Release record remain historical.

## 1.8.5 — 2026-12-20

- **Business model: free download + one non-consumable, one-time Ledger Pro purchase.** Removed the four consumable tip products (`coffee.*`), which were never created in App Store Connect, plus their code and local config. `ProProductID` in `Info.plist` and the local StoreKit config now agree on one `com.personalledger.ios.pro` (Non-Consumable; one-time, not a subscription).
- **The free version keeps the core:** one-page entry, ledger, search, income/expense trend, category charts, manual multi-currency, full JSON backup and full-replace restore, App Lock, language and appearance. **Pro unlocks** automatic backup, scoped backup and selective merge, custom category icons and headline-metric customization; it does not lock viewing, export or security features.
- **StoreKit entitlement:** `ProStore` reads `Transaction.currentEntitlements` at launch and observes `Transaction.updates`. Purchase, Restore Purchases, cancel, failure and product-unavailable states have UI; the entitlement can be restored on another device with the same Apple Account. The automatic-backup controller also checks the entitlement closure, so a free user cannot write snapshots from the background; an existing enabled preference is kept and resumes after unlocking. A new free-gate UI test verifies core features remain usable.
- **Copy and compliance material:** About, metadata, Review notes, privacy policy, support, IAP setup sheet and the release checklist now describe Pro. The privacy policy still says no data is collected; StoreKit is used for the optional Pro entitlement check and purchase/restore. Added “included in the free version” and Pro capability descriptions.
- **Tests:** simulator **110 unit tests + 47 UI tests** pass (new `ProStoreTests`, automatic-backup entitlement-gate test and free-plan Pro-gate UI test; the five old tipping tests became non-consumable Pro StoreKit Testing). Version **1.8.5 (Build 18)**, schema remains v7; the `v1.8.4` / `v1.8.3` commits and tags are unchanged.

## 1.8.4 — 2026-12-20

- **Privacy manifest now covers required-reason API use.** `PrivacyInfo.xcprivacy` declares `NSPrivacyAccessedAPICategoryUserDefaults` / `CA92.1` for the app's own `UserDefaults` and `@AppStorage` preferences, time-range selection, automatic-backup status/bookmarks and App Lock flags. A category-by-category audit found no app use of file-timestamp, disk-space, boot-time or active-keyboard APIs. No tracking or data collection was added. Added `PrivacyManifestTests` and the bilingual audit document.
- **Public privacy policy and support pages.** Added English and Simplified Chinese pages (GitHub Pages, `docs/privacy/`, `docs/support/`) covering local storage, user-initiated backups, StoreKit tips, Face ID/Touch ID/passcode and App Lock limits, export/restore/delete paths, and contact routes.
- **App Store submission pack.** Added bilingual store metadata, App Review notes, the privacy-label recommendation, a screenshot plan and the required-reason audit; refreshed the 1.8.4 screenshot set. Renamed the READMEs to “账页 / Ledger” and updated outdated chart, backup and privacy text.
- **Fixed stale About copy.** Removed the CSV-export wording for a feature that has no user-facing entry; the About page now describes full JSON backup and JSON / .plbackup restore. Updated English and fallback strings. No ledger-format or business-data change.
- Version bumped to **1.8.4 (Build 17)**; schema remains v7. No new product features; the privacy-manifest change alters the binary, so the v1.8.3 tag/commit were left untouched.
- Added a minimal GitHub Actions CI workflow (XcodeGen + unit tests). Full simulator regression: **109 unit tests + 46 UI tests** passed.

## 1.8.3 — 2026-12-20

- Category-chart colors now identify categories rather than the two income/expense types. Each category prefers its configured color; collisions in the current chart get unused entries from a fixed categorical fallback palette, with golden-angle generation only after the palette is exhausted.
- The same color assignment drives the pie slices, bar progress bars and selected-category percentage pill for the current scope and hierarchy level. The old income/expense color legend is replaced by a note that colors distinguish categories only.
- Added 3 unit tests for preferred colors, collision resolution, large category sets and deterministic assignment. Full suite: 108 unit + 46 UI tests.

## 1.8.2 — 2026-12-20

- Pie and bar category statistics now follow the supplied 随手记 screen recording. The pie is a genuinely rotatable ring: the center stays on 总计/total, a fixed six-o'clock pointer selects the slice, and the area below shows the colored percentage pill plus that category's name, amount and chevron for drilldown. The duplicate category list is gone from pie mode.
- Bar mode is now the recording's total + ranking list: a large total heading followed by amount-descending category rows with icons, shares, amounts and colored progress bars. Tapping a row opens the filtered detail search directly (no two-step selection card).
- Updated the public conventions and UI tests for the new interaction; 105 unit tests and 46 UI tests remain the full suite.

## 1.8.1 — 2026-12-20

- Analytics date strip: the quick-span strip now has the same two-button cap as Ledger, so both show 年 / 季度 plus the selected-span dropdown (月⌄); the extra 更多 button is gone.
- Category statistics charts are two-step interactive: drag around the pie ring to rotate/select a category, or tap a bar; the other marks dim, the donut center and a category card show its name, amount, share and count. Tapping the card opens the filtered transaction detail, and Back still restores the category statistics panel.
- Added UI coverage for both chart styles and the shared date-strip layout.

## 1.8.0 — 2026-12-19

- Amount presentation is now one convention across Ledger, Analytics, Search, transaction detail and the My headline metrics: black tabular digits, no currency symbol and no leading plus; income is unsigned, expense uses a leading minus, a negative net keeps its minus. Day/week/month group totals use a smaller caption size and gray. Foreign-currency rows use an ISO suffix only.
- Analytics: replaced the ellipsis-style menu with a direct pie-chart category statistics button. Category statistics always show a chart with a visible 条形图 / 饼图 switch (pie default), colored slices, center total and row-level tap drilldown. Longer trend windows expose 查看全部 / 收起全部 in addition to horizontal drag. Returning from search or transaction detail after a category drilldown restores the category statistics panel with its scope, level, chart style and range.
- Quick entry: built-in categories show a 默认 badge and user-added categories 新增. Transaction currency input is opt-in under 货币与汇率 (off by default): off hides the currency selector, rate field and amount currency code and keeps new entries in the base currency; on exposes the multi-currency inputs. Existing foreign transactions are not rewritten.
- My → 顶部统计 now always lists every available metric in 已显示 and 未展示 groups. At four shown, the remaining metrics stay visible but cannot be added until one is removed.
- Added the shared development/testing conventions for amount display, date controls, drilldown return state, category/currency behavior, metrics editing and test parity. No schema or business-data changes; system fonts only.

## 1.7.2 — 2026-12-19

- Short app name: the Home-screen label is now **账页** in Simplified Chinese and **Ledger** in English, replacing the longer “Personal Ledger”. The visible about, lock-screen, privacy and backup-location copy follows the same short name.
- Bundle identifier `com.personalledger.ios`, project/target names, data paths, automatic-backup locations and the repository product name are unchanged, so existing ledgers and backups are unaffected.
- No database schema or business-data changes. No new font or visual asset was added.

## 1.7.1 — 2026-12-19

- **One-page quick entry:** opening “记一笔” now stays on a live amount editor and keypad instead of a separate category-first screen. Favourite/recent category shortcuts sit above the amount; the current category is always a visible selector. Tapping it opens a large category sheet, and choosing a leaf returns directly to the same form with every field preserved.
- Switching income/expense still clears the incompatible category, but keeps amount, date, note, tags and merchant, and no longer replaces the editor with a category grid. The four bottom tabs and back-to-origin behaviour are unchanged.
- All affected UI flows were updated for the category sheet. No database schema or business-data changes.
- Verification: 105 simulator unit tests + 43 UI tests passed. Release V1.7.1 installed and launched on the physical iPhone with an unchanged ledger; real-device V1.7.1 UI interaction remained blocked by the XCTest code-74 handshake/passcode timing gap.

## 1.7.0 — 2026-12-19

- Bookkeeping-first Home: a warm paper canvas, compact inline title, a single summary surface, search/grouping controls in the navigation bar, a prominent accent “记一笔” action, one-line day totals that omit zero and redundant values, a shorter detail line, and no decorative row chevrons. Base-currency rows no longer repeat the currency symbol; foreign-currency rows keep their original currency label.
- Faster quick entry: the ISO currency code sits beside a lighter amount display instead of inside it; keypad and helper typography are larger and easier to tap; redundant category instructions are removed. When no favourite categories are configured, up to five recently used categories appear as one-tap shortcuts.
- English Home: the visible entry count now uses the localized runtime template (`Entries: N`) instead of interpolation falling back to Chinese.
- Feedback: longer toast explanations now remain on screen for 3.5 seconds, so a message about a newly saved entry being outside the current filter stays readable after the tab transition.
- Typography stays entirely on the system SF Pro / PingFang SC stack. No bundled, downloaded, or third-party fonts or design assets were added. No database schema, transaction, category, currency, backup, or other business-data changes.
- Performance and stability: screen reads, statistics and JSON backup/restore work run off the main thread with cancellation; analytics caches its base/bucket/detail queries; the home grouping list renders recursively without a flattened copy; grouping/date parsing and the Me overview avoid repeated work. Database schema remains v7.
- UX: search filters respond immediately (debounce only while typing a keyword); larger 44pt hit areas for compact controls; visible progress while creating/reading backups; custom icon decoding is cached; the analytics axis respects the active base currency.
- Tests: added performance baselines for save/edit/backup and UI launch/scroll/search/resume metrics, plus async-equivalence, totals, tag-batch, grouping and icon-cache regression tests. See the V1.6 performance report.
- Added a single-day analytics trend regression (week/month/year rendering, tap selection and horizontal swipes) and restored real-device XCUITest. The simulator suite is 105 unit + 43 UI tests; 11 targeted UI flows passed on the physical iPhone.

## 1.6.1 — 2026-12-19

- Fixed a real-device crash in the analytics trend chart. The scrollable chart used categorical string x-values and enabled chart scrolling even with a single bucket; Swift Charts could trap during a scroll-geometry update. The chart now plots a stable numeric bucket index, keeps the same labels/tap behavior, and only enables horizontal scrolling when there is more than one screenful of buckets.
- No database schema, transaction, category, currency, backup or other business-data changes.

## 1.6.0 — 2026-12-18

- Analytics: category statistics now live in a dedicated sheet opened from the always-visible top-right More menu, instead of below the detail list. Long ledgers can no longer bury the entry. The sheet keeps the type/level switches, share note, legend, bar/pie charts and category rows; tapping a category closes the sheet and opens the filtered search with the analytics state preserved.
- Time-range bars: shortcut spans (year / quarter / month / week / custom, plus search's wider set) now lay out horizontally. As many as fit stay inline; the rest are in an overflow menu, whose label shows the current span when that span is hidden.
- UI tests cover the always-reachable menu, sheet navigation and state preservation, direct and overflow span selection, and the width-changing title.

## 1.5.0 — 2026-12-18

- Scoped custom export (format_version 2): filter by date range, income/expense type and category. Only selected transactions and their referenced categories, tags, icons, import batches and rate history are included; app settings and unused dictionaries are omitted.
- Selective merge restore: preview added/skipped/overwritten rows, missing categories/tags/batches, and selected totals before writing. Existing same-ID transactions are skipped by default, with an opt-in overwrite toggle. Data outside the selected range and all app settings are untouched.
- Safety: v2 scoped backups cannot be used for Full Replace (older app versions reject them instead of replacing a ledger with a subset). Merge requires the same base currency, validates first, writes a full safety copy and commits atomically.
- Full Replace remains available for format v1 complete backups. Merge supports only schema v7 backups; older backups should be upgraded with Full Replace.
- 100 unit tests + 37 UI tests on iOS Simulator.

## 1.4.0 — 2026-12-17

- Automatic backups: optional compressed full snapshots to this device, iCloud Drive or a folder chosen through the system Files picker. Device-local bookmarks, coalesced data-change triggers, foreground catch-up, BGAppRefresh, retention of 5/10/20 backups and a manual “Back Up Now” action.
- Backup format: automatic `.plbackup` files use a `PLB1` header and zlib-compressed JSON. Existing JSON restore remains compatible; restore accepts both formats. No database schema change (still v7).
- App Lock: optional system authentication (Face ID / Touch ID / iPhone passcode) when opening the app, immediate or 1/5-minute background relock, and an App Switcher privacy shield. Not an app-specific PIN and not database encryption.
- Documentation, Chinese/English localization, and tests: 93 unit tests + 36 UI tests on iOS Simulator.

## 1.3.0 — 2026-12-17

- Ledger: five time spans (year / quarter / month / week / custom), a compact
  quick-span menu next to the date button, and grouping/filter fixes.
- Analytics: revenue/expense line-and-point trend, five shared ranges,
  category type legend, signed amounts, and a separate "not converted" bucket.
- Entry: back arrow instead of cancel, Tab bar remains visible, customizable
  top metrics (1–4), per-currency decimal places and manual exchange rates.
- Localization: system / 简体中文 / English with immediate language switching.
- Currency (schema v7): original and base amounts stored separately, manual
  exchange-rate snapshots, saved rates, safe base-currency migration, history
  table, and explicit unconverted totals (never counted 1:1).
- Data: JSON-only backup/restore UI, including exchange rates and transaction
  rate history; CSV/XLSX UI entry points removed, compatibility code retained.
- Settings: "Restore Default Settings" resets display preferences only and
  preserves ledger data, icons and currencies.
- Tests: 83 unit tests + 33 UI tests on iOS Simulator.

## 1.2.0 — 2026-12-17

- Flexible five-span ledger time navigation, redesigned analytics flow,
  favorite categories, custom category icons, rewrote About and tip UX,
  StoreKit Testing-based tipping, schema v4.

## 1.1.0

- Unified navigation, ledger-focused search/filter flow, favorite categories
  and initial app polish.

## 1.0.0

- Initial local-first ledger release for iPhone.
