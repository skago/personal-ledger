# P2 数据安全与可携带闭环 — 1.8.7 (Build 20) 交付报告

> 状态：**P2.1–P2.4 已完成并本地验证，等待负责人独立审核。** 本轮停止在 P2，未开始 P3；未推送、未提交 App Store、未改历史 tag，数据库 schema 仍为 **v7**（无迁移）。
> 工程基线：P1 完成后的 `58b6e85`。本轮版本 **1.8.7 (20)**。所有测试使用隔离模拟器 / 临时文件，不使用真实账本，也未覆盖真机 App。

## 0. 交付清单与阶段状态

| 阶段 | 状态 | 用户结果 |
| --- | --- | --- |
| P2.1 安全副本与可操作回滚 | ✅ | 「我的 → 数据管理 → 安全副本」可列出、查看详情、导出、选定恢复、主动删除；损坏文件逐条隔离；恢复或导入前再次保护当前账本 |
| P2.2 CSV 导出与多币种 | ✅ | 免费入口「导出全部账单为 CSV」；修复旧 `Money.decimalString` 固定两位小数 bug；包含币种 / 基准金额 / 汇率快照等字段 |
| P2.3 CSV 导入 | ✅ | 选择文件 → 映射 → 预览 / 异常 / 重复检查 → 确认 → 自动安全副本 → 单事务写入 → 结果与回滚入口；支持本 App CSV 回导与标准第三方 CSV |
| P2.4 应用内备份提醒 | ✅ | 仅数据管理页内联提醒；7 / 30 / 90 天或关闭，默认 30 天；7 天后可稍后提醒；不请求通知权限、不发推送、不弹窗 |
| P3 | 未开始 | 不在本轮范围 |

本地提交见文末「本地提交」；完整测试日志在 `.build/verify-v187-*.log`。

## 1. P2.1 安全副本与回滚

### 存在位置与识别

- 目录：App 沙盒 `Application Support/.../SafetyBackups/`，与既有历史安全副本兼容。
- 只枚举文件名前缀 `PersonalLedger_PreRestore_` 且后缀 `.json` 的文件；其他文件不会被列出、导出或删除。
- 每次创建的 `writeSafetyBackup` 在时间戳后加 8 位 UUID 后缀（例如 `PersonalLedger_PreRestore_20261220-221234_1A2B3C4D.json`），同秒多次调用也不会撞名覆盖；写文件仍用 `.atomic`。
- 新文件内容包括全量 `LedgerBackup`：账单、分类、标签、设置、货币汇率、图标、模板等；与 JSON 完整备份相同，不是 CSV。
- `SafetyBackupStore.list` 对每个文件独立 Decode / Validate。损坏或不兼容文件只出现为 `.unreadable`，有文件名、时间、大小和可读错误说明；不会让整个列表失败。摘要只展示 `backup.counts` 与交易日期 min / max，不写入原账本。

### 管理 UI

- **列表**：每项显示创建时间、账单数、日期范围、文件大小、文件名；损坏文件显示警告与“无法读取此安全副本：原因”。顶部明确“安全副本只保存在本机；删除 App 可能一并删除；不能替代独立备份”。
- **详情**：查看创建时间、文件大小、账单数、日期范围、分类 / 标签数量、基准货币、schema / app 版本；损坏时有专门说明，恢复按钮禁用。仍可导出原始文件供排查。
- **导出**：用系统 file exporter 导出原始安全副本（`JSONBackupDocument`，`.json`）；成功后才记录为一次导出的独立完整备份。取消或失败不记录。
- **选定恢复**：读取并完整校验后才显示既有 `RestoreConfirmSheet`；确认后调用同一 `BackupService.restore`。它先为**当时的当前账本**写新的安全副本，再在临时库校验并原子替换。校验失败不改当前账本；恢复完成页仍显示新安全副本文件名。
- **删除**：只在详情（及列表滑动）出现，二次确认文案明确“只删除这一份、不修改当前账本、删除后不可恢复”。删除服务会把 URL 限制在安全副本目录且校验前缀 / 后缀，不会删除其他文件。没有自动删除、没有后台 prune。
- **进入路径**：我的 → 数据管理 → 恢复前安全副本 → 安全副本列表 → 详情。恢复结果和导入结果均显示文件名 / “查看安全副本 / 回滚…”入口。

### 递归、并发与失败边界

- 回滚一份安全副本时，`BackupService.restore` 只额外创建**一份**恢复前安全副本，然后结束；不会再次调用“回滚流程”。测试确认一次回滚后列表为 2 份（旧选定副本 + 新恢复前副本），不会递归增长。
- `LocalDataOperationGate`（`Domain/LocalDataOperationGate.swift`）以进程级 `NSLock` 串行化完整恢复、范围合并和 CSV 事务导入；UI 的 `isRestoring` / `isWorking` 另有按钮禁用与交互 dismiss 禁用。
- 并发导入同一份 CSV 测试：一个成功、一个因确定重复 / 唯一键失败并回滚，最后仍只有 1 份数据与 1 条导入批次。
- 并发两次完整恢复测试：串行完成，账本仍为 1 份有效数据，后续备份可校验。
- 安全副本写失败测试：把 `SafetyBackups` 目录替换为不可建目录的文件后再恢复，恢复在写当前数据之前抛错，当前 2 笔账单保持 2 笔；没有继续做破坏性替换。
- 损坏数据测试：`BackupService.restore` 在写安全副本 / 替换之前校验失败，账单数不变，安全副本数量也不增加。

### 长期增长与清理策略

- 本轮**没有自动删除任何已有历史安全副本**（符合“未经批准不得自动删除”）。用户可逐份查看大小并主动删除。
- 风险：每次恢复、每次导入、每次选择性合并都追加一份完整快照；长期频繁操作会线性增加磁盘占用，且安全副本在沙盒内，卸载 App 会一并删除。
- 建议（未实施，需负责人批准）：默认保留全部并由用户手动清理；若未来做自动保留，建议“只自动清理本 App 前缀文件、保留最近 N 份（如 20）、清理前显示预计释放空间并允许撤销 / 关闭”，不做静默删除或后台静默 prune。用户应把关键完整备份另存 iCloud Drive / Mac。
- 尚未测量无限数量的安全副本列表成本；`list` 为每个文件完整解码校验（后台 Task），文件很多 / 很大时会线性变慢。本轮没有自动清理或数量上限。

## 2. P2.2 CSV 导出格式

### 列（顺序固定，中文表头）

`记录ID, 日期, 收支类型, 原始金额, 原始币种, 基准币种, 基准金额, 汇率, 换算状态, 一级分类, 二级分类, 标签, 商户, 备注, 来源记录ID`

| 字段 | 规则 |
| --- | --- |
| 记录ID | 交易 `id`；再次导入本 App CSV 时用于确定重复 / 保留身份，避免同一文件回导复制 |
| 日期 | `YYYY-MM-DD`，无地区歧义 |
| 收支类型 | 本地化 `收入` / `支出`（英文环境为 Income / Expense），导入同时接受中英文与常见别名 |
| 原始金额 | `amountMinor` 按原始币种实际小数位精确输出；例：CNY 100.00 / USD 100.00 / JPY 1500 / KRW 10000 / KWD 1.234；无浮点运算 |
| 原始币种 | ISO 4217 大写代码 |
| 基准币种 | schema v7 保存的基准币种（等于当前账本基准才可导入） |
| 基准金额 | 已换算时按基准币种小数位输出；未换算时为空白，**不会用当前汇率补算** |
| 汇率 | schema v7 历史 `exchangeRate` 快照（如存在）；未换算时留空 |
| 换算状态 | `converted` / `unconverted` |
| 一级 / 二级分类 | 取真实父级 / 子级名；一级交易二级为空 |
| 标签 | 普通名称以 `、` 连接；单个标签含分隔符、换行或以 `[` 开头时改用 JSON 字符串数组，导入两种都识别 |
| 商户 / 备注 | 原始文本按 CSV 引号规则编码；保留逗号、双引号、换行、中 / 英 / 繁中 / Emoji |
| 来源记录ID | 来源 `sourceRecordId`（如存在）；与 `记录ID` 分开，不混淆 |

### 格式与兼容矩阵

- UTF-8 + BOM (`EF BB BF`)、CRLF 行结束；RFC 4180 风格引用、双引号双写。导入支持 UTF-8 BOM / UTF-16 BOM / GB18030，`,` 与 TSV `\t`。
- 金额只用小数点、不用本地化小数逗号；日期明确 `YYYY-MM-DD`；币种大写 ISO 代码；空白字段代表无值。文件头使用中文稳定名，不随界面语言变。
- **公式注入防护**：文本字段（各种名称、商户、备注、分类 / 标签等）若以 `= + - @`（可带前导空格）或以 Tab / CR / LF 开头，导出时前置一个 `'`。原本以 `'` 开头的文本再前置一个 `'` 以保持可逆。导入只对已知的防护形态逆转（去掉一个前缀）；因此导出→导入可还原原文本，包括原本就是公式的备注 `=1+1`、`=HYPERLINK("x")`。没有把数值字段当文本加前缀。
- **不是完整备份的明确区分**：CSV 用于整理 / 迁移；JSON / `.plbackup` 才包含设置、常用配置、分类图标、导入批次、模板、安全副本设置等完整账本。两者在数据管理页和 CSV 提示中明确写出。
- 不导出设备标识、广告标识、账号、文件路径、网络信息或任何非账本内部字段。

| 目标 | 结论 | 证据 / 边界 |
| --- | --- | --- |
| 本 App 导出→本 App 导入 | ✅ 已验证（含 3 个外币、人民币收入、特殊字符、公式、JSON 标签） | `CSVMultiCurrencyTests`：4 笔回导后逐项比较；第二次回导 4 笔全部确定重复、总账单数不变 |
| Excel（Windows / Mac / 365） | 格式按 Excel 常用导出约定设计：UTF-8 BOM、CRLF、RFC 4180、`'` 公式前缀；**本轮未在真实 Excel 中打开验收** | 未安装 Excel / 未做手工验收；不能把它写成已验证 |
| Apple Numbers | 同上，UTF-8 / 标准 CSV；**未在 Numbers 实际打开验收** | 格式层预期兼容，未做应用实测 |
| LibreOffice / 其他 CSV 读取器 | 标准 CSV + BOM；**未实测** | 兼容矩阵不声称已验证 |
| Excel/Numbers 再保存后回导 | 取决于外部软件保留引号、小数位、日期和 `'` 前缀；**未验证** | JPY/KRW/KWD 等零位 / 三位小数可能被表格软件按显示格式改写；导入会明确报警，不猜测 |
| 旧 8 列 CSV（无币种列） | ✅ 支持；必须由用户显式确认默认币种 | 缺少币种列时映射页展示 Picker 与“我确认…”Toggle，未确认不会分析 / 导入 |

### 多币种正确性

- 原始金额读取真实币种小数位：`Money.decimalString(minor, fractionDigits: CurrencyCatalog.fractionDigits(for: code))`；`amountMinor` 始终原始币种金额。
- 基准金额只在 `statisticalBaseMinor != nil` 时输出；未换算外币（如 JPY 1500）不留 base amount、不改用今天的汇率、不计入基准合计。
- 回导时：
  - 同币种（原币 == 当前基准）基准金额必须等于原金额，汇率只能为 1；
  - 有基准金额 + 汇率时用 `CurrencyMath.convert` 校验两者一致，不一致该行报错；
  - 只有汇率时用 Decimal 换算得到基准金额；
  - 只有基准金额时接受并保存快照（不补造汇率）；
  - 外币没有基准金额 / 汇率且未标 converted 时保留为显式 `unconverted`；若 `换算状态` 标为已换算但缺汇率与基准金额则报错。
  - 文件基准币种与当前账本不一致时逐行报错，不混算。
- 精度测试覆盖用户点名的 CNY 100.00 / USD 100.00 / JPY 1500 / KRW 10000 / KWD 1.234，另外测试 USD 基准 720.00、JPY 75.00、KRW 50.00、KWD 12.34 等快照输出；`exchangeRate` 保存值原样传递（不取当前汇率）。

## 3. P2.3 CSV 导入

### 流程与 UI

1. 数据管理 → 导入 CSV 账单 → 系统文件选择（CSV / TSV / XLSX；XLSX 是保留既有能力，不新增专属适配器）。
2. `TabularFile.load` / 解析在后台 Task，界面显示“正在读取导入文件…”。
3. **字段映射**：日期、类型、原始金额必填；可映射币种、基准币种、基准金额、汇率、换算状态、一级 / 二级分类、商户、备注、标签、记录 ID、来源记录 ID。自动按中文 / 英文表头猜测，可修改；同一列不得重复映射。
4. **缺币种列**：必须选择默认币种并打开“我确认：没有币种列，以上记录都按这个币种导入” Toggle；未确认时“下一步”会提示，不静默猜。映射列存在但单元格为空时该行报错，不回退默认币种。
5. **预览**：总记录 / 有效 / 异常 / 确定重复 / 疑似重复 / 未换算；异常逐条显示行号、类型、原因、原值；有效行显示日期、类型、原币金额、币种、基准金额、分类路径、标签、商户、备注。
6. **确认前限制提示**：明确列出 CSV 会迁移与不会迁移的内容（不携带创建 / 更新时间、汇率来源与记录时间、历史导入批次、颜色 / 图标 / 排序、常用配置、设置、自动备份设置、范围备份与安全副本），不会伪装为无损完整备份。
7. 点击“确认并导入”：第一次生成当前账本安全副本；再在一个 SQLite 事务中创建批次、新的分类 / 标签、交易与标签关联；任何一步失败整批回滚（新分类 / 标签 / 批次一起回滚）。成功后 `app.dataDidChange()` 刷新所有页面，结果页显示成功、确定 / 疑似跳过、异常、新分类与标签数量、安全副本文件名与“查看安全副本 / 回滚…”入口。
8. 取消：在预览/映射阶段“取消”或返回不会写业务数据（`analyze` 只读）。确认后没有中途取消按钮；事务失败整体回滚。确认按钮和 `isWorking` 防重复点击。
9. 大文件：文件读取、CSV parse、分析、分类重算、写入都在 `Task.detached`；主 actor 只更新状态。50k 行心跳测试见性能节。

### 校验与错误（示例）

- 日期格式 / 类型无法识别、类型不支持（转账等）、金额为空 / 非正 / 超过币种小数位、原始币种为空 / 非 ISO、基准币种为空 / 不一致、基准金额缺失币种 / 无法解析、汇率无效、换算状态矛盾、换算结果与基准金额不一致、记录 ID 过长等。
- 异常有**具体行号**（数据行号从 1 开始，不含表头）、kind、message 和原值。异常行不写入；必须勾选“确认排除 N 条异常记录并继续”才能执行。
- 严禁猜测：未提供币种列必须确认；币种列空值报错；基准金额依赖基准币种；提供基准金额但没有基准币种时该行报“缺少基准币种”；外币没有汇率时保持未换算。
- 分类匹配沿用既有逻辑：同名有效分类 / 二级路径自动匹配；无法匹配 / 同名冲突显示在 prompts，用户可自动、将新建、使用系统“待分类”或选现有分类。新分类默认颜色 / 图标，不携带旧图标。

### 重复检查语义（P2 修正）

| 级别 | 判据 | 默认行为 | 是否可导入 |
| --- | --- | --- | --- |
| 确定重复 | 相同记录 ID（与现有交易 ID 或同文件其他行）或相同来源记录 ID | **自动跳过** | 不作为正式导入路径；`analyze` 显示计数 |
| 疑似重复 | 仅日期、类型、原金额、币种、分类路径、商户、备注相同（历史或同文件） | **默认不跳过** | 用户可打开“也跳过疑似重复记录（默认关闭）”；关闭时全部照常导入 |
| 无匹配 | 无身份 / 内容匹配 | 导入 | — |

- 关键修正：相同金额 / 日期 / 分类但**币种不同**不再算同一指纹；即便全部内容相同也只是疑似，**不能仅凭这些字段判成同一笔**，不自动删掉真实多笔交易。
- 用 `记录ID` 保留交易身份：本 App CSV 回导时新交易沿用原 `id`（发生冲突由确定重复跳过）；其他 CSV 有 `记录ID` 时也保留；没有则随机 UUID。`来源记录ID` 另存 `sourceRecordId`。
- 第二次导入同一本 App CSV（测试 4 笔）全部为确定重复，`importableCount == 0`，执行会报“没有可导入的账单”，账单数保持 4。
- 旧 `ImportTests` 检查重复：新语义下 same-source 重复为确定重复，Fingerprint-only 为疑似并测试“不跳过时 2 笔全部导入、打开跳过则 1 条导入且第 2 次总览仍 2 笔”。

### 回导一致性（非“只跑通测试”）

本轮 `testExportThenImportRoundTripsCurrenciesTextTagsAndFormulaProtection` 对 4 笔独立模拟数据逐项核对：

- 回导前 / 后：交易数 4；有效 4；异常 0；未换算 1；所有 4 个 `记录ID` 保留。
- 逐币种原始金额与收支方向：USD 100.00（支出，base 720.00，rate 7.2，converted）；JPY 1500（支出，unconverted，base nil）；KWD 1.234（支出，base 12.34，rate 10）；CNY 5000.00（收入，base 5000.00）。同币种收入方向、分类、标签、商户、备注、日期都比对。
- 特殊文本：中 / 英 / 繁中 / Emoji、逗号、双引号、换行、空备注；商户为 `=HYPERLINK(...)` 与备注 `=1+1` 导出被加 `'` 后，回导还原为原文本；标签 `家庭` 与 `逗号,标签`（JSON 数组编码）还原。
- 首次导入后目标账本 4 条，第二次再导入同一 CSV：`valid=4, certain=4, possible=0`，可导入 0；总账单仍 4。
- 基准汇总（首轮多币种专业测试）：CNY 100.00 → base 100.00；USD 100.00 → 720.00；JPY 1500 → 75.00；KRW 10000 → 50.00；KWD 1.234 → 12.34。未换算单独测试 base 空、rate 空。
- **不能声称“CSV 无损”**：CSV 不包含的字段如上；`createdAt / updatedAt` 会变为导入时刻；`rateSource / rateRecordedAt`、分类 / 标签颜色与图标、排序、模板、常用配置、设置、导入批次历史、范围 / 自动备份设置等不迁移。分类 / 标签若在目标账本不存在会新建（默认样式）。完整恢复和这些细节必须使用 JSON / `.plbackup`。

## 4. P2.4 应用内备份提醒

- 仅存在于 **我的 → 数据管理** 的 `BackupReminderSection`；不触发系统通知、不请求权限、不弹窗、不阻断保存、不出现于开屏。
- **周期**：`backupReminderDays` 既有 schema v7 字段，默认 **30 天**；设置 `关闭 / 7 天 / 30 天 / 90 天`。改周期调用 `AppModel.updateBackupReminderDays`，只更新该项，不算数据变更、不触发自动备份、清除旧 snooze。设置沿用既有备份，不新增迁移。
- **due 规则**：只有 `transactionCount > 0` 且周期 > 0，且当前时间距“锚点”达到周期时提醒。锚点 = 最后一次确认成功的独立完整备份；没有独立备份时为**最早一笔真实交易的日期**（所以新账本第一天不提醒，不是永远不提醒，也不是一有账就立刻催）。周期关闭 / 尚未有交易 / 在 snooze 中不提醒。
- **只认有效独立完整备份**：调用 `recordIndependentBackup` 的只有
  - 数据管理·手动导出完整 JSON 的 fileExporter **success**（`.manualFullJSONExport`）；
  - 自动备份写入用户选择的外部文件夹成功后（`.externalFolderSnapshot`）；
  - 安全副本详情中导出到外部文件成功（`.safetyBackupExport`）。
  本机自动备份的 `.local` 沙盒快照**不调用**；CSV、范围备份、内部安全副本、失败 / 取消的导出不调用。自动备份 local 成功后即便产生新文件也不更新锚点。
- **iCloud 语义**：写入用户选择的 iCloud Drive / 第三方文件夹只算“完整快照写入所选文件夹”，界面文案不声称已验证云端同步成功; `IndependentBackupKind.label` 是“写入所选文件夹的完整快照”。
- **稍后提醒**：7 天后再提醒（`BackupReminderController.defaultSnoozeDays = 7`），状态存本机 UserDefaults；`snooze` 与最后一次独立备份**分开存**，不会把 snooze 当作独立备份，`lastIndependentBackupAt` 仍为空。
- **持久化**：最后成功独立备份（时间、类型）与 snooze 存用户 UserDefaults，不上传、不进备份。`recordIndependentBackup` 后清除 snooze。
- **防重复打扰**：提醒不是每次启动弹窗；只在用户进入数据管理时以内联卡片出现，点“稍后提醒”后 7 天不再显示。状态区显示上次独立备份时间、类型；未备份显示“尚未独立完整备份”。
- **入口**：提醒卡片有“导出完整备份…”直接唤起完整 JSON 的 file exporter；稍后提醒按钮；周期 Picker。没有通知权限 / 远程 Push / 后台任务。
- **状态重置**：`resetAfterDataRestore()` 会清空 record 与 snooze（保留 API；本轮 RestoreConfirmSheet 没有强行自动调用，普通设置更新不误清锚点）。
- 测试：`BackupReminderTests` 5 项覆盖 7/30/90/关闭、最早交易锚点、snooze 不通改锚点、记录 / 旧 snooze 清、持久化、恢复后重置；`AutoBackupV14Tests` 依次证实 local 不回调 / folder 回调、失效 bookmark 的 folder 写入失败不回调 / 不记录；`CSVMultiCurrencyTests` 记录导出完整 CSV / 安全副本不混同为独立完整备份。

## 5. 关键实现位置

- `PersonalLedger/Domain/LocalDataOperationGate.swift` — 进程级串行门。
- `PersonalLedger/Services/SafetyBackupStore.swift` — 列表摘要、损坏隔离、只读数据、限定删除。
- `PersonalLedger/Features/Data/SafetyBackupViews.swift` — 列表 / 详情 / 导出 / 恢复 / 删除。
- `PersonalLedger/Services/CSVExportService.swift` — 新 15 列、精确币种小数、标签编码。
- `PersonalLedger/Services/TabularFile.swift` — 可逆的表格公式防护。
- `PersonalLedger/Services/ImportService.swift` / `ImportModels.swift` — v7 币种解析、默认币种、异常行号、确定 / 疑似重复、记录 ID、导入前安全副本、事务执行、导入报告。
- `PersonalLedger/Features/Data/ImportFlowView.swift` — 默认币种确认、15 字段映射、预览计数、可疑重复默认不跳过、限制提示、异步分析、回滚入口。
- `PersonalLedger/Services/BackupReminderController.swift` + `Features/Data/BackupReminderView.swift` — 提醒状态机 / 内嵌 UI。
- `PersonalLedger/Services/BackupService.swift` / `BackupMergeService.swift` / `AutoBackupController.swift` — 串行门、唯一安全副本名、外部备份回调。
- `PersonalLedger/Features/Data/DataManagementView.swift` — 提醒 / 安全副本 / CSV 入口、导出器、导入文件读取与回滚入口。
- `PersonalLedger/Resources/Localizable.xcstrings` + `LocalizationFallback.json` — 新增 63 个可见文案都有英文。

## 6. 测试与全量回归

| 套件 | 结果 | 日志 |
| --- | --- | --- |
| Unit（全部，含 P2 新测） | **139 项通过，0 失败**（115 项既有 + 24 项 P2 新增） | `.build/verify-v187-unit.log` |
| UI（全部，含新增 P2 安全副本测试与截屏） | **49 项通过，0 失败**（44 项功能 + 5 项性能） | `.build/verify-v187-ui.log` / `.build/verify-v187-ui.xcresult` |
| P2 性能 / 心跳基准 | 2 项通过（在全量 unit 中，独立子集亦可运行） | `.build/verify-v187-unit.log` / `.build/verify-v187-performance.log` |
| P1 已有 P0/P1 回归 | 全部随全量 unit/UI 重跑 | 同上 |

P2 新增测试族：`CSVMultiCurrencyTests`（9）、`P2SafetyBackupTests`（7）、`BackupReminderTests`（5）、`P2PerformanceAuditTests`（2）；`AutoBackupV14Tests` 新增 1 项。原 `ImportTests` 改为文件型隔离库并覆盖新重复语义 / 先安全副本。全量结果见上表及 `.build/verify-v187-*.log`；UI 首轮 49/49 通过后，最终源码（补充限制说明、异步状态文案本地化与截图 attach）又重新全量 UI 验证，结果见最终日志。

### 覆盖点清单

- 安全副本创建 / 浏览 / 导出（UI 入口 + 单元 store）/ 选定回滚 / 损坏隔离 / 删除 / 不误删 / 不递归 / 安全副本写失败不恢复 / 并发恢复不损坏。
- CSV 导出回导；CNY/USD/JPY/KRW/KWD 精度；汇率快照；未换算；中文 / English / 繁體 / Emoji / 逗号 / 引号 / 换行 / 空字段；备注 / 商户公式危险文本可逆；非法格式金额；默认币种确认；币种 / 基准不一致；缺基准币种；标签 JSON 分隔符。
- 重复：确定重复自动跳过；疑似默认不跳过；合法同内容多笔导入；同文件重复导入；记录 ID 保留；来源 ID 重分析。
- 导入取消（预览只读）、异常排除确认、失败事务整体回滚、新批次 / 分类 / 标签一起回滚、并发导入不双写。
- 提醒周期 7/30/90 / 关闭；最早交易锚点；snooze；local 快照不算；folder 成功才回调；folder 访问失败不算；record 持久化。
- 原 115 项既有单元 + 48 项既有 UI 全量回归。

## 7. 性能与可靠性记录（模拟器隔离数据）

环境：iPhone 17 模拟器 iOS 26.2，Debug 测试进程（XCTest host），CLI `xcodebuild test`，数据全为隔离生成的模拟数据。RSS 是测试进程 `getrusage(RUSAGE_SELF).ru_maxrss` 峰值（包含 XCTest / 测试进程，非 App-only Instruments profile），只作量级参考；不是真机指标。

| 账单数 | 生成 | CSV 导出 | CSV 大小 | 解析 + 分析 | 导入事务 | 测试进程 maxRSS |
| ---: | ---: | ---: | ---: | ---: | --- | ---: |
| 0 | 0 s | 0.001 s | 0.00 MiB | —（只有表头，不导入） | — | 295.8 MiB（进程基线） |
| 100 | 0.007 s | 0.004 s | 0.01 MiB | 0.008 s | 0.023 s | 298.7 MiB |
| 10,000 | 0.398 s | 0.337 s | 1.01 MiB | 0.484 s | 0.935 s | 353.3 MiB |
| 50,000 | 1.936 s | 1.658 s | 5.15 MiB | 2.343 s | 4.609 s | 532.8 MiB |

- 主 actor 心跳：在模拟视图 `Task.detached` 模式下，50,000 行解析 + 分析 + 单事务导入共 **6.852 s**，10ms 心跳的最大间隔 **12.1 ms**；无主线程同步阻塞。`ImportFlowView` 已改为异步分析 / 重新分析；数据管理导出、读取导入文件、安全副本列举都用后台 Task。无 UI 卡顿实测 Instruments 数据。
- 50,000 行数据集：约 10% 外币（USD / JPY / KWD）、收入 / 支出混合、多级分类、部分多标签、大量中文备注、每 10 行含逗号 / 引号 / 换行的备注、每 1000 行长文本；导出→导入后按 `type + currency + status` 的计数、原始金额和、基准金额和完全一致，无行丢失。
- 导入前安全副本创建在 50k 导入事务内发生在导入前；其自身大小 / 耗时包含在导入总耗时中。
- 事务 / 失败回滚：`ImportTests` 用注入的重复分类使事务失败，批次 / 新分类 / 新标签 / 账单均为 0。损坏备份在加载阶段失败不改账本。
- 未验证：真实设备性能 / 内存、Instruments 分配峰值、磁盘写满（ENOSPC）行为、系统临时断电 kill、系统文件 provider 将 iCloud 同步完成作为独立验证、iOS 系统图片/Excel 再保存。
- 未验证也不声称：Big Data 的 UI 端到端 50k 手势滚动 / 文件选择器；本轮 50k 仅服务层 / 心跳基准。

## 7.1 主要界面截图

最终 1.8.7 构建，iPhone 17 Pro 模拟器 iOS 26.5，隔离演示数据；原始 PNG 位于：

- [01 — 数据管理与应用内备份提醒](../screenshots/p2-data-safety/01-data-management-reminder.png)（默认 30 天，内联提醒，不阻断）
- [02 — 安全副本列表](../screenshots/p2-data-safety/02-safety-copies.png)（时间、账单数、日期范围、大小；本机且不自动删除）
- [03 — 安全副本详情](../screenshots/p2-data-safety/03-safety-copy-detail.png)（摘要、导出 / 恢复 / 删除入口）

截图目录说明：[docs/screenshots/p2-data-safety/README.md](../screenshots/p2-data-safety/README.md)。截图取自最终日志 `.build/verify-v187-ui.xcresult` / `.build/verify-v187-ui-attachments/`。

## 8. 未验证项与剩余风险

- **未在真实 Excel / Numbers 中手工打开 / 再保存 / 再导入。** 只验证了格式约定与 App 自身解析；第三方保存可能改写日期 / 小数位 / `'`。
- **未做真机 UI 验收**；所有 UI 均为 iPhone 17 Pro 模拟器 iOS 26.5, `zh-Hans/CN`，隔离演示数据。未覆盖真机相机 / 文件 provider / 自动锁等。
- **未模拟磁盘满、文件系统突然断电、系统强杀事务中的进程**；代码路径依赖 SQLite 事务与 atomic write，但未做停电注入。
- 安全副本列表每次完整解码校验；无自动清理，大 / 多安全副本长期线性增长（已提策略，需负责人批准才可 automatize）。
- `CSV` 不迁移 createdAt/updatedAt、rateSource/rateRecordedAt、完整导入批次历史、分类图标 / 颜色 / 排序、模板 / 常用配置 / 应用设置 / 自动备份设置 / 范围备份 / 安全副本。分类 / 标签新建时使用默认颜色与图标。用户必须改用 JSON / `.plbackup` 才叫完整备份。
- 安全副本在内置 App 沙盒，卸载会失；无法替代独立备份。写入 iCloud Drive 文件夹只代表写文件，不代表已验证云端同步。
- 没有做用户调研 / 新手可用性测试；没有新增系统通知 / 远程推送 / 背景任务。
- 迁移默认币种的确认只在缺币种列时显示；旧 8 列 CSV 会把每行都按所选默认币种为原始币种，未换算外币仍保持未换算；用户若缺少汇率可手工补齐，不会取当前汇率。
- P2 不修改 schema、不加第三方依赖、不创建 StoreKit 商品、不改收费门禁。

## 9. P3 建议（未开始）

1. 隐私 / 帮助 / 反馈落地页和帮助入口；隐私清单 / UserDefaults 声明复核新增 UserDefaults keys（`ledger.backupReminder.*`）。
2. 本地化：把本轮 63 条新文案的英文复核（已填），补繁体中文完整实现；仅简体 / English 仍为本轮范围。重新用 `xcstringstool extract` 检查动态字符串。
3. 无障碍审计：安全副本列表状态、CSV 映射大量 Picker、备份提醒卡片；大字号布局。
4. 设计负责人验收：安全副本发现性（目前“恢复前安全副本”名称偏工程化但符合要求）、提醒卡片显眼程度、CSV 限制提示长度。
5. 可选但需批准：安全副本“保留策略 / 总占用”可视化；不默认自动删除。
6. 若要进入 P4，先有负责人批准的 Pro 新功能；不得售卖当前已免费能力或未完成权益。

## 10. 本地提交

- P2 实现、测试、文档与截图提交：`86d24c4` — `feat: complete P2 data safety, CSV migration and backup reminders`。
- 本报告补记提交：`89094f5` — `docs: record P2 verification results`（父提交为 `86d24c4`）；另有后续文档修正提交见 `git log`。
- `main` 未推送，相对 `origin/main` 领先（P1 的 `58b6e85`、P2 的 `86d24c4` 与本次文档提交）；工作区干净。本轮没有 push、没有 tag、没有提交 App Store。
