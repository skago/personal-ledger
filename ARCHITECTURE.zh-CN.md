# Personal Ledger — Architecture & Maintainer Map

> [English](ARCHITECTURE.md) · **简体中文**

> 适用于 V1.8.6 (Build 19)，数据库 schema v7，iOS 17+。
> 目标读者是维护这个仓库的开发者。这里只讲**当前代码实际怎么工作**，不重复产品规格；交互规则见 [UX Interaction Specification V1.3](docs/ux-interaction-spec-v1.3.zh-CN.md)。

## 1. 一眼看懂

Personal Ledger 是一个**本地优先、单机、无账号**的 iPhone 记账 App：

- UI：SwiftUI + Observation（`@Observable`），没有第三方架构框架。
- 持久化：SQLite，通过 GRDB 7.12.1 访问；业务数据在 Application Support 下的 `ledger.sqlite`。
- 图表：Swift Charts（两折线 + 点）。
- 文件：JSON 完整备份、相册图标（`CategoryIcons/`）；ZIPFoundation 仅用于旧 XLSX 导入的读取（当前无 UI 入口）。
- 购买：账页 Pro 保留 StoreKit 2 的非消耗型一次买断模式与基础设施（不是订阅），但当前没有已批准并验收的 Pro 专属权益；不售卖 Pro，也不展示购买 UI。功能访问由集中式 `FeatureAccessPolicy` 决定（`Domain/FeatureAccess.swift`），五个旧门禁均为 `.everyone`。StoreKit 只提供购买权益（`ProStore`），不靠本地布尔值，也不门禁当前功能。
- 网络：无业务网络请求；StoreKit 在启动时只观察可选 Pro 权益；当前版本不加载商品、不开放购买。

依赖方向只有一个方向，禁止反向引用：

```text
Features/Components (SwiftUI)
        ↓ @Environment(AppModel.self), @Environment(AppRouter.self)
App (AppModel / AppRouter / RootView)
        ↓
Data (Repositories, DatabaseManager, Migrations)   Services (Backup / Import / Pro / Icons)
        ↓                                                ↓
Domain (Codable records, Money, DateOnly, filters) ← Service helpers
        ↓
SQLite (GRDB) + UserDefaults(只存首页时跨) + local files
```

`Domain` 不依赖 SwiftUI，也尽量不依赖 Data。新业务规则优先放在 Domain 的纯函数或值类型里，便于单测。

## 2. 目录地图

| 目录 | 行数量级（Swift） | 职责 |
| --- | ---: | --- |
| `PersonalLedger/App` | ~0.4k | `PersonalLedgerApp` 入口、`AppModel` 全局依赖/状态、`AppRouter` Tab 与路由、`RootView` Tab/NavigationStack 装配。 |
| `PersonalLedger/Domain` | ~2.1k | 数据记录/草稿、`Money`、`DateOnly`/`DateDisplay`、时间范围、搜索过滤、`BackupExportScope`、货币换算、分析模型、`L10n`。 |
| `PersonalLedger/Data` | ~2.1k | `DatabaseManager`、`Migrations`、`SeedData`、按领域拆的 Repository。 |
| `PersonalLedger/Services` | ~3.2k | `BackupService`/`BackupFileCodec`/`BackupScopeService`/`BackupMergeService`、`AutoBackupController`、`AppLockController`、旧 CSV/XLSX/Import 流程、`CategoryIconStore`、`ProStore`。 |
| `PersonalLedger/Features` | ~9.2k | 页面；顶层目录 = 功能边界：Home、Entry、Search、Analytics、Manage、Data、Settings。 |
| `PersonalLedger/Components` | ~0.9k | 可复用视图：`MoneyText`、时间范围控件、滚轮、主题、未换算区块、`AppLockScreen`/`PrivacyShieldView`。 |
| `PersonalLedgerTests` | ~2.7k | 单元测试与性能基线；`Fixtures/` 是 CSV/XLSX 样例；`AutoBackupAndAppLockTests.swift` 覆盖 v1.4 功能；`BackupScopeV15Tests.swift` 覆盖范围导出/合并。 |
| `PersonalLedgerUITests` | ~1.7k | 46 条 XCUITest：41 个功能流程在 `PersonalLedgerUITests.swift`，5 个性能流程在 `PersonalLedgerPerformanceUITests.swift`。 |

当前 Swift 代码约 **1.9 万行（含测试）**，App 源码约 1.6 万行。没有 `.xcodeproj` 之外的手写工程状态：`project.yml` 是工程定义源，`PersonalLedger.xcodeproj` 由 XcodeGen 生成。**不要直接长期编辑 pbxproj；改 `project.yml` 后重新 `xcodegen generate`。**

### 2.1 关键文件（先读这些）

1. `App/PersonalLedgerApp.swift` → `App/AppModel.swift` → `App/RootView.swift`  
   App 怎么启动、依赖怎么组装、Tab 怎么挂载。
2. `Domain/Money.swift`、`Domain/CurrencyModels.swift`、`Data/TransactionRepository.swift`  
   金额/币种语义与事务保存。改账务前必须读。
3. `Data/Migrations.swift`、`Services/BackupService.swift`  
   数据升级和恢复兼容；改 schema 时两处必须一起改。
4. `Domain/Localization.swift`、`Resources/Localizable.xcstrings`、`Resources/LocalizationFallback.json`  
   中英切换与动态字符串。
5. `PersonalLedgerTests/UXV13Batch3Tests.swift`、`PersonalLedgerTests/BackupTests.swift`  
   多币种快照/迁移/备份的回归样例。
6. `Services/AutoBackupController.swift`、`Services/BackupFileCodec.swift`、`Services/AppLockController.swift`
   设备本地备份触发/保留/重试、压缩备份格式，以及 L1 应用锁状态机。

## 3. 启动、状态和刷新

```text
PersonalLedgerApp
  └─ @State AppModel.makeForLaunch()
       ├─ DatabaseManager(url: defaultDatabaseURL())   ← 生产路径
       │    └─ Migrations.migrator.migrate(...) → SeedData.ensureSettings...
       ├─ 所有 Repository / Services
       ├─ appSettings = settings.fetch()
       └─ RootView().environment(model).environment(router)
```

- `AppModel.makeForLaunch()` 在 DEBUG 下会读取 `UserDefaults` 的 `uiTesting/resetStore/seedDemo/seedEmpty`。**只有 UI 测试**走 `temporaryDirectory/PersonalLedgerUITest/ledger.sqlite`；正常启动走 Application Support，不要改变这个隔离边界。
- `AppModel.dataDidChange()` 是 UI 的刷新总线：递增 `dataVersion`，重读设置，并把 `L10n.locale`、`CurrencyDisplay.baseCurrency` 与设置同步。页面用 `.task(id: app.dataVersion)` 或依赖 `dataVersion` 重载。新增页面的第一刷新入口优先复用这个，而不是另设通知。
- `AppRouter` 保存四个 Tab 的选中状态、`billsPath` 与独立的 `analyticsPath`、记一笔的 `returnTab` 与 `entrySessionId`。明细/搜索/图表各自保持自己的 NavigationStack 上下文；`EntryFlowView` 的 `.id(router.entrySessionId)` 让每次记一笔都是新表单。
- 页面大多是 **`@State` 表单/局部状态**，全局事实来自 `AppModel.appSettings` 或 Repository 查询。这里没有大规模 ViewModel 层，不要求为了模式统一强行引入。

### 3.1 写入后怎么通知 UI

1. Repository 写库（GRDB `manager.write` 在一个事务里完成相关写入）。
2. 调用处 `app.dataDidChange()`。
3. `AppModel` 重读设置/语言/币种；各页面 `.task(id:)` 重新加载当前查询。
4. 可重复提示（错误、警告、剪贴板确认等）用 `app.showToast("…")`（会自动 `L10n.localized`）。数据变更成功确认用 `app.showSuccessToast("…", once: .someAction)`：同一种操作类型只首次显示。标记保存在设备本地 UserDefaults（`ledger.toast.once.v1`），不进入账本备份，也不依赖已本地化的文本。

不要把写事务拆到多个 `manager.write` 调用里；需要原子性的操作（保存 + tag、恢复、基准切换）必须在一个写事务内。

页面的查询与重解码应走异步 `DatabaseManager.read`（以及 Repository 的 `…Async` 辅助方法）。GRDB 在串行数据库队列执行并支持任务取消，结果仍回到主 actor 更新状态。`allDetails` 不再构造巨型 `IN` 列表，标签查询分批执行。手动 JSON 导出、备份文件解码和完整替换恢复使用 `Task.detached`；必须保留现有的验证、安全备份、原子替换顺序。

### 3.2 自动备份与应用锁生命周期

- `PersonalLedgerApp.init()` 创建 `AppModel` 并调用 `model.autoBackup.registerBackgroundTask()`，为 `com.personalledger.ios.autobackup.refresh` 注册 `BGTaskScheduler`；Info.plist 有 `fetch` 后台模式与 allowed identifier。
- `RootView` 观察 `scenePhase`：`.active` 调用 `autoBackup.appDidBecomeActive()` 和 `appLock.appDidBecomeActive()`；`.background` 调用对应的 `…DidEnterBackground()`。`.task` 负责首次前台检查。
- `AppModel.dataDidChange()` 调用 `autoBackup.noteDataChanged()`。控制器合并 30 秒内变更成一份快照；进入后台会冲刷待处理任务；回到前台时如果从未成功、上次有错误或超过 24 小时会重试。
- 自动备份状态是 UserDefaults key `ledger.autoBackup.preferences` 下的 JSON `AutoBackupPreferences`：开关、目的地、保留份数、security-scoped bookmark、上次成功/尝试/错误/大小。它是**设备本地**状态，故意不进入 `LedgerBackup`。
- `appLock.isLocked` 时 `RootView` 覆盖 `AppLockScreen`，并禁用、accessibility 隐藏下方 TabView；`scenePhase != .active` 时 `PrivacyShieldView` 盖住 App。锁状态为 `ledger.appLock.*` UserDefaults（开关 + 宽限时长，不是密钥）；L1 只用 `.deviceOwnerAuthentication`，不存生物识别或 App PIN。
- UI 测试通过 `AppModel(preferencesDefaults:autoBackupLocalDirectory:appLockAuthenticator:)` 注入独立的 `com.personalledger.ios.uitestPreferences` suite、临时 `AutoBackups` 目录和（DEBUG）延迟成功的验证替身。`HomeTimeRangePreference` 仍用标准 UserDefaults。

## 4. 数据库与迁移

当前 schema v7。16 张表：

- **账本主数据**：`transactions`、`categories`、`tags`、`transaction_tags`、`merchant_presets`。
- **设置/偏好**：`app_settings`（单行 id=1：currency、appearance、defaultType、backupReminderDays、metricsConfig、language）。
- **常用配置**：`favorite_categories`、`favorite_category_state`。
- **模板（兼容保留）**：`templates`、`template_tags`；模板 UI 已移除，但表/仓库/旧备份字段保留，勿在不写迁移的情况下删除。
- **导入审计**：`import_batches`（旧导入代码保留但用户不可达）。
- **汇率**：`exchange_rates`（按 base_currency+currency 唯一）、`transaction_rate_history`（旧快照归档）。
- **迁移记录**：`grdb_migrations`。

迁移注册在 `Data/Migrations.swift`；顺序（必须只追加）：

`v1_initial → v2_frequent_configuration → v3_template_restore → v4_category_custom_icon → v5_manage_metrics → v6_app_language → v7_multi_currency`

**硬规则**

- 已合并的迁移不能改；新增迁移必须 add-only（新列给 NULL/default，或新表），不要 Drop/Rewrite 用户账本。重命名表/列要做兼容迁移。
- `currentSchemaVersion` 要更新；凡是断言 schema version 的测试（BackupTests/UXBatch/UXV12/UXV13Batch*）一起更新。
- `LedgerBackup.schemaVersion`、`BackupService.makeBackup/validate/restore` 一起考虑；旧备份读取（缺字段/旧 schema）要继续通过。
- 对 `transactions` 的新列要检查四条路径：`TransactionRepository.save`（新/编辑）、`TransactionRepository` 的查询、`BackupService` 的编码/校验/恢复、`SeedData`/`DemoDataSeeder`/`ImportService` 的兼容。
- 写迁移时补一个临时 `DatabaseQueue` 旧 schema→新 schema 的测试（`migrate(upTo:)` 后插入旧结构，再用新 `DatabaseManager` 打开）。`UXV13Batch3Tests.testSchema6To7Migration…` 是现成模板。

### 4.1 金额/币种不变量（最容易出 bug）

- **无浮点**：金额一律 `Int64` minor 单位。解析、换算用 `Decimal`；换算后 `.plain` 四舍五入到整数 minor。
- `transactions.amount_minor` 永远是**原币**金额；`original_currency` 是交易币种。
- `base_amount_minor` 是保存时刻换算到 `base_currency` 的基准金额；`conversion_status='unconverted'` 时必须是 `NULL`，**绝不能按 1:1 进入任何合计**。
- `statisticalBaseMinor` 是读侧唯一入口：converted → `base_amount_minor ?? amount_minor`；unconverted → nil。所有汇总/趋势/分类/搜索汇总都必须走它。
- 默认币种 = `app_settings.currency`；`CurrencyDisplay.baseCurrency` 只是 UI 侧的镜像，通过 `AppModel.dataDidChange` 同步。不要在 View 里直接改它。
- 汇率方向固定：**1 原币 = rate 基准货币**；`exchange_rate` 保存规范化十进制字符串。`rateSource`: `base`/`manual`/`legacy`/`base_change`/`import`。
- 修改 `exchange_rates` 只影响后续预填，不能更新已有交易；编辑交易或基准切换前要写 `transaction_rate_history`。
- 小数位来自 `CurrencyCatalog.fractionDigits`（JPY=0、CNY/USD=2、KWD=3）；`Money.parse` / `decimalString` / `CalculatorEngine.minorUnits` 都要传对应 digits，搜索上下限也不例外。
- 基准切换在 `CurrencyMigrationService.changeBase` 单事务中完成；缺任何必需原币的 rate 必须阻止；不要绕过它直接 UPDATE `app_settings.currency`。

### 4.2 日期 / 分类 / 搜索

- 日期是 `DateOnly` 的 `YYYY-MM-DD` 字符串；周从周一开始；时间范围/解析见 `Domain/TimeRangeSelection.swift`、`Domain/DateOnly.swift`。
- 交易必须挂**可选的叶子分类**；`CategoryRepository` 校验父子级与停用状态。系统的「待分类」不出现在可选分类网格里，但 `TransactionRepository.save` 会把缺失的 `categoryId` 规范化为与收支类型匹配的系统分类，而不是拒绝保存。模板/旧分类数据兼容要保留。
- 搜索条件 `SearchFilter` 是不可变语义的 Hashable 值（日期、类型、分类、标签、金额、排序）。金额上下限包含边界；同维度 OR、不同维度 AND。搜索汇总/按金额排序按**基准金额**，未换算不参与金额过滤。
- 明细与图表时间范围限制为年/季/月/周/自定义；搜索保留更宽的 V1.1 范围。不要把 `HomeTimeRangePreference` 和搜索范围混在一起。
- 图表分类统计由右上角常驻的直接饼图按钮打开一个二级 sheet（不是“更多”菜单）；主图表滚动区只放汇总、趋势和明细。分类统计始终显示图表，可在条形图 / 饼图间切换；饼图拖动选分类，条形图点分类行直接进明细。分类下钻会关闭 sheet 并 push 搜索页，同时保留范围/趋势选中/排序/分类状态。`TimeRangeBar` 用 `ViewThatFits` 横排快捷跨度：可见的胶囊用 `timeRange.quick.<kind>`，溢出菜单中的隐藏项复用同样标识。可滚动趋势必须同时支持点选与横向拖动：使用 `.chartGesture`（不要放会拦截触摸的 `chartOverlay` 点击层），并在范围/粒度变化时重置 `chartScrollPosition`。

## 5. 主要功能实现位置

| 功能 | 入口/重点文件 |
| --- | --- |
| 明细首页、分组、筛选、加载 | `Features/Home/LedgerHomeView.swift`、`Domain/TimeGrouping.swift`、`Components/TimeRangeControls.swift`、`Domain/TimeRangeSelection.swift` |
| 记一笔（新交易） | `Features/Entry/EntryFlowView.swift`（单页表单、键盘、币种/汇率） |
| 编辑账单 | `Features/Entry/EntryEditorView.swift`（复用 `TransactionDraft`、写库、归档） |
| 搜索 | `Features/Search/SearchView.swift`、`SearchFilterSheet.swift`、`Data/TransactionRepository.swift` |
| 图表 | `Features/Analytics/AnalyticsView.swift`、`Data/AnalyticsRepository.swift`、`Domain/AnalyticsModels.swift` |
| 月度财务回顾（P4.1.2） | `Features/Review/FinancialReviewView.swift`、`FinancialReviewBillsView.swift`、`Domain/FinancialReview*`、`Data/FinancialReviewRepository.swift`、`Domain/AmountPrivacy.swift`；入口在 `AnalyticsView` 与 `ManageHomeView`；`AppRouter.managePath` |
| 我的/设置 | `Features/Manage/ManageHomeView.swift`、`Features/Settings/SettingsViews.swift`、`Features/Settings/CurrencySettingsViews.swift` |
| 数据管理 | `Features/Data/DataManagementView.swift`、`Services/BackupService.swift`、`Features/Data/RestoreConfirmSheet.swift` |
| 自动备份 | `Services/AutoBackupController.swift`、`Services/BackupFileCodec.swift`、`Features/Data/AutoBackupSettingsView.swift` |
| 自定义导出 / 合并恢复 | `Domain/BackupScope.swift`、`Services/BackupScopeService.swift`、`Services/BackupMergeService.swift`、`Features/Data/CustomBackupExportView.swift`、`Features/Data/BackupFilterViews.swift` |
| 应用锁 | `Services/AppLockController.swift`、`Components/AppLockScreen.swift`、`Features/Settings/AppLockSettingsView.swift` |
| 旧导入/导出（无 UI 入口） | `Features/Data/ImportFlowView.swift`、`Services/ImportService.swift`、`XLSXReader.swift`、`CSVExportService.swift`，**保留兼容不要删测试** |
| 币种/汇率 | `Domain/CurrencyModels.swift`、`Data/CurrencyRepository.swift`、`Features/Settings/CurrencySettingsViews.swift`、`TransactionRepository.save` |
| 账页 Pro | `Services/ProStore.swift`、`Features/Settings/ProUpgradeView.swift`、`Features/Settings/SettingsViews.swift`、`Resources/LedgerPro.storekit` |
| 语言 | `Domain/AppLanguage.swift`、`Domain/Localization.swift`、`Resources/Localizable.xcstrings`、`Resources/LocalizationFallback.json`、`App/RootView.swift` |
| 相册分类图标 | `Services/CategoryIconStore.swift`、`Features/Manage/CategoryEditorView.swift`、`Components/CategoryIcon.swift` |

## 6. 本地化

- 支持 `system` / `zh-Hans` / `en`。`app_settings.language` 存选择；`AppLanguage.resolvedLocale(stored:)` 决定 `L10n.locale`。
- `Text("中文 literal")` 用 `Localizable.xcstrings`（812 条，均有 en）。`L10n.localized(...)` 先查 `LocalizationFallback.json`（动态字符串、模板 `%arg`），再查 Bundle。
- 所有在 model/date 上计算出来、随后作为 `Text(someString)` 显示的字符串必须经 `L10n.localized(...)`，否则 SwiftUI 环境 locale 不会翻译。
- **改文案的流程**：改源字符串 → 用 `xcstringstool extract` 与新目录对比（或审 Xcode 字符串目录）→ 给所有新 key 填 en → 重新导出 `LocalizationFallback.json`（catalog 里有 en 的 key/value 表）→ 跑 `LocalizationV13Tests` 和 UI 英文测试。
- 不要翻译业务数据（用户分类/标签/商户/备注、导入数据）。本地化只覆盖 UI/系统枚举/日期格式。
- 语言切换会重建 RootView 的 TabView（`.id(locale)`）——当前二级页会回到 Tab 根，这是当前明确行为。

## 7. 备份与恢复边界

- `BackupService.makeBackup` 生成 `LedgerBackup`（全部核心表 + appSettings + category icons + favorites + exchangeRates + transactionRateHistory）。`LedgerBackup` 字段是有很多可选默认值的 Codable，以便读旧备份。
- `validate` 在恢复前校验版本/唯一引用/外键/设置币种/汇率等；`restore` 用临时库 + `quick_check` + 安全副本，最后原子替换。不要单独绕过它恢复。
- 旧 schema 备份在 `insertBackup` 里回填 v7 外币快照；新备份按表字段恢复。有跨表约束时先插父后插子。
- **自动备份文件**是 `PLB1` magic + zlib 压缩的 `BackupService.encode` JSON（`BackupFileCodec`，扩展名 `.plbackup`）。`decode` 同时识别压缩与旧 JSON，然后走同一个 `BackupService.validate(data:)`；`DataManagementView` 把原始 JSON 交给既有原子 `BackupService.restore` 路径。
- `AutoBackupController.backupNow` 在 `Task.detached(priority: .utility)` 执行 `makeBackup + encodeCompressed`，用 `NSFileCoordinator` 原子写入，并只清理超出保留数的 `PersonalLedger-Auto-*` 文件。目的地 `.folder` 解析 security-scoped bookmark 并写到 `<所选文件夹>/PersonalLedger Backups/`；`.local` 写到 `Documents/AutoBackups/`。
- 自动备份不改数据库 schema；设置、书签、状态全部设备本地。`DataManagementView` 的恢复选择器同时接受 `.json` 与 `.plbackup`。
- **范围导出**使用 `format_version = 2` 与 `export_scope`（`date_from`、`date_to`、`type`、`category_ids`、`include_settings`）。`BackupScopeService.makeScopedBackup` 通过 `BackupScopeFilter` 过滤，并带上引用闭包（分类及祖先、标签、图标、导入批次、汇率历史），不含设置/未引用字典。v1 仍是完整备份格式；旧版 App 拒绝 v2，不会误拿子集覆盖整库。
- **选择性合并恢复**（`BackupMergeService`）支持 v1 或 v2 输入，使用兼容 v2 的范围。`preview` 只读计算新增/跳过/覆盖数量与新增分类/标签/批次；`merge` 按 ID → 类型+路径 → 新建解析分类，按 ID → 不区分大小写名称 → 新建解析标签，不改设置/汇率预设/模板/常用分类，要求同基准货币和 schema v7，先写全量安全副本，再在单事务中提交。默认跳过同 ID，覆盖为显式开关。完整替换仍只允许 v1（`BackupService.restore` 会拒绝 v2）。

## 8. 测试与质量门

| 命令 | 作用 |
| --- | --- |
| `xcodebuild test ... -only-testing:PersonalLedgerTests` | 110 个单元测试（含 privacy manifest 检查、5 个 StoreKit Testing、性能基准、可靠性/性能回归、旧导入 fixture、迁移/备份、自动备份/应用锁、`BackupScopeV15Tests`）。 |
| `xcodebuild test ... -only-testing:PersonalLedgerUITests` | 47 个 UI 测试：42 个功能流程 + 5 个性能指标流程（启动、首屏、热恢复、搜索快速筛选、滚动内存/CPU）。 |
| `xcodebuild test ...` | 全量 147 项。 |
| `xcodebuild build ... -configuration Release` | 模拟器 Release 体积检查。 |

10k 行性能基线（Debug 模拟器，`PerformanceTests`）：搜索 P95 2.49ms/80 查询、统计 P95 43.83ms/40 查询、allDetails + 按日分组 P95 131.15ms/20 次（V1.6 优化后的最终运行）。每次改查询都要重跑并记录。修改前后对比、阈值与模拟器限制见 [V1.6 报告](docs/performance-and-ux-report-v1.6.zh-CN.md)。

备份探测（10k 行，Debug 模拟器）：`makeBackup + encode` 85–101ms，JSON 约 3.55MB。修改备份 DTO 后要重测。手动备份导出/读取与完整替换恢复也在后台线程执行；不要在 `dataDidChange` 里加同步备份。

**UI 测试约定**：均通过 `launch(seedDemo:reset:)` → `-uiTesting YES` → `tmp/PersonalLedgerUITest/ledger.sqlite`，不碰真实账本；自动备份/应用锁偏好使用独立的 `com.personalledger.ios.uitestPreferences` suite 和临时 `AutoBackups` 目录。`HomeTimeRangePreference` 仍在标准 `UserDefaults`，真机跑测试会改它（真机小心，或跑完恢复）。图标题 id 等可访问性标识是对测试的契约。

## 9. 常见修改配方（Recipe）

### 新增一个账本字段

1. `Models.swift` 的 record / `TransactionDraft` / required init(transaction:) 加字段。
2. `Migrations.swift` 新增 `v8_...`（add-only 列，旧值默认/回填写清楚；`currentSchemaVersion=8`）。
3. `TransactionRepository.save` 写入，必要时 `TransactionRateHistory` 或新表一起写；列表/搜索/分析 SQL 也要按新语义。
4. `BackupService` 编解码/校验/恢复（缺字段的旧备份要能过）；更新 schema 断言测试。
5. 更新 Domain 的 `statisticalBaseMinor` / `Money` 类似计算入口，**不要在 View 里复制汇总逻辑**。
6. 写迁移测试 + 备份 round-trip 测试 + 至少一条 UI/单元行为测试。

### 加一个页面/入口

- 已存在 Tab 的子页：向 `BillsRoute` 或该 Feature 的导航里加 route；页面在 `Features/<Area>/`；二级页用系统左上返回/SwiftUI `NavigationLink`，不自行加右上“取消”。
- 持久化设置：`AppSettingsRecord` 新字段 → schema → SettingsRepository/SettingsView → `AppModel.dataDidChange` 同步。如果属于“恢复默认设置”的显示偏好，还要把它写进 `AppModel.resetDisplayPreferences()` 与单元测试的保留清单。
- 新界面字符串：catalog 的中文源 key + en 译文补齐；不把业务数据本地化。

### 加一个顶栏指标

`Domain/ManageMetrics.swift` → `ManageHomeView` 的 `defaultSelection`/allowed values/JSON encode（最多 4 个）→ 对应点击下钻 → `ManageMetricsEditor` → UI/单元测试。不要把可选集合放在 View 私有常量里。

### 改币种/汇率

优先改 `CurrencyModels.swift`/`CurrencyRepository.swift`；让 `CurrencyMath` 保持纯函数；让所有汇总继续只走 `statisticalBaseMinor`；更新 `CurrencyMathV13Tests`/`MultiCurrencyRepositoryV13Tests`。千万不要给“unconverted”填 0 或 fallback 成原额。

## 10. 已知技术债 / 下一次重构落点（不急着一次做完）

优先级按“收益/风险”排序：

1. **Ultra-large views**：`EntryFlowView` 866 行、`EntryEditorView` 765、`AnalyticsView` 803、`LedgerHomeView` 497、`SearchView` 484、`SearchFilterSheet` 410、`CurrencySettingsViews` 400。只把**内聚且独立**的区块拆成 `private` 文件级子视图/纯 helper；不要引入第二套状态容器或ViewModel框架。
2. **UI tests single file** ~1.3k 行、一个 class。把 `launch/scroll/openTab` helpers 移到 `UITestSupport.swift`，测试按 feature 拆类（保留共享 base/extension），避免改一个测试触碰全文件。
3. **TransactionRepository** 460 行混合写/查/筛选/详情/标签。按 extension 分文件（Writes / SearchQuery / Details / FilterSQL），公开 API 不变；逐步加索引与查询计划测试。
4. **Import / CSV / XLSX 旧流程**仍是用户不可达代码（约 1.5k 行 + 测试）。保留兼容是当前决定；如果未来移除，先确认旧备份/旧 UX 测试和 PRD 约束，再整体移至 `Legacy/` 或子包，而不是散删。
5. **Strings**：812 条 catalog 中既有历史文案；新增/删除统一走工具，避免手改污染。当前没有提交自动同步脚本，后续可加一个 `scripts/update_localization_fallback.py`（只从 catalog 的 en 生成 fallback，生成前做 diff check）。
6. **设备本地偏好放在 `UserDefaults`**：HomeTimeRange 仍用标准 defaults；v1.4 的 `AutoBackupController`/`AppLockController` 已使用测试可注入存储。以后优先沿用可注入模式，除非明确需要，否则不要放进 `LedgerBackup`。

不要做的大改：重写数据层、换 GRDB/SwiftData、把全部页面改成 TCA、把现有 model 分层全部重命名。这个代码量下收益低、回归风险高。每次只做一块，测试绿灯后单独提交。

## 11. 真机与构建

- 模拟器测试：`xcodebuild test -project PersonalLedger.xcodeproj -scheme PersonalLedger -destination 'platform=iOS Simulator,id=…' -derivedDataPath .build/DerivedData CODE_SIGNING_ALLOWED=NO`。
- 真机测试：需要在 `project.yml` 之外临时给 xcodebuild 传自己的 `DEVELOPMENT_TEAM`（不要把它提交到工程），或生成个人 xcconfig。真机 UI 自动化还取决于“设置 → 开发者 → 启用 UI 自动化”、解锁状态和本机工具链；模拟器测试不受这一限制。不要把某个真机的 UI 自动化结果当成所有设备都默认通过。
- 版本号：`project.yml` 的 `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` 是唯一来源；发布前与 tag/CHANGELOG 对齐。

---

*本文件以 2026-12-20 的 V1.8.6 代码为准（完整的 V1.3 交互规格仍是历史参考）。若代码改了而文档没改，以源码 / 测试为准，并在同一 PR 更新本文件。*
