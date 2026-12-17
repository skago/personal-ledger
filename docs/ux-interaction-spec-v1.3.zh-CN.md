# Personal Ledger — UX Interaction Specification V1.3

> [English](ux-interaction-spec-v1.3.md) · **简体中文**

- 状态：**当前交互基线**，2026-12-17
- 取代：[UX Interaction Specification V1.2](ux-interaction-spec-v1.2.zh-CN.md)。V1.0–V1.2 规格、报告和旧截图保留为历史。
- 范围：V1.3 全球化升级，包含明细/图表/记一笔/我的页精修、中英切换、JSON-only 数据管理、多币种与汇率。V1.2 及其他未被本文件改写的数据/行为约束继续有效。
- 版本：`1.3.0 (Build 5)`；本地数据库 schema **v7**；iOS 17+。

## 0. 本轮摘要

- **明细**：在日期按钮旁增加紧凑的时间跨度快捷菜单，年/季/月/周/自定义一步切换，不改变日期按钮本身打开日期选择器的行为。
- **图表**：趋势改为收入/支出两条折线 + 数据点（不再使用并列柱）；时间跨度与明细一致，限制年/季/月/周/自定义；分类统计增加类型图例与带正负号/类型色的金额。
- **记一笔**：移除顶部「取消」，改成左上返回箭头；返回时回到原来的 Tab，并恢复搜索/图表筛选；底部 Tab 在记账时始终可见。新增交易货币与手动汇率；未换算账单可以保存，但绝不按 1:1 计入合计。
- **我的**：顶部指标可自定义（0–4 个），指标可点击下钻；分区更清晰。
- **全球化**：应用语言支持跟随系统/简体中文/English，切换后界面立即重绘；日期、数字、币种显示跟随 locale。提供「恢复默认设置」，只重置显示偏好，保留业务数据、自定义图标、常用分类、基准货币和汇率历史。
- **数据管理**：用户界面只保留 JSON 完整备份/恢复与账本概况；CSV 导入导出和 XLSX 导入的入口从界面移除（兼容代码与测试保留）。
- **多币种**：原币金额、基准金额、汇率、来源与记录时间均按交易保存快照；常用汇率只预填后续交易，不追溯修改历史账单；基准货币切换须获得所有必要的有效汇率，并在同事务中写历史快照。
- **StoreKit**：延续 V1.2 的四档一次性消耗型打赏与手动查询；V1.3 不改商品、价格或解锁逻辑。

## 1. 明细与时间跨度

### 1.1 时间条

- 仍只允许 **年、季度、月、周、自定义** 五档（`HomeTimeRangePreference.allowedKinds`）。默认月并记住上次选择；自然周期 anchor 取今天，自定义范围保留起止日期。
- `TimeRangeBar` 左侧日期按钮打开完整 `TimeRangePickerSheet`（包含五档与自定义起止日）。
- 日期按钮旁新增一个紧凑 `ellipsis` 快捷菜单 (`timeRange.quickMenu`)，菜单项为五档 (`timeRange.quick.<kind>`）。点选后立即应用、保存并关闭菜单；点日期按钮仍进入完整选择器。
- 上一周期/下一周期箭头只平移范围；自定义范围两箭头禁用。图表也使用同一组五档，不再提供「全部」和时间范围以外的额外跨度。
- 自定义日期仍为年/月/日三滚轮，开始日期晚于结束日期时禁止确认；没有结果预览。

### 1.2 流水

- 汇总仍是当前时间范围全类型的收入/支出/净额；类型筛选只收敛下方列表与分组。列表分组、展开收起、混合流水、按日/周/月/季/年分组保持。
- 汇总金额使用**基准货币**并排除未换算金额；明细行显示交易的**原币金额**。外币行下方有「≈ 基准金额」，未换算行显示「未换算」。
- 当前范围存在未换算交易时，汇总区下方必须出现单独的「未换算 · 未计入合计」区块，按币种和收支类型列出原币金额与笔数。它不从合计里扣减、不混入合计，也不阻止交易被计数与展示。
- 搜索金额上下限、金额排序都按基准金额理解；未换算交易的基准金额为 NULL，不进入金额过滤和金额汇总。搜索仍显示全部匹配记录的笔数，并显示同样的未换算区块。

## 2. 图表（统计分析）

- 页面顺序保持：范围与汇总 → 收支趋势 → 当前范围账单明细 → 分类统计。
- 时间范围与明细共用五档允许集合与同一个快捷菜单；图表趋势粒度仍仅按周/月/年（默认周）。
- **趋势图是折线点图**：收入绿、支出红，各为一条 `LineMark` + `PointMark`；按 bucket 的 `bucket.id` 排 X 轴。点选 bucket 后，汇总、明细、分类统计联动收敛，并保留「已筛选至 …」提示和清除按钮。
- 分类统计：
  - 一级/二级、支出/收入、全部范围保持；
  - 「全部」模式在标题下显示类型图例 (`analytics.category.legend`)；
  - 每行金额带正负号和类型色，收入与支出不抵销；
  - 条形图/饼图默认收起且互斥展开。
- 图表汇总同样只用基准金额。当前快照内的未换算币种用同一个 `UnconvertedCurrencySummary` 显示。

## 3. 记一笔与编辑

### 3.1 导航与 Tab

- 记一笔页不再有右上角「取消」。左上角使用清晰的返回箭头 (`quickEntry.back`)，返回原来的 Tab 和筛选状态；若目标是搜索/图表，恢复其条件与范围。
- 记账过程中底部四个 Tab 保持可见、可切换。保存继续按 `returnTab` 返回，并保留是否回到搜索/图表的状态。
- 编辑账单沿用同一表单规则；左上角同样用返回箭头，不使用右侧取消文字。

### 3.2 金额、货币与汇率

- 记一笔显示 `CNY`/`USD` 等 ISO 代码与当前金额；分类型（收入/支出）选择和金额键盘在金额编辑器中央。金额解析由 `CurrencyCatalog.fractionDigits` 决定小数位：JPY 0 位、CNY/USD 2 位、KWD 3 位。
- 点 `quickEntry.currency` 打开 ISO 4217 币种选择器（可搜索），选中后写回交易货币。默认是当前基准货币。
- 外币交易显示 `1 <原币> = ? <基准货币>` 汇率输入 (`quickEntry.rate`)。汇率必须大于 0 的十进制数，不能输入货币符号或百分号。
- **未填写汇率可以保存**：保留原币与原始金额，`conversion_status='unconverted'`、`base_amount_minor=NULL`，不出现任何隐式 1:1 换算；它被计入笔数但不进基准汇总。
- 填写有效汇率时：原币 major × rate 四舍五入到基准币的 minor 单位；保存后的 `exchange_rate` 是字符串形式的快照，`base_amount_minor` 是换算后的整数金额。
- 保存成功且使用了外币手动汇率，会把该汇率写入 `exchange_rates(base_currency, currency)` 作为常用汇率（以当前基准为准）。后续修改常用汇率只影响预填，不改任何已保存交易的 `exchange_rate`/`base_amount_minor`。
- 编辑已有交易：金额、类型、原币或汇率等财务字段发生变化时，先写 `transaction_rate_history` 归档旧快照；只改备注/分类等不会更改原币和汇率快照。

### 3.3 账单详情

- 主金额用原币显示。外币交易追加「≈ 基准金额」或「未换算（尚未计入合计）」。
- 外币交易详情显示：交易货币、基准货币、换算金额、交易汇率、汇率来源和汇率记录时间。
- 汇率来源：基准货币 1:1、手动、基准货币切换时设置、历史账单回填、导入时使用基准货币、未设置。

## 4. 我的与应用设置

### 4.1 指标自定义

- 指标可选：交易笔数 `transactions`、分类 `categories`、标签 `tags`、商户 `merchants`、收入 `income`、支出 `expense`、净额 `net`。默认前四项；至少保留一个、最多四个。
- `ManageMetricsEditor` 通过加减与上下移动调整顺序；配置保存在 `app_settings.metrics_config`（JSON），备份恢复时保留。
- 顶部指标仍可点击：笔数回明细根，分类/标签/商户进管理，收入/支出/净额打开全时段对应类型搜索（按当时基准）。
- ManageHome 移除页头解释性 footer，分区为「记账与分类 / 数据与隐私 / 应用设置」。

### 4.2 语言

- 新版 `AppLanguage`：跟随系统 `system`、简体中文 `zh-Hans`、English `en`，保存在 `app_settings.language`（schema v6）。
- 解析规则：系统为中文 → zh-Hans，否则 → en；显式选择优先。
- 切换后 `AppModel` 立即更新 `L10n.locale`，`RootView` 以 locale 为 id 重建 Tab 根以刷新导航栏/标签文案；用户正在二级页时可能回到该 Tab 根（这是切换语言的显式行为）。
- 字符串目录 `Localizable.xcstrings`（742 条、全部有英文）用于 SwiftUI 字面量和动态模板；`LocalizationFallback.json` 支持 `L10n.localized` 的精确查表与 `%arg` 模板。日期标题/星期/季度、数字和币种显示都按 locale。
- 业务数据（用户账单、分类名、标签名等）不做机器翻译。

### 4.3 恢复默认设置

- 位于「我的 → 应用设置 → 外观与偏好」页面，按钮 `settings.resetDefaults`；点击先弹确认，确认文案明确列出影响范围。
- 仅重置普通显示偏好：语言=跟随系统、外观=跟随系统、默认收支类型=支出、顶部指标=默认四项、明细时间跨度默认月、首页 grouped 状态回到按日、备份提醒天数=30。显示偏好重置后首页立即恢复默认跨度/分组。
- **不重置**：全部账本数据、分类/标签/商户、自定义图标、常用分类、基准货币、常用汇率与交易汇率历史、打赏记录（本地非消耗型状态由 StoreKit 自身管理）。因此不会删除业务数据，也不会改变已保存的金额含义。

## 5. 数据管理（JSON-only）

- 用户界面只有「账本概况」和「JSON 完整备份」导出/恢复；不再提供 CSV 导出按钮、CSV 导入或 XLSX 导入入口。
- 「备份内容」说明为 4 条：账本、分类/标签/商户、自定义图标、设置与汇率等数据（实现上包含 v7 的 `exchange_rates` 与 `transaction_rate_history`）。
- 恢复流程保持：文件选择 → 结构/版本/唯一约束/外键与汇率校验 → 预览确认 → 写安全副本 → 原子替换 → 失败保留原数据。
- 旧 v1–v6 备份仍能恢复；v7 前的单币种备份按顶部 currency 回填 `original_currency/base_currency/base_amount_minor/exchange_rate/rate_source=legacy_backup/conversion_status=converted`，原始金额不改写。
- 为兼容旧版本与内部测试，`ImportFlowView`、CSV/XLSX 解析、`CSVExportService` 等代码及单测保留，但不存在任何用户可达的 UI 入口。

## 6. 多币种与汇率（schema v7）

### 6.1 数据语义

`transactions` 新增 add-only 列：

| 字段 | 语义 |
| --- | --- |
| `original_currency` | ISO 4217，交易实际使用的原币 |
| `base_currency` | 保存这笔快照时的基准货币 |
| `base_amount_minor` | 按汇率换算后的基准金额（整数 minor）；未换算为 NULL |
| `exchange_rate` | 1 原币 = ? 基准货币，十进制字符串 |
| `rate_source` | `base` / `manual` / `legacy` / `base_change` / `import` |
| `rate_recorded_at` | 使用该汇率的记录时间 |
| `conversion_status` | `converted` / `unconverted`；老行缺省按旧金额回退为已换算 |

- `amount_minor` 始终表示**原币**整数金额，不因切换基准货币而改写。历史 v7 前的交易一次回填：原币/基准=当时设置货币（默认 CNY），rate=1，base_amount_minor=amount_minor，source=legacy，status=converted。
- 新增 `exchange_rates(id, base_currency, currency, rate, source, updated_at)`：按 `(base_currency, currency)` 唯一；代表每个基准货币下的常用汇率预填。
- 新增 `transaction_rate_history(id, transaction_id FK CASCADE, base_currency, base_amount_minor, exchange_rate, rate_source, rate_recorded_at, archived_at)`：编辑财务字段或基准变更前归档旧快照。原币金额不存两份。
- 汇率换算使用 `Decimal` 与整数 minor：`Decimal(minor) / 10^原币小数位 × rate × 10^基准小数位`，最后 `.plain` 四舍五入到整数。拒绝 0、负数、空、非十进制、非 ISO 代码；不引入二进制浮点。

### 6.2 币种目录与显示

- `CurrencyCatalog` 来自 `Locale.Currency.isoCurrencies`（308 种），另补常用码；`fractionDigits` 从 Foundation currency formatter 获取；名称按当前界面语言本地化。
- 新数据库设置由 `CurrencyCatalog.recommendedBaseCurrency` 按系统地区推荐；已有设置**不会自动**改基准。
- `CurrencyDisplay.baseCurrency` 与设置保持同步，`Money.currency/grouped/signed...` 支持显式 `currencyCode`。旧 CNY 测试的 `¥8,500.00` 等输出在 zh-Hans/CNY 上下文保持不变；其他币种（JPY 0 位、KWD 3 位）正确显示。

### 6.3 汇总与搜索

- 全部合计（首页/搜索/图表/分组/分类）使用 `statisticalBaseMinor`；`nil`（未换算）不计入收支/趋势/分类/净额。
- `SearchResultPage.unconverted` 与 `AnalyticsSnapshot.unconverted` 为 `UnconvertedCurrencyBucket` 数组；按币种与类型汇总原币金额和笔数。首页、搜索、图表均渲染单独的 `UnconvertedCurrencySummary`，并明确「未计入合计」。
- 笔数/交易计数仍包含未换算记录；用户可点进详情或编辑补上汇率。搜索的金额上下限与按金额排序使用换算后的基准金额 SQL 表达式。
- 汇总展示一律基准货币；明细行/详情主金额一律原币。不用「换算金额混同原金额」。

### 6.4 货币与汇率设置（我的 → 应用设置）

- 新页面「货币与汇率」(`manage.currency`)：显示当前基准；`currency.base.pick` 打开基准选择；显示该基准的常用汇率列表，`currency.rate.add` 新增，点进去可编辑/删除；`currency.rate.value` 为十进制汇率，保存前校验。
- 常用汇率管理只影响未来记账的预填值和后续基准换算的预填，不会改动既有交易的汇率快照。
- 基准切换（`CurrencyMigrationService.changeBase`）：
  1. 选择新基准后显示 `BaseCurrencyChangeSheet`；
  2. 对该账本所有非新基准的 distinct 原币逐一要求有效汇率；`currency.migrate.confirm` 在缺失/无效时禁用。缺少汇率时必须阻止；
  3. 用户再次看到「确认切换基准货币？」后，才在一个数据库写事务里逐交易归档旧快照、重算 `base_amount_minor`/`exchange_rate`（source=`base_change`）、写新基准的常用汇率并更新 `app_settings.currency`；
  4. 原币金额、原币代码、分类和其他业务数据不变；旧基准的汇率记录保留；出现错误时回滚，设置不变；
  5. 无交易时可以直接切换。
- 首版没有联网汇率 API，启动也不自动联网；未来可选自动汇率通过 `ExchangeRateProvider` 协议预留（返回十进制字符串，失败不能阻塞记账）。

## 7. 备份、兼容与验收

- `LedgerBackup.schemaVersion = 7`；编码字段追加 `exchange_rates` 与 `transaction_rate_history`（可缺省以读旧备份）。校验 ISO 代码、基准与设置一致、汇率唯一/有效、历史引用存在的交易；导入在事务内完成，恢复后 `quick_check`/外键/计数校验。
- 恢复旧 v1–v6 备份不改原始金额；旧单币种数据回填 v7 快照字段（值保持等于 amount）。schema 断言在所有相关测试中更新为 7。
- 必须通过的验收线：
  - 原币金额与基准金额分开，绝不把未换算的 10,000 JPY 当成基准 10,000；
  - 修改常用汇率后历史交易金额与汇率不变；
  - 编辑金额/汇率/原币或基准切换后旧快照写历史；
  - 基准切换缺少任一必要汇率时被阻止且原库不变；
  - 金币种小数位、未换算区块、JSON 备份 round-trip、旧 schema 升级均有自动化覆盖。

## 8. 变更边界与未完成

- 未引入网络、账号、同步、自动汇率 API、OCR、广告/追踪或新的第三方 SDK。
- 没有 App Store Connect / TestFlight / Sandbox 真机支付验证，也没有真实 iPhone 的点击安装验收；相关发布前事项保留在交付报告。
- 财务计算只支持一条基准与交易快照；不提供预算/报表重算器、汇兑收益账务或自动取数。
