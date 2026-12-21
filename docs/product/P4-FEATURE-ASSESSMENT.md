# P4 首发 Pro 候选功能工程预研（历史文件）

> **已被 P4.0 取代（2026-12-21）：本文件是 P3.6 时的两候选预研，不应当作当前建议。** 负责人已确认：P4 首个候选方向改为「个人财务回顾」（月度 + 年度）；批量修改暂缓、不进本轮；没有新增权限 / StoreKit / schema v8。当前设计、边界与工程计划见 [P4.0 产品设计](P4.0-PRODUCT-DESIGN.md)、[P4.0 指标规范](P4.0-METRICS-SPEC.md)、[P4.0 技术方案](P4.0-TECHNICAL-PLAN.md)、[P4.0 决策记录](P4.0-DECISIONS.md)。本文件保留作为历史审计记录，不删除。

> **状态：仅工程预研，不实施。** 2026-12-21；P3.6 本地代码基线（P3 基线 `d866c05`，版本 `1.8.8 (21)`，schema v7）。本轮没有新增 `LedgerFeature`、没有修改 `FeatureAccessPolicy`、没有新 StoreKit 商品、没有新页面或数据表。最终产品范围、是否收费、价格与上线顺序仍由负责人决定。
>
> 两个候选只研究：**A 年度消费分析报告**、**B 批量修改账单**。不支持账号、服务器、远程配置或 AI 服务；所有计算与分享图片生成都应在设备上完成，无网络请求。

## 0. 结论摘要（历史记录，已被 P4.0 取代）

**推荐顺序：先做 A（年度报告）作为首个可售 Pro 候选，B（批量修改）列后。** A 是只读、无 schema 风险的「年度回顾」：现有 Analytics 的年度期间、币种口径、分类拆分与图表代码已经能承担大半工程。它适合作为低风险的首发付费功能，但价值有明显的年末季节性，不能把它说成每天都会用的功能。

B 对重度用户价值更大，也更像「省时间的进阶工具」，但它会改写核心账单数据，必须同时完成批量选择、预览、确认、事务写入、安全副本、失败恢复和撤销边界。它不是不能首发，而是**不建议在没有独立安全轮次的情况下作为首个 Pro 实验**；若负责人把日常效率看得比首发风险更重要，应先批准一轮 B 的安全设计 / 压测专项。

| 维度 | A 年度报告 | B 批量修改 |
| --- | --- | --- |
| 数据写入 | 只读 | 批量写核心 transactions / transaction_tags |
| schema | 不需要 v8 | 基本写入不需要 v8；持久撤销 / 操作日志需要 v8 |
| 复用成熟度 | 高（年度 period、snapshot、币种、分类统计、Swift Charts） | 中（编辑校验、标签关系、备份、锁可复用；缺批量服务与多选 UI） |
| 主要风险 | 多币种误加总、数据不完整被说成「年度完整」、分享图泄露金额 | 选错 / 改错、并发覆盖、部分失败、撤销边界、大数据事务耗时 |
| 粗估开发量 | 6–10 人日 + 翻译 / 验收 | 10–15 人日；持久撤销再加 3–5 人日与 schema 设计 |
| 首发适配度 | **推荐**：低风险、易讲清、隐私友好；季节性明显 | **有吸引力但需后置**：高频价值高，信任成本与质量门槛更高 |
| 改回免费 | 清掉一个 feature gate，保留功能与数据 | 同上；不存在要迁移的付费数据 |

## 1. 两个候选共用的现有能力

- **账本与数据层**：GRDB / SQLite schema v7；`LedgerTransaction` 已保存原始金额、原始币种、基准金额、汇率、换算状态、来源记录 ID、导入批次、`createdAt/updatedAt`；`TransactionRepository` 已有 `save(draft:editing:)`、`delete(id:)`、搜索过滤 SQL、`TransactionDetails` 批量装配、`validateSelectable` 与 `replaceTags`。多币种快照是写入时固定的，不能因界面语言或报表重新计算。
- **统计层**：`AnalyticsPeriod.make(kind: .year, …)` 已是自然年 1 月 1 日至 12 月 31 日；`AnalyticsRepository.snapshot(...)` / `snapshotAsync(...)` 提供收入、支出、净额、12 个月 TrendBucket、支出 / 收入分类 `CategoryBreakdown`（含子分类）以及 `UnconvertedCurrencyAggregation`。当前 aggregates 已用 `statisticalBaseMinor` 排除未换算记录，且 `AnalyticsSnapshot.unconverted` 单独分组，不能把这些记录悄悄加进基础币种合计。
- **展示与无障碍**：现有 AnalyticsView 的 Swift Charts 折线 / 饼图、分类层级切换、Dynamic Type、三语资源、`L10n` 与地区格式、固定不依赖颜色的收支标识。新增页面要沿用同一套 `AppLanguage` / `Locale` / `CurrencyDisplay` / `DateDisplay`，不新造第二套格式系统。
- **安全与一致性**：`BackupService.writeSafetyBackup(manager:)` 能生成完整、独立、带唯一文件名的安全副本；成功返回 URL 才继续是现有导入 / 合并的约定。`LocalDataOperationGate` 串行化会替换或批量插入账本的操作。`AppModel.dataDidChange()` 是刷新 `dataVersion` 的单一入口。错误 / 警示文案的本地化 fallback 与占位符测试已经存在（P3.6 后 catalog 1,533 条）。
- **结构兼容**：现有备份 `LedgerBackup` 的 Codable 结构与 schema v7 是兼容边界。P4 若只新增从现有表读出的值对象或服务，不需要改 backup model；若新增表，必须同时修改迁移、备份 encode/decode、restore、损坏隔离、旧备份升级与 v7 兼容测试，不能只改 `Migrations`。
- **收费基础设施**：`LedgerFeature` / `FeatureAccessPolicy` / `AppModel.canUse(_:)` 是唯一业务权限表；`ProStore` 与 StoreKit 基础设施仍在，但当前**没有可售 Pro**，所有已发布 feature 都是 `.everyone`，`manage.pro` 不销售。任何 P4 Pro 功能只有产品批准、实现并通过验收后，才能为它加新的 `.pro` 行；不要让预览样机入口出现在正常流程里。

## 2. 候选 A：年度消费分析报告

### 2.1 可复用模块

- 期间：`AnalyticsPeriod(kind: .year, anchor:)`、`shifted(by: -1)` 和 `DateOnly` 的日历边界；无需另写年度日期范围算法。
- 汇总：`AnalyticsTotals` / `AnalyticsSnapshot` 的 `incomeMinor`、`expenseMinor`、`netMinor`、`transactionCount`、`trend`、`expenseCategories` / `incomeCategories`、`unconverted`；`CategoryBreakdown.share` 与现有「分类占比 = 分类金额 ÷ 总支出」口径可直接复用，但**不能同时累加父分类与子分类**。
- 月度视图：现有 `.year` period 的按月 `TrendBucket` 结构可直接给 Swift Charts 的 BarMark；分类图已有饼图 / 条形图样式和颜色策略。
- 多币种：`statisticalBaseMinor` 的排除规则、`UnconvertedCurrencyAggregation.buckets`、`CurrencyDisplay` 与基准币种设置；显示未换算时必须是「原币种 + 原金额 + 笔数」，绝不跨币种合计。
- 分享：当前工程没有 `ImageRenderer` / `ShareLink` 页面，也没有分享服务可复用；但分享图片不需要第三方 SDK，Apple 的 SwiftUI `ImageRenderer`（iOS 17 部署目标可用）+ `ShareLink` / `UIActivityViewController` 就能本地生成并调起系统分享，需要新写一个可测试的 `AnnualReportShareModel`。
- 刷新：使用现有 `.task(id: app.dataVersion)` 模式，在重新导入、恢复或编辑后重算；不持久化缓存。

**结论：只读展示层可复用度很高，数据结构/查询层建议新增一个轻量 `AnnualReportRepository`（或扩展 AnalyticsRepository）来提供年度比较、最早/最晚记录日期和按月的空值信息；直接反复调用宽泛的 `snapshot` 两次也能做 MVP，但性能与「数据覆盖」表达不如专用聚合清楚。**

### 2.2 是否需要数据库结构变化

**不需要。** 报告是已有 transactions、categories、transaction_tags 与换算快照的派生视图；不上新表、不改旧列、不写「已读年度报告」之类的状态（这些状态会引入备份/隐私同步问题）。当前 `dateRange()` 可给出账本整体最早/最晚日期；年度报告的覆盖范围可由选定年度内首尾交易日期和按月非零笔数计算，但不需要把「覆盖月份」持久化。

### 2.3 最小可用范围（建议）

1. 选择自然年（默认当前年；左右切换有数据或无数据年份；无数据时明确空状态，不绘制假的 0 分布）。
2. 一屏或分段显示：年度收入、支出、净额（`收入 − 支出`，不是储蓄 / 资产余额）；交易笔数；有记录的月份数 / 覆盖起止日期。
3. 逐月收入 / 支出柱状或折线对照（复用 Swift Charts 样式和固定不靠颜色的标识）。
4. 支出结构：按一级分类的占比条 / 列表（可展开子分类）；Top N 用固定截断并给出「其他」是哪个口径，确保各项 share 加总为 100% 或明确舍入误差。收入分类可作为次级视图，不抢主视觉。
5. 与上一年比较：仅当上一年有至少 1 笔记录时显示差额 / 百分比；无数据时显示「上一年没有可比较的账本记录」，不能生成 −100% 或 0 元比较。上一年有数据但覆盖明显不完整时加同样的覆盖说明。
6. 多币种提示：基础币种合计旁标出「基准币种：CNY」；有未换算记录时醒目展示「%arg 笔未换算，不计入合计」并列出按币种 / 收支拆分的原金额，用户可去编辑汇率；不在报告里用今日汇率回算历史账。
7. 隐私分享图片：本地渲染；可选「隐藏金额」开关；分享前预览；系统分享面板是用户主动触发。MVP 默认隐藏金额，标题只放年度与 App 名称，不出现真实账本文件名、商户、备注、账号、设备 ID 或逐笔明细。
8. 全部页面离线；不增加账号、远程配置、AI、服务器或遥测。帮助 / 说明可复用现有帮助架构；不把报告称作财务建议或保证「完整年度消费」。

### 2.4 建议用户操作流程

`我的 →（或图表页年度模式的）年度报告 → 选年份 → 本机计算（可取消 / 返回） → 总览 → 月趋势 → 支出结构 → 可选上一年比较 → 分享预览 → 开关隐藏金额 → 系统分享或关闭`。分享过程不可自动发生；关闭 / 返回不改账本。数据变化时以 `dataVersion` 触发重新计算；计算在后台完成，主线程只接收最终 `AnnualReportSnapshot`。分享按钮在图片生成完成前禁用，不在主线程同步渲染大图。

### 2.5 主要数据风险及对策

| 风险 | 建议对策 / 验证 |
| --- | --- |
| 把未换算外币加进基准合计，或用今日汇率重算历史 | 复用 `statisticalBaseMinor` 与 `UnconvertedCurrencyAggregation`；分母也不含未换算；在合计旁明确说明并列出原币种明细 |
| 多个币种原金额相加，或「基准币种」与账本设置不符 | 所有合计只显示基准币种；按 `effectiveBaseCurrency` / 设置取值；未换算按原币种分组，不跨币种求和 |
| 局部年份被误称为完整年度 | 显示年度内记录的覆盖开始 / 结束日期；若只有部分月份有交易，显示「本地账本仅记录到…，未见其他月份记录不代表没有消费」；不推断数据完整性 |
| 上一年没有数据时计算 −100% 或 0 | 用记录数 gate；无数据只显示「无可比数据」。上年度有但少也显示覆盖提示 |
| 父分类 + 子分类重复计入、合计和饼图不一致 | 直接采用现有 `AnalyticsSnapshot.categoryStats/收支合计` 的同一计算结果；增加「父+子不重复」断言，share 之和舍入测试 |
| 跨年边界 / 时区 / 闰年 | 只用 `DateOnly` 的本地日历字符串（现有账本语义），不走 UTC Date 转换；测 1/1、12/31、2/29；年度 period 的 inclusive 边界 |
| 未完成 / 并发数据变化导致过期报告 | `task(id: dataVersion)` 或显式 generation token；切换年份 / 返回取消 Task；不在旧 task 完成后把 A 年数据写进 B 年 |
| 分享图泄露金额、备注或文件元数据 | 默认隐藏金额；分享 model 在 `includeAmounts=false` 时拿不到金额字段；绝不把 transaction/merchant/note 或备份文件交给分享；系统分享只给内存图片；本地预览可见，不记遥测 |

### 2.6 性能风险

- 现有 `AnalyticsRepository.snapshot` 把期间内全部 `LedgerTransaction` 读进 Swift，再生成 trend / category。典型年账本规模可用；50,000 笔时，P2 基准的 CSV 解析 + 分析合计约 2.34 秒（模拟器 Debug，含解析），不能直接当年度报告实测值，但说明**不能把大年度报告放在主线程**。当前 Analytics 用 `snapshotAsync` 与 `.task` 的既有做法应沿用。
- 年度报告需要本年，加上一年比较时可能要第二个期间；**不要**在 Swift 同时保留两份全量 `TransactionDetails`。建议专用聚合 SQL：按 `substr(transaction_date,1,7)` 月度分组、按父分类分组；只选必要列，不构造 tag details。可用 `EXPLAIN QUERY PLAN` + 50k 数据测首屏时间 / 峰值。
- 取消 / 快速切年会多次启动后台 Task；沿用 Analytics 的 generation 保护，旧结果更新前检查当前年份。可按 `(year,dataVersion)` 在本机内存缓存一次结果，但缓存不能落盘、备份或跨年保留。
- 分享图片：高分辨率（约 1080–1440 宽）渲染可能需数十 MB；只渲染一次，避免把大分辨率图放进 `List` 每行。导出 `UIImage` / PNG 在后台；失败不留下分享入口的死按钮。可给超长分类文本截断并在分享说明中显示不完整提示（不要把用户自定义分类名强制翻译或泄露）。
- 目标建议（需实测后签核）：50k 笔年度聚合 ≤ 约 1.5 s（模拟器 Debug 参考），主线程心跳最大间隔 ≤ 20 ms；100 / 1,000 / 10,000 / 50,000 四档都有数据。不要把这些目标写成已达成；本轮没有新增年度报告实现，故没有产品级基准数字。

### 2.7 自动化测试方案（未来实施时）

- **Unit（数据）**：年度边界（1/1、12/31、闰年）；同一年合计与现有年度 Analytics 同源；分类父子不重复 / share 口径；收入支出为 0、仅收入、仅支出、净额为负；上年数据零 / 少 / 正常、跨年对比；未换算币种（不同币种、原金额保留、count）不参与合计；历史汇率快照不被改写；金额分组显示与不同地区。对 50k 的聚合与内存、主线程心跳单独 performance 测。
- **Unit（分享）**：隐藏金额模式下 model 不含金额（不是只在渲染层遮住）；未隐藏模式仍只包含年度 / 分类 / 统计，不含 merchant/note/交易时间；年度、币种、locale 格式、RTL 不做承诺但检查文本截断；生成 PNG 可成功且不访问网络（依赖注入 / URLProtocol 断言）。
- **UI**：切换年份 / 无数据年份 / 上一年无数据；显示未换算；隐藏金额开关的预览和辅助功能标签；分享按钮生成后启用；Dynamic Type XL / XXXL、深浅色、三语言关键截图；退出重进不持久化残留；数据新增后刷新；关键页面无截断（沿用 P3.6 的真实截图 + OCR 人工复核）。
- **回归**：现有 Analytics 年度统计与搜索不变；备份往返 / import 不受读取报表影响；所有 1.8.8 单元与 UI 现有测试仍过；无网络业务测试；所有现有功能仍免费。

### 2.8 预计工作量（粗略人日，不含翻译外包、审核等待）

| 工作 | 估时 |
| --- | ---: |
| 年度聚合 / 年份切换 / 覆盖范围与上年对比（含 unit） | 1–2 |
| 年度总览、月度图表、分类拆分、未换算提示（复用 Analytics 样式） | 2–3 |
| 本地分享模型、隐藏金额、`ImageRenderer` + 系统分享、预览 | 1.5–2.5 |
| 三语 + Dynamic Type / 深浅色 / 大字 / 截图与 UI 测试 | 1–1.5 |
| 回归、性能复测、文档 / 审核修复 buffer | 1–2 |
| **合计** | **6–10 人日** |

这是粗略单工程师估算，不包含原生译文审读、设计评审、App Store 审核；没有做过实现，因此不能当承诺。MVP 不包含预算 / 目标 / AI 建议 / 新增导出格式 / 年度礼物动效。

### 2.9 国际化成本

- 约 30–50 个新 key × 3 语言（标题、无数据、覆盖说明、币种、未换算、上一年不可比、分享预览 / 开关 / 生成失败 / 分享提示）。大量动态数字 / 年份 / 百分比必须走现有 `L10n` `%arg` 或 `CurrencyDisplay` / `DateDisplay`，不要拼接中文句式。
- 英文支持 count-neutral 标签（如 `Transactions: %arg`）避免为 1 个写成 1 transactions；Hant 使用「年度回顧 / 未換算 / 基準幣種 / 佔比」等现有术语；中文源字符串不做用户数据回写。
- 分享图片只有位图文字，不来自组件树的自动本地化：必须显式用 `L10n.locale` 的字符串和 `CurrencyDisplay`，并测三语截图。预计本地化与审读配合约 **0.5–1 人日**，另需母语者审读。

### 2.10 是否适合作为首发 Pro 正式功能

**适合，且是风险最低的首发候选。** 只读报告不会改用户账本，失败最多是页面算不出 / 图片没生成，不会损失交易；多币种和本地隐私可讲清楚；现有 Analytics 能复用。弱点：年度报告的购买动机集中在年末，日常复访弱，不应包装成订阅级持续价值；若产品要的是全年频用的 Pro，B 的吸引力更高但风险大。建议 A 先做「窄而完整」（选年、总览、月趋势、分类结构、未换算提示、隐私分享），不加预算建议 / AI 解读 / 云存档。

### 2.11 未来由 Pro 改为免费要改什么

1. 给（未来已批准的）`LedgerFeature` 新增 case 后，把 `FeatureAccessPolicy.current` 对应行从 `.pro` 改成 `.everyone`（或维持已有限制则明确不改）；`AppModel.canUse` 的调用自动生效，不需要改业务服务或 schema。
2. 移除入口的付费解释 / 升级 CTA、StoreKit 商品展示、只对 Pro 的准备状态文案；保留 `ProStore` / 商品基础设施与其他为 Pro 的功能。
3. 更新权限表全覆盖测试、免费 / 未购买 / StoreKit 异常可打开报告、升级入口与无障碍字符串；更新商店描述与截图。**没有数据要迁移，也没有已购用户数据要处理**，因为报告不留专属数据。
4. 如果要保留「分享图片」为 Pro、只免费表格版，需要在 `canUse` 里只挡分享按钮而不挡入口；这应在实现前定清，不能到时悄悄变更。

### 2.12 对当前产品复杂度和发布时间的影响

- 新增一组只读页面 / model / 分享 model；`LedgerFeature` 增加 1 个 case（必须同时更新 policy、测试、门禁状态）。不新增表、不改备份格式、不改变现有 analytics 统计。
- 主要发布会多：设计年度视觉、翻译审读、分享图片的隐私验收、三语大字号截图。粗略 6–10 人日后可进入独立审核；如果要求最终品牌插画 / App Store 商店图另计，不在本评估内。
- 若和 B 同时做，会把「只读低风险功能」的审核与「核心写操作」的审核绑在一起，显著拖慢发布；建议分开。

## 3. 候选 B：批量修改账单

### 3.1 可复用模块

- `SearchFilter` / `TransactionRepository.whereClause` / `allDetails` 的过滤、排序和分类路径显示；`LedgerTransaction` 的字段和货币快照；`TransactionDetails` 的 tags。
- 单项校验：`CategoryRecord` 的 type / parent / active 条件、`TransactionRepository.validateSelectable`；`TransactionRepository.replaceTags` 对 `transaction_tags` 的插入删除；`nilIfBlank` 商户归一；`updatedAt` 的现状。
- 安全：`BackupService.writeSafetyBackup(manager:)` 可作操作前安全副本；`LocalDataOperationGate.run` 可串行化批量写入与恢复 / 导入；`AppModel.dataDidChange()` 是刷新入口。
- **缺口**：没有选择模式 / 批量服务的代码；`allDetails` 会给全部结果装配 category/tag dictionaries，不适合作为 50k 批改的预览内部模型；没有持久操作日志 / 数据变更审计表，也没有确定性撤销服务。`TransactionRepository.save` 是单行 API，逐笔调用会放大 IO 和错误面，不应直接拿来循环。

### 3.2 是否需要数据库结构变化

- **只做事务内批量写入：不需要 v8。** 复用 `transactions`（category_id、merchant、updated_at）、`transaction_tags` 即可。需要保证：不改 amount_minor / type / transaction_date / note / currency / exchange_rate / base_* / conversion_status / source_record_id / import_batch_id / created_at；不改无关字段。
- **持久化的逐笔撤销 / 操作审计需要新 schema（如 v8 的 bulk_operation + bulk_operation_change 表）：** 记录操作 id、时间、字段、原值、新值及撤销状态。这还要扩展 `LedgerBackup` 编解码、v7 旧库迁移、安全副本、旧备份、删除 / 导出与测试；不给 v8 就不能承诺跨启动撤销。
- **本轮建议：** MVP 不新增表；以「操作前安全副本 + 失败时整事务回滚 + 明确提交前预览」为恢复底线。若产品硬性要求「Undo last bulk edit」跨重启，则必须先批准 v8 方案；不要用 `UserDefaults` 或内存字典假装持久撤销记录，它不会跟备份走，也不可靠。

### 3.3 最小可用范围（建议）

1. 在「明细 / 搜索结果」进入明确的选择模式：先选择若干条（或「选择当前结果 N 条」，N 在确认页显示）；选择保存的是稳定 transaction ID，不因排序 / 搜索刷新而换成位置。先做当前已加载结果的手动多选，再评估全筛选项；混合收支可以选，但分类操作只对同一收支类型可用，否则禁用并解释。
2. 每次提交只做一个字段族，避免一个 patch 里同时改三个字段造成 preview 困难：
   - **分类**：同一收支类型的可选中 leaf 分类（禁止顶级有子分类、停用 / 系统分类，沿用现有校验）。
   - **商户**：设为新值 / 清空。`trimmed` 后空 = 清空（存 nil）；已有 note、tags、currency 等原样保留。禁止修改成超长或含未声明的控制字符（与现有字段限制一致）。
   - **标签**：增加若干已有标签 id / 移除若干已有标签 id（MVP 不做「全部替换」；替换可用 add+remove 两次操作，preview 更清楚）。
3. 下一屏**预览**：显示「将修改 N 条，其中实际变化 M 条，无变化 K 条」；抽 3–5 个样例 before → after（分类本地化显示名，但原始值不写回）；提示 unaffected fields；列出所选数。无变化时不能写，按钮禁用并说明。
4. 确认：用户确认后先 `writeSafetyBackup`（失败 → 绝不写）；后台取 `LocalDataOperationGate.run`；再在同一个 DB write transaction 内复核当前值、更新字段 / 关系、检查影响数，全部成功才 `app.dataDidChange()`。取消 / 系统取消不写。
5. 写成功后的结果 / 安全副本链接可查看。MVP 若给「撤销」，只定义**同一次会话中、提交前快照** one-level 撤销（并且不跨重启）；必须写清「会覆盖这之后的所有修改」或只允许在 dataVersion 未变时调用。否则不要放「Undo」按钮，只提供「打开操作前安全副本」。

### 3.4 推荐用户流程

`明细/搜索 → 多选（选中 N） → 批量修改 → 选择修改类型（分类 / 商户 / 标签）→ 选目标 → 预览（含无变化与样例）→ 确认 → 生成安全副本成功 → 单事务写入 → 结果（成功 N / 未变化 K / 失败 rollback） → 刷新列表 / 可查看操作前安全副本`。若数据在预览后变化（导入、恢复、其他编辑）：中止并提示重新预览，禁止按旧列表静默覆盖。取消任何一步都不写账本。

### 3.5 主要数据风险及对策

| 风险 | 建议对策 / 验证 |
| --- | --- |
| 选错集合 / 全选误触 | 确认页显示精确 N、实际变化 M、样例；默认不选全部；选择只按 ID 不用 index；破坏性动作不回退成「删除交易」 |
| 混合收入 / 支出的分类不匹配 | 根据每条交易 type 校验目标类别；混合时禁用分类批量或要求先按类型拆分；DB 事务内再校验 |
| 覆盖非目标字段、破坏多币种快照 | 新 `BulkEditPatch` 只携带目标字段；SQL 只 SET category_id / merchant / updated_at 或只改 transaction_tags；unit 做全字段 before/after 相等断言，尤其 amounts / rate / currency / note / date / source ids |
| 标签重复、失去排序、意外删了未选标签 | 只 add/remove 指定 tag_id；统一去重；保留未涉及的 transaction_tags；做交集 / 并集 / 空集测试 |
| 中途失败、部分提交 | 使用单一 `manager.write` 事务；任何 invalid / FK / 取消抛错即全部 rollback；测试注入 mid-batch failure，数据库前后逐字段相同 |
| 预览过期 / 并发导入恢复 / 修改 | 预览带 dataVersion / 选择 token；事务内重新核对现有值与存在性（至少检查所有 id 存在且 patch 目标值仍等于 preview 基线），变化就中止；用 `LocalDataOperationGate` 与 restore/import 串行化 |
| 批量前没有安全副本 / 安全副本失败还写 | 按现有 `writeSafetyBackup` 约定：URL 仅成功返回才进行；失败给错误，不写入；安全副本是否被用户删除不自动清理，磁盘大小要提示 |
| 撤销覆盖后续修改 | MVP 不承诺跨重启撤销；若做，仅在同一 session 且 `dataVersion` 与提交后一致时显示，true inverse patch，不能直接用旧安全副本全量 restore 假装「undo last」 |
| 更新 `updatedAt` 造成误导 / 性能 | 只需被修改行更新 `updatedAt`（同一 now）；不 touch 未变行；不做额外 rate history 写入（金融字段未改）；测试排序 / 搜索结果仍按原时间日期 |

### 3.6 性能风险

- UI：N 条多选与预览不应在主线程做 N 次数据库读写；预览查询仅取 N 个 id 的目标字段和 needed tags（不要 `allDetails` 构造全部 details）。50k 全选时，UI 列表本身仍按当前分页 / 搜索策略加载，预览使用分块读取。
- 写入：避免逐条 `TransactionRepository.save`。在一个 transaction 中按每 500–1,000 个 id 分块 `UPDATE ... WHERE id IN (...)`，标签关系按 `(transaction_id, tag_id)` 的 set 差集分块 insert/delete；批量参数总量受 SQLite 变量上限约束（当前细节要通过测试确定，不要假定 999 或 SQLite 新版 32766）。100 / 1,000 / 10,000 / 50,000 行测试受影响行数、耗时、主线程心跳。粗略预期 50k 的纯 SQL 更新可到 sub-second~数秒量级，但安全副本和 UI 预览是主要成本，必须实测。
- `writeSafetyBackup` 会 `makeBackup` 全量 JSON 并 encode/write，50k 的导出 / 备份量级和内存可达数百 MiB（P2 测试进程基线 532.8 MiB，含 XCTest / 解析，不是 App-only）；在 50k 批改前生成安全副本可能数秒并占磁盘。磁盘满 / 写失败必须在任何写入前返回；免费和 Pro 都要提示保留空间。
- 批量事务期间长时间持有 SQLite 写锁，可能阻塞导入 / 恢复 / UI reads；使用 `LocalDataOperationGate` 仅串行化破坏性 operation，UI 显示“处理中不可重复点按”，`dataVersion` 只在提交后刷新一次。若 50k 超时 / App 被杀，SQLite 事务自动回滚；不要分成多个小事务。
- 预览需要 O(N) 内存的 ID / 样例，不应把 N 个全量 details 对象同时留到确认页；分页显示或存 LightweightSelection。

### 3.7 自动化测试方案（未来实施时）

- **Unit（语义）**：分类同类型 / 混合类型 / 顶级有子 / 停用 / 系统；商户 set / clear / trim / 空串；标签 add / remove / 重复 / 空集 / 没有事务标签；无变化集合；每条未涉及字段（amount / type / date / note / currency / rate / conversion / source ids / created_at）**byte-for-byte** 相等；只更新目标行 `updatedAt`。
- **Unit（事务）**：mid-batch 注入失败、FK 错、校验错 → 全 rollback 且数据相同；成功时全变更与 tags exactly；与 import/restore 的 gate 串行；preview v1 后数据被改 / 行被删 / v2 再执行 → 拒绝并提示；重放同一确认不重复改；安全副本失败绝不写，成功才写；安全副本恢复可还原改动前数据（或明确其会覆盖之后所有改动）。
- **Performance**：100 / 1k / 10k / 50k 的 preview、write、safety backup、内存、主线程 heartbeat；标签集合增删性能；取消 / 返回不丢事务。
- **UI**：多选数量、全选可见 / 结果数提示；预览数量 = 最终实际写入数 + 无变化数；选择收入 / 支出混合时分类限制；单个字段取消；确认前无数据库变化；成功刷新并显示结果；返回 / 再次进入不残留旧选择；非目标字段显示未变（抽查 details）；Dynamic Type / 三语言截图；关键操作 accessibility identifier / 44pt hit target。
- **回归**：现有 177 + P3.6 新增 unit 与 56 + P3.6 新增 UI；CSV 导入、备份恢复、搜索、多币种、安全副本、锁与当前所有免费功能；跨语言导出规范名不被批量分类本地化影响。

### 3.8 预计工作量（粗略人日，单工程师）

| 工作 | 估时 |
| --- | ---: |
| 批量 patch 语义 + DB 事务服务 + 并发 / 预览 token（含 unit） | 2–3 |
| 搜索 / 明细分选择模式、字段选择、预览 / 确认 UI、成功 / 错误状态 | 3–4 |
| 安全副本接入、可配置恢复路径、撤销范围与提示、performance 调优 | 1.5–2.5 |
| 三语 / Dynamic Type / 截图 / 交互 UI tests | 1.5–2 |
| 回归、性能 / 故障注入、文档与审核修复 buffer | 2–3 |
| **合计（不持久撤销）** | **10–15 人日** |
| 若增加 v8 持久撤销 / 操作日志 | **+3–5 人日**再加备份迁移 / 字段兼容设计 |

**MVP 建议不承诺跨重启 Undo；只做安全副本 + 同会话明确的一次 inverse（可选）**。不要把它宣传成“随时无损恢复”或“无限撤销”。

### 3.9 国际化成本

- 约 50–70 个新 key ×3 语言（选择模式、字段动作、预览、无变化 / 无效、混合类型、安全副本失败、进度 / 成功、作用范围说明、恢复提示、辅助功能）。数量多且包含「%arg 条将被修改 / 跳过 %arg 条」等动态数量，必须 count-neutral 英文、Hant 用语与 `%arg` 占位顺序测试。
- 预览的分类显示名按当前语言（复用 `CategoryDisplay`）但数据库存 canonical ID / 原值；商户 / 备注 / 标签用户数据原样显示、不翻译。帮助新增「批量修改是否可撤销 / 安全副本」主题；截图三语。预计 key 文案 + 审读配合 **1–1.5 人日**。

### 3.10 是否适合作为首发 Pro 正式功能

**用户价值高，但首发的信任门槛高于 A。** 高频批量修正是对重度用户真实省时的进阶能力，很容易解释为什么收费；然而它直接改交易，选错 / 覆盖会直接影响用户对账本的信任。若首发 Pro 必须是一个「一上来就展示强价值」的功能，B 的购买理由比 A 更直接；但它需要独立的 review / 故障注入轮次，不能和 A 同一批草率上线。**在目前只有工程预研、没有实际操作日志 / 撤销设计的前提下，我不建议把 B 作为第一个可售 Pro 功能。** 如果负责人选 B 为首发，应把交付门禁提升为：事务 / 并发 / 安全副本 / 大字 / 性能全部实测通过后才可启用 `.pro`。

### 3.11 未来由 Pro 改为免费要改什么

- 批准时新增 `LedgerFeature.bulkEdit`，在 `FeatureAccessPolicy.current` 先设 `.pro`；入口与预览 / 提交都调用同一个 `app.canUse(.bulkEdit)`，不要另写 StoreKit 判断。改免费时把该行改 `.everyone`，删除升级 CTA、商店图 / 测试中「未购买停止」断言转成「仍可用」，保留安全副本提示与全部数据安全逻辑。
- 批量写入、undo / log（若有）、安全副本是功能本身的一部分，不能收费时创建数据、改免费时要求用户先导出；没有专属用户数据迁移。注意 StoreKit 退款 / 无购买状态必须永不影响已存在的数据读 / 写。
- 还要更新 `PRODUCT` / 帮助 / `LedgerFeature` 全覆盖测试（当前测试要求每个 shipped case 有显式规则）以及商店文案；不改 schema（除本就批准的 v8 undo 表）。

### 3.12 对当前产品复杂度和发布时间的影响

- 新增核心写服务、搜索 / 明细选择模式、预览 / 确认 / 错误 / 成功等状态（可能跨多个列表）；它会把原本单条编辑的 UX 变成可批量化的“权限工具”；支持成本与回归范围显著高于 A。若 MVP 含 v8 操作日志，还要做迁移 / 备份兼容并推迟。
- 粗估 10–15 人日 + 额外安全审核，适合做「P4 第二阶段」；在首发前和 A 并行会拖慢 A 的上线，不符合当前以低风险验证 Pro 购买意愿的目标。建议先 A、并单独批准 B 的写操作安全设计。

## 4. 推荐与需要负责人决定的问题

1. **是否批准 A 作为首个 Pro 候选进入实现范围？** 若批准，建议只承诺建议的 MVP：阅读类年度回顾 + 本地分享图（默认隐藏金额）；不做预算 / AI / 云同步。
2. **B 是否排后？** 若排后，是否允许先做独立的「事务 + 安全副本 + 性能」spike（仍不是可售功能）；如果要求持久撤销，是否接受 v8 schema 与额外迁移 / 备份兼容工作。
3. **Pro 权益边界 / 定价 / 商品 ID**：当前工程没有可售 Pro；不在本预研中改 StoreKit。A 免费部分与 Pro 部分的划分需要产品决定（例如年度基础统计若已免费，年度报告哪些内容值收费？）。
4. **文案 / 本地化**：A/B 都需要新的中文、英文、繁体原件与母语者审读；当前已有 1,533 个 catalog key 的审读不是本预研新增保证。
5. **隐私 / 分享审核**：A 的分享图片是否默认隐藏金额、是否允许用户自定义包含项目；B 的「撤销」是否可作为承诺写进商店描述，需要产品、法律 / 隐私与工程共同确认。

## 5. 本轮未做 / 证据边界

- 没有实现任何 P4 业务功能、页面、分享、批量写服务、schema 或 StoreKit 商品；没有给 `LedgerFeature` 增加 case，没有新增 `.pro` audience。
- 没有做 A/B 的产品级 performance / 设备实测；上面的性能是工程风险判断，引用的既有 50k 数据来自 P2 模拟器测试（不是 P4 功能结果）。
- 没有验证真实设备、App Store 审核、真实购买、原生母语者审读；这些仍是发布前人工事项。
- 这份预研的代码事实以 `d866c05` 基线和 P3.6 本地修改为准；正式实施前应重新确认分支 / 版本 / schema。
