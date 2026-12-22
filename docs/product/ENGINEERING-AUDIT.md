# 工程差异审计表（P1 后）

> **后记（2026-12-22）**：本表是 P1 后历史快照。P0–P3 已关闭；P4.1.1 已通过审核；P4.1.2 / P4.1.3 已完成工程验证并等待独立审核。当前发布结论见 [P4.1.3 质量报告](P4.1.3-QUALITY-REPORT.md) 与 [P7-RELEASE-READINESS.md](P7-RELEASE-READINESS.md)（仍 NO-GO for submission）。

> **后续状态（2026-12-21）**：这是 P1 后的历史审计。P0–P3 已关闭；第 6 节第 1 项中「批量修改 / 年度消费分析报告」的 P4 候选问题已由负责人决定取代：P4 首候选改为「个人财务回顾」，批量修改暂缓。其后 P4 方向 / 决策已确认，P4.1 已获批准，P4.1.1 数据与计算模块已完成待审核。当前见 [P4.0 决策记录](P4.0-DECISIONS.md)、[P4.1.1 数据引擎](P4.1.1-DATA-ENGINE.md) 与 [ROADMAP.md](ROADMAP.md)。

> **状态：P0/P1 实施后的审计，2026-12-20；`1.8.6 (19)`；未提交、未推送、未上架。** 标记见 [PRODUCT.md](PRODUCT.md)。表中的“已修复”只表示本次本地代码 / 测试证据，**不代表真机 / 真实 StoreKit / 外部合规已验证**。
>
> 优先级用 S0–S3（紧迫度），不是 ROADMAP 的 P0–P8 阶段：S0 数据 / 隐私 / 法务阻断；S1 首发前；S2 后续；S3 储备。

## 1. P1 关闭的门禁（当前权限 / 建议权限 / 验收证据）

| ID | 功能 | 当前实现（P1 后） | 当前权限 | 建议权限 | 涉及代码 | 修改风险 | 优先级 | 验收标准（本轮已验证的部分） | 需负责人决定 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| P1-01 | 自定义顶部统计指标 | 入口打开编辑；保存不再查 Pro；`canUse(.headlineMetrics)` 由集中表返回 `.everyone` | **免费** | 免费（D-01/D-03） | `Features/Manage/ManageHomeView.swift`、`ManageMetricsEditor.swift`、`Domain/FeatureAccess.swift` | 低（权限表集中）；数据格式不变 | **已修复** | 免费用户可编辑 / 排序 / 保存；UI 测试 `testMyTopMetricsCanBeCustomizedOrderedAndOpenDetails`、`testFormerProGatesAreFreeForEveryone` 通过 | 否（D-01） |
| P1-02 | 相册图片分类图标 | 图标按钮直接打开 PhotosPicker；系统图标 / 颜色也免费；不再显示 Pro 标记 | **免费** | 免费 | `Features/Manage/CategoryEditorView.swift`、`FeatureAccessPolicy` | 中（图像存储 / 备份；P1 未改 schema） | **已修复** | 免费启动可打开照片选择、保存、持久化；UI 测试 `testCustomCategoryIconPickedFromPhotosPersistsAndCanBeCleared` 通过；旧自定义图标仍显示 | 否（D-01） |
| P1-03 | 自动备份 + 保留 5/10/20 + 触发 | `AutoBackupController` 的 `isEntitled` 改为集中 `isFeatureAllowed` closure（当前 `.everyone`）；未直接调用 `ProStore`；启用 / 设置 / 后台 / 启动路径不再被 Pro 拦；RootView 不再等 `pro.start()` 才启用备份 | **免费** | 免费（D-04） | `Services/AutoBackupController.swift`、`App/AppModel.swift:54-61`、`App/RootView.swift`、`Features/Data/DataManagementView.swift` | 中（后台 / 偏好）；已无 schema 变化 | **已修复** | 无 Pro 可启用、写本机；可设置文件夹；保留 5/10/20 可选；旧设置 / 旧文件可读；单测 `testAutomaticBackupIsAvailableWithoutProEntitlement` 等通过 | 否（D-04） |
| P1-04 | 范围备份导出 | 数据管理 -> 自定义备份直接进入；不再显示 Pro 文案；`canUse(.scopedBackup)` 目前 everyone | **免费** | 免费（D-01/D-03/D-04） | `Features/Data/DataManagementView.swift:67-84`、`CustomBackupExportView.swift`、`FeatureAccessPolicy` | 中（导出格式不变） | **已修复** | 免费用户可进 filters/preview/export；UI 测试 `testCustomBackupExportShowsFiltersAndPreview` 通过 | 否（D-03/D-04） |
| P1-05 | 选择性合并 + 冲突处理 | 完整备份恢复方式可选（`canUse(.selectiveMerge)` = everyone）；删除 Pro 合并 guard；现有同 ID 跳过 / 覆盖 / 预览与 safety copy 保持 | **免费** | 免费（D-01/D-04） | `Features/Data/RestoreConfirmSheet.swift:103-128`、`BackupMergeService.swift`、`BackupScopeV15Tests.swift` | 高（改账本；必须保留事务 / 校验） | **已修复（服务 / 预览）** | 无权益可预览 / 合并；重复默认跳过、显式覆盖可用、预览一致；`testMergeDefaultsToSkipExistingAndCanOverwriteSameID` 等通过 | 否（D-04） |
| P1-06 | 已生成的范围备份取回 | 移除 `scopedBackupProRequiredView` 整页阻断；恢复确认页直接可用；合并调用不再查 Pro；范围备份仍不能完整替换 | **免费** | 永久免费（G-04；D-04） | `RestoreConfirmSheet.swift`（旧 guard 已删除）、`BackupMergeService` | 高（旧文件兼容） | **已修复（策略 / 服务）** | `FeatureAccessPolicyTests` 证明 `.selectiveMerge` 无权益允许；`testScopedBackupRestoreIsFreeRegardlessOfEntitlement` 合并成功；`testScopedBackupIsRejectedByFullRestore...` 保证不会整库覆盖 | 否（G-04） |
| P1-07 | 所有现有自动备份能力 / 历史保留 | 5 / 10 / 20 选项存在，无免费降级；旧偏好 / 目录 / 文件未变；未新建 schema；无日期的历史文件可读取 | **免费** | 免费 | `AutoBackupController`、`Features/Data/AutoBackupSettingsView.swift`、`AutoBackupAndAppLockTests.swift` | 中 | **已修复** | 原有 backing 测试（启用、本地 / 文件夹、burst、保留、reload）通过；无 entitlement 的启用写入测试通过 | 否（D-04） |
| P1-08 | UI / 启动 / 前后台权限排查 | 移除 `manage.pro` 销售行；About 的 Pro 文案改为准备中；Pro 计划页无购买 / 恢复按钮、无商品加载；RootView 修改为独立启动租约；`DataManagement` / `Restore` / `CategoryEditor` / `ManageHome` 不再用 `app.pro.isPro` 直接分支 | **免费** | 免费 | `Features/Settings/SettingsViews.swift`、`ProUpgradeView.swift`、`ManageHomeView.swift`、`DataManagementView.swift`、`RestoreConfirmSheet.swift`、`CategoryEditorView.swift`、`RootView.swift` | 中 | **已修复** | 源码搜索不再有业务层 `app.pro.isPro`；UI 测试 `testProPlanDoesNotOfferAnUnapprovedPurchase`、`testFormerProGatesAreFreeForEveryone` 通过；页面无 `pro.purchase` / `pro.restore` | 否（D-03/D-12） |
| P1-09 | StoreKit 基础设施保留 / 真实售卖关闭 | 保留 `ProStore`、`LedgerPro.storekit`、`com.personalledger.ios.pro`、currentEntitlements、updates、sync、purchase、restore、5 个 StoreKit Testing 测试。当前无 UI 入口 / 商品 / 价格加载 | **不售卖** | 等待有已批准、已验收 Pro 权益后才启用（P4/P5） | `Services/ProStore.swift`、`Resources/LedgerPro.storekit`、`PersonalLedgerTests/ProStoreTests.swift` | 中（保留但不可达） | **已修复：无空商品销售** | StoreKit Testing 5 项通过；ProPlan 无购买按钮 / 加载；`ProStore` 的调用只由 AppModel 初始化和 RootView 监听使用 | 是：候选与售卖启用（P4/P5） |
| P1-10 | 权限机制（当前 P1 新增） | `FeatureAccessPolicy` + `LedgerFeature` + `FeatureAudience` + `AppModel.canUse`；五个当前门禁显式 `.everyone`；缺失 row 默认放行；Pro only 时读 `isPro`；当前无 `.pro` 行 | **免费** | 集中表，改一项即可迁移 | `Domain/FeatureAccess.swift`、`AppModel.swift`、`FeatureAccessPolicyTests.swift` | 低（小文件；不涉及数据） | **已实施** | 集中表测试全部通过；AppModel 无权益测试全部返回 true；单测 / UI 通过。部分 Pro 分群未实现（本轮只评估） | 否（已按 D-13 评估；正式候选需批准） |
| P1-11 | 数据 / 购买逻辑操作测试 | 新增 `testAutomaticBackupIsAvailableWithoutProEntitlement`、`testScopedBackupRestoreIsFreeRegardlessOfEntitlement`、`FeatureAccessPolicyTests`（4 个）；删除 / 替换旧的“权益阻止备份”断言 | — | — | `PersonalLedgerTests/*` | — | **已完成** | 单元总数 **115**，全部通过；未通过删断言 / skip 取巧。UI 完整结果 48 / 48 通过 | 否 |

**旧门禁代码证据（P1 前）**：`v1.8.5` commit `6cd8418`。P1 后搜索 `app.pro.isPro` 在 `Features/` 无匹配；剩余引用仅在 `AppModel` 的组合 closure、FeatureAccess 通用方法、RootView 权益监听、ProStore 内部；它们不是实际收费门禁（见源码检索）。

## 2. 仍存在的功能和发布差异（未在 P1 做）

| ID | 项目 | 当前实际行为 | 建议权限 | 当前状态 | 建议下一步 / 验收 | 需负责人决定 |
| --- | --- | --- | --- | --- | --- | --- |
| A-01 | CSV 导入 / 导出 UI | 内部服务 / 测试在；用户界面没有入口 | 免费 | **未实现** | P2：复用 `ImportFlowView` / `CSVExportService`；预览 / 异常 / 重复 / 回滚 / 公式注入。D-12 | 否（已纳入规划） |
| A-02 | 恢复前安全副本回滚 | 每次恢复前生成全量副本；成功页只显示文件名；无选择恢复 UI，Application Support 不在文件共享目录 | 免费 | **未实现** | P2：可浏览 / 恢复 / 保留；同样免费、同样安全；旧文件可用 | 否 |
| A-03 | 备份提醒 | `backupReminderDays` 字段存在，无 UI / 通知 | 免费 | **未实现** | P2：本地提醒，无营销；不依赖服务器 / Pro | 否（D-12） |
| A-04 | 基础模板 UI | 数据表 / 迁移 / 备份测试有，尚无用户界面 | 免费 | **未实现** | P2 / 后续：基础模板免费；不回收 | 否（D-12） |
| A-05 | 帮助与反馈 | 只有公开网页 / GitHub | 免费 | **缺失** | P3：App 内 FAQ / 邮箱 / GitHub，不自动带数据 | 否 |
| A-06 | 隐私政策 App 内链接 | 没有 | 免费 | **缺失** | P3：Apple 5.1.1 要求；中英 / 简繁对应 | 否（审核要求） |
| A-07 | 支持邮箱 | 仓库中无邮箱；GitHub 可用 | 免费 | **缺失** | 负责人提供地址（D-10）；P3 一致展示 | 是（地址） |
| A-08 | 繁体中文 / 分类本地化 / 地区格式 | zh-Hans/en only；预置中文不翻；地区格式部分 | 免费 | **未实现** | P3：D-07；旧数据不破坏、按地区测试 | 是（范围） |
| A-09 | App Store 截图 / 元数据 / 审阅材料 | 旧 1.8.5 稿，仍多含 Pro 旧描述；9 张中图，无英文图 | — | **需更新** | P3/P7 随 1.8.6 修正；当前不提交 | 否（执行） |
| A-10 | 真机 / 覆盖升级 / StoreKit Sandbox / 外部合规 | 未验证；当前不卖 Pro；ICP/DSA 未确认 | — | **未验证** | P6/P7；品牌 / ICP / DSA 并行，不阻塞 P2–P4 | D-08/D-09 决定地区 |
| A-11 | Pro 新候选（批量修改 / 年度报告等） | 均未实现 | 候选 | **未批准** | 见 [MONETIZATION.md](MONETIZATION.md) 第 5 节；本轮只评估 | 是：是否立项 |
| A-12 | 旧 `ProUpgradeView` 文档 / 多语言旧字符串 | 页面已是不可购买计划页；部分旧翻译字符串仍留在 String Catalog 中未使用（不展示） | — | **未清理** | 后续去除无用旧文案，避免误解；目前 UI 无购买按钮 | 否 |

## 3. 权限机制：当前实现与扩展方式

```text
StoreKit → ProStore（仅购买权益：state / isPro / purchase / restore / updates）
                ↓
FeatureAccessPolicy.current（集中表：LedgerFeature → .everyone / .pro）
                ↓
AppModel.canUse(feature) → UI / 服务前检查
```

- **文件**：`PersonalLedger/Domain/FeatureAccess.swift`。
- **标识**：`LedgerFeature` 目前只含已有过门禁的五个能力（不是未来候选的预测列表）：`headlineMetrics`、`categoryPhotoIcon`、`automaticBackup`、`scopedBackup`、`selectiveMerge`。
- **值**：`FeatureAudience` 只有 `.everyone` / `.pro`。没有远程下发，不读 UserDefaults 购买值，不用设备标识。
- **当前**：`FeatureAccessPolicy.current` 五个均 `.everyone`；`.everyone` 短路，不读 `isPro`。把某个已批准并验收功能的规则改成 `.pro` 时，仅 change row + tests；但本轮没有任何 `.pro` 行。
- **未来转免费**：只改 `current` 里的 `.pro` 为 `.everyone`，不改业务实现、不改数据库；已有数据不因权限改变而删除或迁移。测试 `testChangingOnlyThePolicyMovesAFeatureToEveryone` 覆盖此语义。
- **权益失效 / 离线 / StoreKit 不可用**：`.everyone` 的正常功能始终 true；`.pro` 功能（目前没有）缺权益会 false。`ProStore.currentEntitlements` 是 StoreKit 的本地权益来源，退款通过 `Transaction.updates` 重新读取；真实退款未验证。
- **部分 Pro 用户**：本轮评估结论——单机无账号 / 无服务器方案无法跨换机 / 重装稳定区分同一“部分 Pro”分组，除非收集标识或引入服务端，与 G-05/G-06 冲突；当前不实现分群，只考虑全体 Pro；如果需要，未来单独设计，不能将未验收功能给付费用户。
- **数据兼容**：本轮没有 schema 变更、没有数据迁移、没有改变备份格式 / 路径 / 设置 key。`v1.8.6` 的 `AutoBackupController` 保留 `isEnabled`、路径、书签、5/10/20、最后成功时间结构。验证：现有 AutoBackup / BackupScope / Backup / ProStore 单元测试保留通过；1.8.5→1.8.6 升级真机待 P6。
- **保留 StoreKit**：`ProStoreTests` 5 项通过（加载一个 Non-Consumable、购买成功、fresh 实例读取 entitlement、失败、取消、UI/UK 价格）；真实商品未在 App Store Connect 创建证据。当前 `ProUpgradeView` 不调用 purchase / restore / loadProduct；`ProStore` 只在 `AppModel` 初始化与 `RootView` 监听使用。

## 4. 本轮测试 / 证据

- 构建：`xcodebuild build` 成功，`1.8.6 (19)`。
- 单元：**115 / 115 通过**（`.build/verify-v186-unit.log`），含 5 `ProStoreTests`；新增 4 个 `FeatureAccessPolicyTests`（全部旧 feature 免费、Pro audience 需 entitlement、仅改表转 free、AppModel 无权益全部 free）和 scoped restore / 自动备份 free 回归。
- UI：**48 / 48 通过**（43 功能 + 5 性能；`.build/verify-v186-ui.log`），含更新后的 `testFormerProGatesAreFreeForEveryone`、`testProPlanDoesNotOfferAnUnapprovedPurchase`、自动备份 / 范围导出 / 分类相册图标 / 顶部指标 / 关于页回归。
- 静态检查：`app.pro.isPro` 不再出现在 `PersonalLedger/Features`；Pro 页面无购买 / 恢复按钮；买卖 UI 不展示。
- **未验证**：真实设备、真实 Sandbox / 退款 / 离线 / 商品不可用、App Store Connect、实际 App Review、ICP、DSA、商标。没有用负责人真实账本或卸载真机 App。

## 5. 数据安全与剩余风险

- 保留原有：完整备份结构校验 / 临时库构建 / 校验后原子替换；恢复前安全副本；合并事务 & `PRAGMA foreign_key_check` / `quick_check`；冲突默认跳过；范围备份不得整库替换；同币种校验；不删用户其他文件。
- 当前残余：安全副本不可自助回滚（A-02）；自动备份 / 安全副本可增长（需 P2 保留策略）；真机与真实 StoreKit 未验证；iCloud provider 未验证；1.8.6 未做升级验证。未发现 P1 新引入的 schema / 数据破坏。
- 权限回退：如果未来把 `.everyone` 错改为 `.pro`，当前测试会失败；不可在未经负责人批准下改表。老备份读取 / 合并不受权限表控制（行 P1-06）。
- 未执行：schema/迁移变更、品牌/Bundle ID/商品 ID 变更、远程配置、营销 / 推送。

## 6. 仍需负责人决定

1. P4：是否批准将 **批量修改账单信息** / **年度消费分析报告**之一或二者立项为首发 Pro 候选？（本轮只推荐，不实现）
2. 是否以及何时向真实用户启用 Pro 售卖；当前没有任何可售权益，首发可先完整免费版。
3. D-10 独立支持邮箱地址；品牌正式商标 / 域名核验是否启动；ICP / DSA / 地区与价格。
4. 是否进入 P2 与 P3，以及 P3 的繁体 / 分类本地化范围。
