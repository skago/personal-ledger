# Development & Testing Conventions

> [简体中文](development-testing-conventions.zh-CN.md) · Applies to Personal Ledger / 账页

These rules bind both implementation and UI tests. When a user-facing interaction changes, update the implementation, accessibility identifiers, and test assertions in the same change. Simulator evidence never substitutes for real-device evidence.

## 1. Back navigation & state

- Multi-level drilldown returns one level at a time and preserves the source state:
  - Analytics → category statistics (sheet) → search → transaction detail.
  - Back from detail returns to search; back from search returns to **category statistics** with scope, hierarchy level, chart style and time range intact.
  - Only dismissing the category panel returns to the Analytics root.
- Never dismiss a detail context and drop the user at the root. If a sheet must be dismissed to push search, restore it when the path returns to the root.

## 2. Date pickers

- Ledger, Analytics and Search share `TimeRangeBar` / `TimeRangePickerSheet`; don't fork a visually similar date control.
- The left-side range title, date format, typography and previous/next controls match between 明细 and 图表. Search may keep its extra existing spans but uses the same component.
- Ledger and Analytics use the same `quickVisibleLimit` (2) for the date strip: at most two explicit span buttons plus the selected-span dropdown. A wider screen must not add a standalone 更多 button to one page.
- Weeks start on Monday; both range endpoints are inclusive; use local-calendar `DateOnly` arithmetic.
- Date-component changes must update UI assertions for both screens.

## 3. Amount presentation

Applies to Ledger, Analytics/category stats, search summary, transaction detail and the My headline metrics.

- Primary amount text is the system primary text color (black) for both income and expense. Do not use red/green or colored signs to distinguish.
- Do not show `¥`/`$` currency symbols or a leading `+`.
- Income: digits only (`9,700.00`). Expense: leading `-` (`-3,527.30`). A negative net gets `-`; a positive net gets no `+`; zero has no minus.
- Keep grouping separators, the currency's decimal precision, tabular digits and right alignment. Display changes never modify minor-unit data or conversion precision.
- Day/week/month group totals use a visibly smaller `caption` size than the date title and gray text; expense keeps its `-`, income has no `+`.
- A foreign amount is unsigned except for the expense minus and uses an ISO suffix (for example `-50.00 USD`); the converted base line is `≈ 360.00`.
- Assertions use labels like `收入 9,700.00` / `支出 -3,527.30`, never `+¥` / `-¥`.

## 4. Charts & category statistics

- The top-right category-statistics control uses `chart.pie.fill` directly and has identifier `analytics.categoryStats.open`.
- Category statistics always show a chart with a visible-text 条形图 / 饼图 switch, pie by default. No hidden, icon-only expand/collapse chart.
- Pie is a donut whose **center always shows 总计 and the range total**, never the selected category. Dragging rotates the sectors themselves; the fixed triangular pointer at six o'clock selects the sector underneath. Other sectors are not dimmed. Under the pie, show the selected category's colored percentage pill followed by the “name + amount + chevron” detail row; tapping that row opens the filtered detail search. Pie mode does not repeat the full category list—other categories are selected by rotating or by switching to bar mode.
- Bar is a “total + ranking” list: a total heading/amount above amount-descending category rows, each with icon, name, share, amount and a thin colored progress bar sized relative to the largest category. **Tapping a category row opens its detail search directly** (same as a normal list row; no separate selection step or second card).
- **Colors distinguish categories, not income/expense.** Each category prefers its configured `color`. When categories in the current chart share a color, the first by amount keeps it and the rest get unused entries from a fixed fallback palette (generated golden-angle colors if exhausted). Pie, bar, selection pill and all scope/level views share one assignment table. The mapping is read-only and never written to the database; do not fall back to income/expense tints.
- The trend shows all buckets when ≤7; when longer it supports horizontal swipe and a 查看全部 / 收起全部 toggle. Changing range or granularity resets to the default visible window. Tap-to-select and horizontal drag must work together: never cover the chart with a `chartOverlay` tap container that steals native scrolling; use a chart gesture such as `chartGesture`. UI tests must assert that swiping changes the visible window, not merely that it does not crash.

## 5. Quick entry: categories & currency

- In the category sheet, seeded categories have a 默认 badge and user-created categories a 新增 badge. System 待分类 is not selectable.
- A category is not a save prerequisite: a quick entry without a selected category is saved into the system 待分类 for its income/expense type and must never be blocked. A short hint explains the fallback. The repository normalizes `categoryId == nil` to the matching system category; clearing a category during editing follows the same rule.
- Built-in defaults: 支出一级 餐饮、交通、购物、居家、娱乐、医疗、教育、其他支出; children 早餐/午餐/晚餐/零食, 公交/地铁/打车, 日用品/服饰/数码, 房租/水电; 收入 工资、奖金、投资收益、兼职、其他收入. The two system 待分类 entries are not selectable.
- 常用分类 holds at most five items. Until customized it is derived from usage (or order when unused); after editing it follows the user's choice. It is not the same as built-in categories.
- “交易货币” in Quick Entry is controlled by My → 货币与汇率 → 记一笔时显示交易货币, **off by default**. Off: new entries use only the base currency and hide currency/rate inputs and the amount's currency code. On: show ISO currency, rate and other-currency choice.
- Existing foreign transactions keep their original currency and rates regardless of the toggle. Turning the toggle off returns a new entry form to the base currency; never perform an implicit 1:1 conversion.

## 6. My → top metrics editor

- The editor always shows every available metric in two groups: **已显示（n/4）** and **未展示**.
- Shown supports reorder/remove. Not shown keeps all remaining metrics visible; at four shown they remain visible but disabled with a “remove one first” explanation.

## 7. Typography and assets

- Only system SF Pro / PingFang SC and system symbols. No unlicensed third-party fonts, icons or illustrations.
- Use tabular digits for amounts. Never shrink key amounts below a readable size to win layout space.

## 8. Test consistency (Definition of Done)

- Update UI tests with every UI/interaction change; don't leave outdated assertions passing against different behavior.
- A state-machine or drilldown change needs a UI test for drill → back → source screen and state.
- UI tests run on the isolated `-uiTesting` store, never the real ledger.
- Simulator and real-device results are reported separately. No real-device interaction claim without real-device evidence.
- Run affected tests before committing; the full suite is `PersonalLedgerTests` + `PersonalLedgerUITests`. Keep the device unlocked and complete the XCTest passcode prompt for real-device runs.

## 9. Toasts

- Success confirmations use `showSuccessToast(_:once:)` with a stable action-type key (saved transaction, deleted transaction and so on): **each action type shows only its first success**. Keys live in device-local preferences, not ledger backups; different action types are independent.
- Errors, warnings, filter-exclusion explanations and clipboard confirmations always show and never use the one-time path.
- Toasts use the app's theme card surface, border, primary text and semantic icon—not white text on a black pill. The surface follows `Color.ledgerCard` / `Color.ledgerHeroBorder`.
