# P4.0.1 个人财务回顾 — 唯一推荐可交互原型

**直接打开：[index.html](index.html)**（`file://` 即可，不需要服务器、构建或安装依赖）。

> **状态（2026-12-21 P4.1.1 更新）：** 这是 P4.0.1 的唯一推荐设计原型；P4.1 已获正式批准，P4.1.1 数据与计算模块已完成并等待独立审核（[数据引擎](../../product/P4.1.1-DATA-ENGINE.md) / [测试报告](../../product/P4.1.1-TEST-REPORT.md)）。本次同步移除原型中的固定 ¥10.00 阈值 / 统计显著性文案 / 技术规则标签，修复 `unconvertedOnly` 重复区块，并新增可重复 DOM 回归检查。正式 SwiftUI 页面 / 入口 / 三语 / 无障碍仍属 P4.1.2 / P4.1.3，尚未开始。
>
> **当时状态（P4.0.1）：** P4.0.1 设计修复原型；该轮只改文档、独立 HTML 原型与检查脚本，没有 Swift、数据库 / 迁移、StoreKit、正式权限表、版本号或依赖变更；没有 push。
>
> 所有数据均为虚构、本地确定性生成。没有读取真实账本，没有网络请求，没有 CDN、第三方脚本或持久化。正式分享图片属于 P4.4 延期项，本原型的分享页只用于验证隐私默认与授权字段。

## 1. 这是什么

**一套推荐设计，不再有两套方向可选。** 以 P4.0 的 A（清晰账本）为骨架，吸收 B 的阅读节奏；没有主题选择器（深 / 浅色只是系统外观）。页面默认直接落到月度首页，不需要先选 A/B。

首屏先读主洞察，再读来源，再决定是否展开依据或去相关账单。默认期间是 **2026-11**（最近完整自然月）；年度入口使用 **2025**，在原型中明确标为「P4.2 规划示意」。2026-12 是当前未结束期间：只显示截至 12 月 21 日的累计，不生成跨期比较。

原型路径：

```text
统计页 / 我的（不新增底部 Tab）
  → 月度回顾首页 2026-11
      ├─ 主洞察（变化来源）→ 查看计算依据 / 相关账单
      ├─ 持续变化（4 个完整月 / 3 次变化）→ 某一月账单
      ├─ 收入 / 支出 / 账面结余 + 51 笔计入支出 / 20 天
      └─ 未换算单独列示，不进合计
  → 相关账单（本期 / 上期或 4 个月）→ 返回原报告位置
  → 报告隐藏金额（B）→ 金额、百分比、图表 / ARIA 都不带原值
  → 年度 P4.2 复用示意（非 P4.1）
  → 分享研究预览（P4.4 延期项）
```

## 2. 文件

| 文件 | 作用 |
| --- | --- |
| [index.html](index.html) | 入口；顶部为场景 / 语言 / 外观控制，电话原型，右侧快速状态。 |
| [model.js](model.js) | 确定性交易行 → 月度 / 年度聚合、主洞察、持续变化、相关账单、隐私策略与分享白名单。Node 可直接 `require`。 |
| [app.js](app.js) | 单一推荐设计的界面、状态、证据展开、相关账单、返回恢复、隐私 wrapper、导出 canvas。 |
| [i18n.js](i18n.js) | 简体中文 / 繁體中文 / English 文案、分类与商户名。 |
| [styles.css](styles.css) | 独立样式；无外部字体 / 图片。 |
| [checks/model-checks.cjs](checks/model-checks.cjs) | **可重复运行、零依赖的数据检查脚本**：195 组期间基线 + 74 条针对性断言（269 pass）。 |
| [checks/dom-regression.cjs](checks/dom-regression.cjs) | 可重复浏览器 DOM 回归（需本机 `playwright-core`，不入仓库依赖）：unconvertedOnly 单区块 / 单 ID / 无旧阈值文案 / 三语，16 条断言。 |
| [checks/README.md](checks/README.md) | 数据检查的范围、命令与本次结果。 |
| [screenshots/](screenshots/) | P4.0.1 的 29 张新截图 + 前后对比图；索引见 [P4.0.1 截图索引](../../product/P4.0.1-SCREENSHOT-INDEX.md)。 |
| [history/p4.0/](history/p4.0/) | 旧 P4.0 A/B 原型（code + behavior）的历史快照，不再是当前推荐；旧截图在 [screenshots/p4.0/](screenshots/p4.0/)。 |

`window.P4_APP.getState()`、`window.P4_APP.snapshot()`、`window.P4Model.snapshot(...)` 只用于本地 QA；产品设计不依赖这些入口。

## 3. 怎么试

1. 用 Chrome / Safari 等现代浏览器打开 [index.html](index.html)。默认进入 2026-11 月度首页。
2. 顶部「模拟场景」切换：`complete`（完整 2024–2026）、`unconverted`（+ 未换算）、`unconvertedOnly`（仅未换算）、`sparse`（数据不足，固定 2026-12 的一笔）、`empty`（无账单）。
3. 右上「眼睛」切换 **报告隐藏金额**。注意不仅金额变 `••••`，百分比、依据、图表、未换算原币与 ARIA 也不带原值；计数、方向、分类名仍保留。
4. 「查看计算依据」展开：两期金额 + 变化 / 变化率、各分类变化、计数定义（全部 / 计入 / 支出 / 收入 / 未换算 / 有账单日期）与「按两期实际金额直接比较、不设最低金额」。旧固定 ¥10.00 门槛 / 统计显著性文案已移除（P411-D06/D07）。
5. 「查看相关账单」或来源行的「查看账单」：本期购物 13 笔 / ¥1,350.00 ↔ 上期 8 笔 / ¥810.00；餐饮本期 / 上期也可点。持续变化块有 4 个月金额，每个月都能打开交通账单（8 月 ¥820.00 / 8 笔）。
6. 从账单按返回：恢复原月、依据展开、原始滚动位置和触发按钮的焦点。
7. 「眼睛」与分享：把报告先隐藏再去分享，分享仍从全关开始；分享只是 **P4.4 研究**。默认三项全关，卡片只有期间与「尚未选择可分享内容」，保存 / 系统分享按钮 disabled。
8. 分享打开后，只开金额 → 显示计入支出 + 较上期变化，无分类、无品牌；只开分类 → 有方向无金额；都开 → 分类差额出现；品牌独立开关。退出重开、切期间后重开、切语言后重开都回到全关。
9. `2026-11` 按下一期 → `2026-12` 当前未结束：截至 12 月 21 日累计 ¥5,960.00；无主洞察、无来源、无持续变化。
10. 月度 / 年度：2025 年度为 P4.2 复用示意，包含年度来源、12 个月图和可展开数据表；不是 P4.1 范围。年度图在隐藏金额时整块移除，不保留数值数据表。

### 3.1 深链接

状态写入查询参数（`history.replaceState`；`file://` 下若受限则忽略），便于审阅。常用参数：

```text
?scenario=complete|unconverted|unconvertedOnly|sparse|empty
?lang=zh-Hans|zh-Hant|en  &text=normal|large  &theme=light|dark
?screen=entry-stats|entry-me|home|bills|share
?kind=month|year  &month=YYYY-MM  &year=YYYY  &hidden=1
?evidence=main|streak
?screen=bills&category=shopping&billSource=main&billKey=2026-11
?screen=bills&category=transport&billSource=streak&billKey=2026-08
?screen=share&shareAmounts=1&shareCategories=0&shareBrand=0
```

- 默认屏幕是 `home`、`kind=month`、`month=2026-11`、`year=2025`、`lang=zh-Hans`、`theme=light`、`text=normal`、未隐藏。
- `sparse` 是唯一带 QA 锚点例外的测试场景（打开 2026-12，即它唯一一笔 ¥68.00 的所在月）；其他场景默认均为最近完整期。
- 不存在的 A/B 方向、`detail` 屏幕、多主题 `shareTheme`、旧 `direction` 参数均不再被识别。旧 A/B 原型在 [history/p4.0/index.html](history/p4.0/index.html) 可单独打开。
- `screen=share` 的 query 选项只用于截图 / 深链接；正常从报告按钮打开分享时始终重置为全关。

## 4. 数据模型：交易行 → 同一套报告

- **唯一事实源**是确定性交易行：`allTransactions(scenario)`。`complete` 有 **1,642 笔基础交易**；`unconverted` 另加 8 笔不同币种未换算记录，共 1,650 行；`unconvertedOnly` 2 笔；`sparse` 1 笔；`empty` 0 笔。
- 每行含 type、原始 / 基础金额（最小单位整数）、币种、`conversionStatus`、一级 rootCategoryId、实际二级 `categoryId`、merchantKey、transactionDate 与稳定 id。报告 / 洞察 / 笔数 / 相关账单一律从这组行过滤、聚合。
- 每月分类总额 + `EXPENSE_COUNTS` / `RECORD_DAYS` + 分类子级 / 商户分配都确定性生成；2026-11 的 51 笔支出合计 ¥8,400.00，20 个有账单日期（不是笔数），2025 年 550 笔 / 254 天。父分类金额恰为所有子分类 / 账单之和。
- **未换算**按行 `conversionStatus='unconverted'` 隔离：只在未换算区按 `(currency,type)` 分组，不进基准合计、占比、百分比、Top 排序或任何分母；`totals` 同时保留 `allRecordCount` / `includedRecordCount` / `expenseCount` / `incomeCount` / `unconvertedCount` / `recordDayCount`，不混成一个「笔数」。
- **口径契约**：2026-11 收入 2,050,000 分、支出 840,000 分、账面结余 1,210,000 分；2026-10 支出 817,000 分；2025 收入 24,600,000 / 支出 9,208,000 / 结余 15,392,000 分；2026-12 截至 21 日支出 596,000 / 28 笔 / 14 天；2026 YTD 9,528,000。
- `sparse` 仍是 **2026-12-08 的一笔餐饮 ¥68.00**；`empty` 是零行。`unconvertedOnly` 是 2026-11 的两笔 USD 未换算。2026-12 是完整场景里的当前未结束月（不是 `sparse`）。
- **数据检查**（实际运行，详见 [checks/README.md](checks/README.md)）：

```bash
node docs/prototypes/p4-financial-review/checks/model-checks.cjs
# MODEL CHECKS: 269 passed, 0 failed
# Baseline matrix: 156 (39 periods × 4 scenarios) + 39 unconvertedOnly = 195
```

旧 P4.0 的 156 组期间检查脚本在本轮仓库中未找到；新脚本从零重建 156 组基线（39 期间 × 4 旧场景），再加 39 组新场景和 74 条 targeted 断言 = 269（P4.1.2-A 新增 2 条月末边界）。不要把这写成“原 156 组原样复跑”。

## 5. 隐私：统一披露策略

**四种模式**（详见 [P4.0.1 审核修复与验证 §3](../../product/P4.0.1-REVIEW-FIX.md)）：

- **A 正常报告**：金额、百分比、计数、方向、分类名按资格显示；未换算单列原币。
- **B 报告隐藏金额**：金额、百分比 / 占比 / 变化率、图表数值 / 数据表、未换算原币金额、ARIA 数值均不输出；计数、方向、分类名 / 商户名保留。点击眼睛切换，跨入口 / 账单保持。
- **C 分享默认隐私**：每次打开都是「显示金额 / 显示分类名称 / 显示品牌标识」**全关**；只有期间和「尚未选择可分享内容」；没有可授权内容时保存 / 系统分享 disabled。
- **D 用户主动允许分享**：仅输出被打开的白名单字段。金额开关只授权计入支出、较上期变化与变化率；分类开关才显示分类名（只有分类时仅方向）；品牌独立；**分享从不输出笔数、商户、备注、标签、交易 ID、用户身份**。

实现：`model.js.privacyPolicy()` / `buildSharePayload()`；页面统一用 `money()` / `percent()` / `count()`，不在每屏单独判断隐藏；隐藏时 DOM 文本本身就是 `••••`，不是 CSS 透明度 / 模糊 / 颜色。分享的默认 / 重置状态由 `app.js.openShare()` 和 `leaveShare()` 强制全关；`makeShareCanvas()` 与预览使用同一个 `shareDisplay()` / `contentLines`。

## 6. 主洞察与相关账单（已实现）

- **整体方向优先**：先看总计入支出变化，再找同向最大来源；反向分类作为抵消；`otherNetMinor` 是其余净额。2026-11 标题「本月支出比上月增加 ¥230.00」，购物 +¥540.00 为主来源、餐饮 −¥320.00 为抵消、其余 +¥10.00。**不再固定优先下降**。
- **P4.1.1：无固定金额阈值**（P411-D06/D07）。总支出 Δ>0 为增加、<0 为减少；Δ=0 但任一分类变化为 `structureChange`；Δ 与全部分类 Δ 都为 0 才是 `noChange`。**1 个最小货币单位的真实差额也报告**。旧 `REPORTABLE_EPSILON_MINOR=1000`、`noReportableChange`、阈值 / 统计显著性文案已从原型删除。
- 上期或本期任一为 0 **都没有百分比**；`previousZero` / 本期无记录不是 −100%。并列最大来源全部保留，不强行选一个。分类变化远大于总变化时，标题仍整体方向，正文同时给来源和抵消，**不算贡献率**。
- **持续变化**：目标完整月及之前 3 个连续完整自然月，每月该分类 eligible 正金额且正计数，严格单调；4 个完整月 = 3 次变化；缺月不加 0。2026-11 交通 8–11 月 ¥820/760/680/610（8/8/7/6 笔）。
- **相关账单**：每行来自同一次交易查询；root category 包含二级；未换算不进列表；显示条目日期、商户、二级分类、金额；有本期 / 上期（主洞察）或 4 个月（持续变化）tabs；返回恢复原期间、依据展开、滚动位置与焦点（原型用显式 `returnScroll` / `returnFocusKey`）。
- 原型**不模拟**账单编辑 / 删除；`dataVersion` 失效路径已做 Swift 只读核对，仍需 P4.1 实现与测试，详见 review fix §5.3。

## 7. 可访问性与浏览器验证

- 页面 `lang` 随语言更新；每个屏幕唯一 `h1`，路由变化后可见焦点环 / 焦点移动；按钮 / 原生 radio / checkbox / fieldset 语义，不靠颜色；图标按钮有 `aria-label`。
- 月度相关账单的月份是原生 radio；历史 P4.0 的无障碍 / 语言检查结果不能当作 P4.0.1 现结论——本轮重新做了：
  - **100 条** Playwright 交互断言（Chrome 159.0.8154.110，1440×1100，`file://`）：默认、入口、月 / 年、依据、本期 / 上期、4 个月、返回滚位 / 展开 / 焦点、隐藏扫描、未换算、单笔、空账本、分享默认 / 重置 / 导出，全部通过；0 runtime error。
  - **102 组**状态 × 3 语 × 2 字号的横向溢出扫描：0 溢出、0 运行期错误；另 9 个深色状态无溢出。
  - axe-core 4.10.3，14 个状态 × 3 语 = **42 次**（WCAG 2 A/AA + 2.1 AA，`#phoneScreen`）：**0 violations**。
  - 截图：本目录 29 张新截图 + 1 张前后对比，见 [P4.0.1 截图索引](../../product/P4.0.1-SCREENSHOT-INDEX.md)。
- 浏览器 QA 用 `/tmp` 下本机临时 Playwright 脚本（P4.1.1 重新运行 100 条交互断言 / 102 组溢出扫描 / 42 次 axe，0 失败 / 0 冲突）；另新增可重复的 [checks/dom-regression.cjs](checks/dom-regression.cjs)（16 条断言）。可重复的零依赖数据检查是 `checks/model-checks.cjs`。P4.1.1 的 Swift 单元 / 集成结果见 [测试报告](../../product/P4.1.1-TEST-REPORT.md)。

**未验证**：Safari / Firefox、真机 VoiceOver 与触摸、正式 Swift 的 ScrollView 滚动恢复、SwiftUI `SearchView` 直接复用、编辑 / 删除后刷新、母语审读、用户理解率 / 付费意愿、50k 真实数据性能、原生分享面板。

## 8. 本轮没有做 / 不是承诺

- 没有改 Swift 业务、数据库 / 迁移、StoreKit、权限表、版本号或依赖；没有 push。
- P4.1 已获正式批准；P4.1.1 只数据 / 计算。没有新增 `LedgerFeature` / 门禁或新商品。**研发 / 内部验证全开放**，未来候选「事实层免费、进阶解释层 Pro 先行」只是候选，正式收费边界 / 销售另批。
- 没有正式年度（仅 P4.2 示意）、没有正式分享图片（P4.4 延期研究）、没有频率 / 平均单笔 / 结构洞察（P4.3 预留）。
- 没有 AI / 服务器 / 账号 / 追踪 SDK、通知、小组件、PDF / Excel、多主题、长图、批量操作或持久撤销。
- 旧 A/B 原型与旧截图保留作历史：`history/p4.0/` 与 `screenshots/p4.0/`。旧 `P4.0` 文档中与 P4.0.1 冲突处只在历史上下文中成立；当前输入是 [P4.0.1 审核修复与验证](../../product/P4.0.1-REVIEW-FIX.md) 与 [P4.1 实施计划](../../product/P4.1-IMPLEMENTATION-PLAN.md)。
