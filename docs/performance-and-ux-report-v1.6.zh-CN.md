# Personal Ledger V1.6 性能与用户体验优化报告

> 日期：2026-12-18　·　基线：`main` / `3c3f758`　·　数据版本：schema v7（未改动）

## 摘要

本轮没有增加业务功能，也没有修改数据库结构、迁移或用户数据。工作集中在四个方面：

1. 把主线程上的 SQLite 查询、统计、JSON 编解码和完整替换恢复移到后台，并让 SwiftUI 正确取消过期任务。
2. 缩小统计重算范围和首页派生数据范围；去掉已经排好序数据的二次排序、每笔交易重复解析/格式化日期等重复工作。
3. 去掉首页为分组列表创建的第二份扁平行数组，直接递归渲染分组树。
4. 修复几项与性能无关但影响长期体验的问题：自定义分类图标反复解码、系统恢复阻塞主线程、44pt 点击区域、统计纵轴写死 `¥` 和两位小数、全量明细的超大 SQLite `IN` 参数列表、搜索筛选的固定 180ms 延迟。

**结论：** 在本轮覆盖的模拟器与隔离测试数据上，没有发现 P0 级数据安全问题；已定位的 P1 问题均已处理或通过实测消除。可以进入长期自用测试阶段。开始 App Store 发布准备前，仍必须在真实 iPhone 上用 Instruments 验证启动、滚动、能耗和真实数据规模。

## 1. 环境、方法与限制

- 机器/工具链：macOS，Xcode 27.2（27B52），iPhone 17 Pro 模拟器，iOS 26.2，Debug 配置。
- 单元/Repository 基准：`PersonalLedgerTests/PerformanceTests`，10,000 笔确定性账单（含 1,667 条标签关联）写入内存数据库；先预热，再统计 P95。搜索 80 次查询、统计 40 次查询、首页全量明细加分组 20 次、纯分组 20 次。
- UI 基准：`PersonalLedgerUITests/PersonalLedgerPerformanceUITests`，使用临时 UI 测试数据库与同一 10,000 笔夹具，不会碰真实账本；每个 UI 指标重复 5 次（滚动 3 次）。
- “终止进程后启动”指 App 进程被杀掉后从冷进程重新启动，但模拟器磁盘/系统缓存已经预热；它不是设备重启后的首次安装启动。“热恢复”指进程仍在、从后台回到前台。
- **模拟器结果不能代表真实 iPhone**：Debug 构建、模拟器调度/内存统计、XCTest 驱动开销都不同于真机。本报告的所有改善都只对同一环境、同一测试的修改前后相对比较作数。

## 2. 审计发现与优先级

### P0

未发现会在正常使用中造成数据丢失或不可用的问题；本轮没有修改真实账本，也没有执行任何生产数据迁移。

### P1（已处理）

| 问题 | 证据 / 影响 | 处理 |
| --- | --- | --- |
| 首页、搜索、统计在 SwiftUI `.task` 中同步读写 SQLite 和做全量计算 | 主线程阻塞；10,000 行下首页 `allDetails` 加分组的 P95 为 167.87ms，统计为 56.93ms（Debug 模拟器）。真实数据更大时直接表现为切换范围、打开页面卡顿 | 在 `DatabaseManager` 增加 GRDB 串行数据库队列上的可取消异步 read；首页、搜索、统计、我的概览改用异步路径。页面状态回到主线程后更新 |
| 统计算法失效范围过大 | 只改明细排序、趋势粒度或选中某个趋势桶，也会重算基础统计、活动区间统计和全部明细；反复加载相同数据 | 为统计增加基础快照、桶快照、明细三类独立缓存键；排序只重查明细，粒度只重算趋势，桶切换不重算基础统计 |
| 完整恢复在主线程同步执行 | `RestoreConfirmSheet.restoreFull` 名义上是 Task，但直接同步调用 `BackupService.restore`；备份大、SQLite 校验和文件替换会冻结界面 | 使用后台 `Task.detached` 执行，仍沿用原有“先验证、先写安全备份、再原子替换”的流程 |
| 首页完整明细和 `IN` 参数列表随历史数据增长 | `allDetails` 先取全部 ID 再按超大 `IN` 查同一批交易；标签查询同样使用 `IN`。长期积累可能碰到 SQLite 变量上限 | 明细主查询直接取交易并按条件排序；标签查询每 2,000 个交易分批。列表 P95 由 167.87ms 降到 131.15ms |
| 自定义分类图标每次视图刷新都读磁盘并重新解码 | `CategoryIconStore.image` 没有缓存，列表滚动/布局会反复 `Data(contentsOf:)` + `UIImage(data:)` | 有上限（8MB）的进程级 `NSCache`，首次解码后复用；覆盖保存、删除、恢复时按“目录 + 文件名”失效 |

### P2（已处理）

- 首页 `body` 中汇总、筛选、分组、构建行列表会在每次状态变化时重复执行；收起/展开一个分组也要重新分组全部交易。现在分组结果在加载/筛选/分组粒度变化时构建一次，行列表由递归视图直接渲染，不再生成第二份扁平数组。
- `TimeGroupingBuilder` 原先层层按交易调用日期分桶/标题格式化，并且对已按日期从新到旧排好的数据再次排序。现在日期只解析一次、每个唯一分组只算一次标题、合计单次遍历，并允许仓库已排序的结果跳过二次排序。10,000 行纯按日分组 P95 由 80.26ms 降到 51.60ms。
- `DateOnly(string:)` 对所有已持久化的 `YYYY-MM-DD` 仍走 `Calendar`/`DateComponents` 校验和字符串替换。新增严格格式快路径与纯 Gregorian 月份校验。它同时改善统计标签生成和 JSON 校验；`JSON validate` P95 由 92.19ms 降到 50.58ms。
- “我的”概览为了两个总计金额加载所有交易并生成趋势/分类明细。新增两个 `SUM` 的 `totals` SQL，与统计快照共用同一换算规则；概览的计数也改走 `fetchCount` 和异步方法。
- 第一次备份导出和恢复文件读取在主线程做 JSON 编解码。现在放到后台，并在生成备份、读取备份时给出本地化进度提示，重复点击被禁用。
- 搜索每次筛选/排序变化都固定等待 180ms，理由是给键盘输入防抖。现在只有“关键词变化且其他条件不变”才防抖；快速筹码、范围、排序立即查询。
- 分类/标签/排序等小型操作按钮的命中区域不足 44pt（视觉胶囊本来较小）。增加透明命中高度而不放宽视觉胶囊。
- 分类统计纵轴写死 `¥` 且假设两位小数；基准货币为 JPY/KWD 或其它币种时刻度和符号错误。现在按当前基准货币的小数位缩放坐标并使用本地化货币格式。
- `L10n.locale` 和 `CurrencyDisplay.baseCurrency` 会被后台统计读取，同时主线程可能切换语言/币种。改为加锁的属性访问，`DatabaseManager` 的队列引用替换也加锁，避免并发读写竞态。

### P3（保留观察）

- 首页仍会在所选范围内取回全部明细后再分组（没有数据库级分页）。本轮把读取移出主线程并通过递归列表减少峰值内存；多年一笔不落的超大范围仍会线性增内存，建议以后有真实大账本数据时再考虑窗口分页。
- 关键词搜索仍是 SQLite `LOWER` + `INSTR` 全表扫描；10,000 行下 P95 约 2.2–2.5ms，暂时不值得引入 FTS 表结构迁移。若未来接近十万行，再单独评估 FTS5。
- 全局 `dataVersion` 仍会让所有存活页面重新加载；本轮通过后台查询、取消和缓存降低了影响，但没有做字段级 invalidation。
- 没有新增金额/排序索引。当前查询规模下搜索没有瓶颈，且任何数据库结构改动都会扩大备份/迁移兼容面的验证成本，故没有为“看起来更快”去改 schema。

## 3. 代码层面改了什么

- `Data/DatabaseManager.swift`：新增 `async throws` 的可发送结果 read 重载（GRDB 在串行数据库队列执行、支持取消）；队列替换采用加锁存储，恢复时不会出现半更新引用。
- `Data/TransactionRepository.swift`：异步搜索/明细/日期范围 API；`allDetails` 直接取交易并保留原排序；标签查询分批；同步 API 保持兼容。
- `Data/AnalyticsRepository.swift`：异步统计快照、轻量 `totals` SQL；统计算法不变，仍使用 `statisticalBaseMinor` 的换算/未换算语义。
- `Domain/TimeGrouping.swift`、`Domain/DateOnly.swift`：分组改为按唯一桶计算，严格日期快路径；输出结构/排序/ID/标题未变。
- `Features/Home/LedgerHomeView.swift`：缓存汇总与分组；递归 `LedgerFlowRows` 渲染；异步加载；分类/收支筛选变更不重复查库；删除/编辑/滑动行为保持。
- `Features/Search/SearchView.swift`：异步首页搜索与翻页；只在纯关键词输入时防抖；取消过期请求并校验筛选条件快照；无限滚动的去重逻辑保留。
- `Features/Analytics/AnalyticsView.swift`：基础/桶/明细三类缓存键、异步任务、手工刷新清空缓存；趋势纵轴按基准货币格式化。
- `Features/Manage/ManageHomeView.swift`：概览计数和总额后台查询；聚合结果一次性写回，避免 UI 闪 0。
- `Features/Data/DataManagementView.swift`、`RestoreConfirmSheet.swift`：JSON 导出、文件解码、完整替换恢复离主线程；忙碌提示与防重入。
- `Services/CategoryIconStore.swift`：有界图标缓存及写入/删除失效。
- `Resources/Localizable.xcstrings` + `LocalizationFallback.json`：新增两条英文对应文案（正在生成备份… / 正在读取备份…）。
- 未修改 `Migrations.swift`、数据库 schema 或备份格式；`Migrations.currentSchemaVersion` 仍为 7。

## 4. 性能对比（同机、同模拟器、同 debug 配置、同夹具）

### 4.1 Repository / 纯计算

正数为变慢；负数表示修改后更快。数据来自同一测试的两次完整运行。搜索与保存的小数值存在模拟器噪声，未把小于测试噪声的差异当作改善。

| 指标（10,000 行） | 修改前 P95 | 修改后 P95 | 变化 | 判断 |
| --- | ---: | ---: | ---: | --- |
| 搜索（4 类筛选，80 次查询） | 2.25 ms | 2.49 ms | +10.7% | 无有意义差异；仍在毫秒级，查询逻辑未改 |
| 统计快照（周/月，40 次查询） | 56.93 ms | 43.83 ms | −23.0% | 改善 |
| 全量明细 + 按日分组（20 次） | 167.87 ms | 131.15 ms | −21.9% | 改善 |
| 仅按日分组（20 次） | 80.26 ms | 51.60 ms | −35.7% | 改善 |
| 保存一笔 | 0.43 ms | 0.41 ms | −4.7% | 基本不变 |
| 编辑一笔 | 0.50 ms | 0.51 ms | +2.0% | 基本不变 |
| 生成完整 JSON 备份（makeBackup + encode） | 95.47 ms | 89.82 ms | −5.9% | 小幅变化，主要在后台执行；不强调该百分比 |
| 校验 JSON 备份 | 92.19 ms | 50.58 ms | −45.1% | 改善（日期快路径等） |

官方修改前基线来自 `.build/baseline/` 下的测试日志和结果包（构建产物不入库）。修改后为同一夹具的最终运行；多次运行之间搜索为 2.20–2.49ms、统计 41.24–43.83ms、分组 51.60–54.14ms，说明模拟器噪声存在，但统计/分组/校验的改善幅度稳定超出噪声。

### 4.2 UI / App 级（10,000 笔）

| 指标 | 修改前 | 修改后 | 变化 | 判断 |
| --- | ---: | ---: | ---: | --- |
| 终止进程启动到首帧可响应（XCTApplicationLaunchMetric，5 次均值） | 1.526 s | 1.438 s | −5.8% | 小幅改善；基线波动较大，按方向性结果看 |
| 终止进程启动到首屏有数据（5 次均值，含 XCTest 驱动开销） | 6.137 s | 5.555 s | −9.5% | 改善且重复运行稳定；不是设备上的绝对秒数 |
| 后台回前台热恢复（5 次均值，含测试驱动） | 3.183 s | 3.395 s | +6.7% | 未取得改善；恢复路径未被本轮修改，视为测试环境波动 |
| 搜索快速筛选（收入→支出→全部，3 轮均值） | 4.577 s | 4.759 s | +4.0% | UI 自动化轮询不敏感，不能据此声称提升；代码去掉了 180ms 固定等待 |
| 一次快速上滑的拖拽/减速时长 | 2.578 s | 2.584 s | +0.2% | 手势时长本身不是性能好坏；未取得帧率/卡顿计数 |
| 滚动结束前峰值物理内存（3 次均值） | 142.6 MiB | 102.8 MiB | −27.9% | 改善；递归分组列表去掉了扁平行数组；独立重复运行也为约 103.7 MiB |
| 滚动结束前绝对物理内存（3 次均值） | 131.6 MiB | 102.8 MiB | −21.9% | 改善；独立重复运行也为约 103.7 MiB |
| 滚动期间 CPU 时间（3 次均值） | 0.406 s | 0.399 s | −1.7% | 未观察到稳定改善；重复运行在 0.364–0.418 s 间波动，不作改善声明 |
| 滚动期间执行 CPU 指令数 | 2,089,510 kI | 2,074,239 kI | −0.7% | 基本不变 |

**没有测量就不声称：** 本轮没有在真实 iPhone 上用 Instruments 收集 `App Launch`、Hitches、Allocations/Leaks、Power Profiler 数据，也没有得到 XCTest 的 FPS/离屏帧计数。因此不能声称帧率、电池或真实设备启动达到某个绝对值，也不能声称滚动期间 CPU 获得稳定改善；可以确认的是同一模拟器测试下的相对前后启动/首屏时间与滚动内存下降。

## 5. 自动化测试与回归

- **单元测试：105 项全部通过。** 覆盖原有的核心业务、迁移、备份/恢复、多币种/汇率快照、搜索分页/筛选、分类/标签管理、自动备份/应用锁、旧格式导入兼容等；新增 5 项在 `PersonalLedgerTests/PerformanceReliabilityTests.swift`：
  1. 异步搜索/明细/范围/统计/总额与同步 API 结果一致（含未换算行）；
  2. 轻量汇总与完整统计快照在已换算 + 未换算混合数据下完全一致；
  3. 大结果集跨标签分批边界时每条关联都保留，顺序正确；
  4. 预排序分组的输出与通用分组完全一致；
  5. 分类图标缓存复用已解码对象，覆盖/删除会正确失效。
- **UI 测试：42 项全部通过（37 项原有功能流程 + 5 项性能流程；最终完整运行 1108.441s，0 失败）。** 功能流程涵盖核心记账、搜索/筛选、分类/标签管理、统计、多币种、语言切换、自动备份、应用锁、自定义导出/恢复预览、导航和空状态。
- **性能回归：** 原有 `PerformanceTests` 保留搜索/统计/全量明细阈值，新增纯分组、保存、编辑、完整备份生成、JSON 校验的 P95 阈值；新增 `PersonalLedgerPerformanceUITests`（启动、首屏、热恢复、快速搜索、滚动内存/CPU）。这些测试使用隔离的 UI 测试数据库，`-seedPerformance YES` 仅在 DEBUG 编译，生产构建不包含测试夹具。
- **数据完整性：** 原有 schema 6→7 迁移测试、备份 encode/decode/validate、完整替换恢复原子性、自定义图标、自定义空收藏、范围备份/合并恢复测试全部继续通过；没有改动迁移顺序或备份字段。
- **构建/静态分析：** Release 模拟器构建成功；Debug 测试构建成功；`xcodebuild analyze` 成功。仅剩 `Domain/CurrencyModels.swift` 的 `currencyString` 回退函数中 2 条既有的未使用变量警告（该回退通常由 `NumberFormatter` 成功路径绕过），作为低优先级保留，不属于本轮改动。
- **构建：** Debug 测试构建与 Release 模拟器构建结果见仓库构建日志；本轮无新增编译错误。已有测试代码里的 Swift 6 隔离警告属于既有测试代码，未在本次范围改动。

## 6. 仍然存在的问题与建议

### 需要真实设备 / 后续验证

1. **真机启动、首屏、滚动与 CPU/电池：** 用真实 iPhone + Instruments 重跑相同场景，重点看 `App Launch`、Hitchess、Allocations/Leaks、Time Profiler、Power Profiler。模拟器不能代表设备表现。
2. **真实大账本：** 当前最大测量是 10,000 行。若长期数据达到数万行，验证首页多年份分组的峰值内存、搜索关键词扫描和备份 JSON 大小。
3. **App Store / 真机交易：** StoreKit 真实沙盒购买、不同 storefront/币种、恢复购买、App Store Connect 元数据和隐私清单仍需人工真机验收；仓库现有 StoreKit Testing 测试不是 App Store 审核的证据。
4. **真实设备 UI 自动化：** 之前记录的 Xcode 测试 runner 握手问题仍需在目标设备上确认；模拟器 UI 测试通过不等于实体设备自动化一定通过。

### 低优先级 / 架构债

- 首页没有数据库级分页，范围非常大时仍全量取回；如观察到真实峰值内存问题，优先做按分组/时间窗口分页，而不是继续加缓存。
- 关键词搜索仍是全表 `INSTR`；若达到十万行再评估 FTS5（需要独立 schema/备份兼容方案）。
- 全局 `dataVersion` 仍会导致所有存活页面刷新；进一步可做按域 invalidation，但复杂度高于本轮收益。
- 写入仍在主线程（10,000 行下保存 0.41ms、编辑 0.51ms，不是瓶颈）；只有备份/恢复这类大 I/O 已移出。
- 大量 SwiftUI 视图文件仍偏大，可继续按现有“连贯子视图”原则拆分，但本次没有为了风格而重构。

## 7. 最终结论

- **是否可进入长期自用测试：可以。** 模拟器验证未发现 P0 数据安全问题；P1 已处理；105 项单元测试和 42 项 UI 测试全部通过；原有备份、恢复、迁移与多币种回归保持通过。
- **是否具备进一步准备 App Store 发布的条件：部分具备。** 功能、数据安全和自动化回归已经达到可继续准备的水平；但真机性能/能效、真实 StoreKit、设备 UI 自动化、签名与商店资料仍未完成，因此不能把“通过模拟器测试”当作“可直接上架”。
- **是否还有必须解决的问题：** 没有发现必须在长期自用前修复的 P0；App Store 之前必须在真实设备上验证性能与交易，并处理真机测试 runner/签名等发布工程项。

## 8. 复现命令（示例）

```bash
# 替换为你的 booted simulator id
DEST='platform=iOS Simulator,id=2FBD4795-406B-49FB-9584-7400A288C117'

xcodebuild test -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination "$DEST" -derivedDataPath .build/DerivedData \
  -only-testing:PersonalLedgerTests CODE_SIGNING_ALLOWED=NO

xcodebuild test -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination "$DEST" -derivedDataPath .build/DerivedData \
  -only-testing:PersonalLedgerUITests/PersonalLedgerPerformanceUITests \
  CODE_SIGNING_ALLOWED=NO

xcodebuild test -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination "$DEST" -derivedDataPath .build/DerivedData \
  -only-testing:PersonalLedgerUITests/PersonalLedgerUITests \
  CODE_SIGNING_ALLOWED=NO
```

所有性能测量、测试结果汇总和本地 `.xcresult` 在 `.build/baseline`、`.build/after`（不纳入 Git）。正式性能数据请以本报告的表格为准。
