# P3 历史数据兼容性验证

> 验证版本 `1.8.8 (21)`；schema **v7 未修改**，没有新增迁移、没有改表和没有批量写入。仅本地隔离数据库 / 模拟器验证；未做真机升级安装。
>
> **P3.6 更新**：本轮同样没有 schema / backup / CSV 列结构变更。分类编辑器只在显示层把未改名的预置显示为当前语言，保存时原值不变；演示数据只在 DEBUG `-seedDemo` 空账本内按语言生成；错误文案和表单帮助只改显示字符串。全量回归见 [P3.6-UX-REVIEW-FIX.md](P3.6-UX-REVIEW-FIX.md)。

## 1. 保持不变的数据契约

- `Migrations`、数据表、`schemaVersion` 和备份格式版本没有改动。
- `AppSettingsRecord.language` 仍是普通字符串。旧数据里的缺失、`system`、`zh-Hans`、`en` 全部继续可读；未知值仍归一为「跟随系统」，不会清空设置。新增的 `zh-Hant` 只是新的合法存储值，不改旧记录。
- `CategoryRecord.id` / `name`、交易 `category_id`、标签、商户、备注、金额、币种与汇率的存储语义均未改变。预置分类翻译是展示层 `CategoryDisplay` 的稳定 ID 映射，没有数据库字段。
- 完整 JSON / `.plbackup`、`safety copy`、CSV 导入导出格式的列与版本未改。CSV 的规范表头、原始金额 / 原始币种 / 基准金额 / 汇率快照、规范分类路径和记录 ID 保持稳定。

## 2. 隔离数据测试（真实 DatabaseManager / GRDB）

以下测试在临时 SQLite / 文件数据库上运行，使用与 app 相同的 `DatabaseManager`、迁移、备份、导入服务：

| 场景 | 断言 | 测试 |
| --- | --- | --- |
| 语言切换不写账本 | `en → zh-Hant → zh-Hans` 后 27 个预置分类的 `id=name` 列表完全一致；交易分类 ID / 商户 / 备注不变 | `testLanguageSwitchDoesNotRewriteStoredCategoryNamesAndCSVKeepsCanonicalNames` |
| 同一数据库的规范名仍为中文 | 在 English 界面显示「Clothing / Shopping」，存储 `服饰 / 购物`，CSV 输出仍为中文；标签、商户、备注原样 | 同上；`CSVExportService.row(for:)` |
| 跨语言备份往返 | English 下 `BackupService.makeBackup` → 解码；`zh-Hant-TW` 下 restore 到新库；分类 ID / name 仍是 `cat-expense-clothes / 服饰`，交易 note / merchant 原文不变，显示为「服飾」 | `testBackupMadeInOneLanguageRestoresCanonicalCategoryIdentityInAnotherLanguage` |
| 分类改名 / 用户分类 | 预置 ID 被改名（「我的餐饮」）保持原文；UUID 用户分类即使同名「餐饮」也不翻译；预置 ID 但非初值的名称保持原文 | `testPresetCategoryLocalizationIsStableIDBasedAndConservative` |
| 搜索本地化别名没破坏过滤 | 全量 `TransactionSearchTests` 的 11 项通过，包括 2026-03 的「餐饮」仍为 3 条；本地化别名条件保持在日期 / 类型 AND 括号内 | `TransactionSearchTests`；`testKeywordSearchFindsLocalizedPresetCategoryWithoutChangingStoredName` |
| CSV 结构拒绝错位 | 列数错误在任何 ImportService 调用前失败；两类原例零账单 / 零批次；合法引号、末尾空字段和多行备注仍可读 | `P26CSVStructureTests` |
| 冲突默认保护 | 没有显式逐笔决定时同 ID 内容冲突不写；显式保留只新增、不覆盖原账 | `testServiceDoesNotAutoImportConflictWithoutExplicitPerRowDecision`；`P25ReviewRegressionTests` 更新 |
| 原有数据安全 / 迁移测试 | 完整备份、范围 / 合并、安全副本、提醒、汇率、CSV 多币种、模板等原有测试仍通过 | 全量 `PersonalLedgerTests`，见 [测试结果](P3-TEST-RESULTS.md) |

## 3. 老语言 / 老数据的实际显示规则

1. 旧用户使用简体中文：`zh-Hans` 保持原行为、原源键就是简体中文，现有数据完全不变。
2. 旧用户使用 English：界面不变；以前未本地化的动态计数 / 导入错误现在会翻译，但只影响显示。
3. 旧用户选择「跟随系统」：如果系统原本是 Hant / TW / HK / MO，现在会进入繁中（之前错误回退 `zh-Hans`）；这是用户设置的自然生效，不改任何账单。
4. 旧用户手动选简体、但设备地区是 TW / US 等：界面语言仍是简体，金额 / 日期顺序由地区决定；基准货币不会自动切换。
5. 旧 CSV / 备份中的分类名仍是中文规范名；不要求重新导出，也不要求重建。导入匹配仍以存储名为准。
6. 以前用户改过名的预置分类：如果名称不是种子初值，保持原名，即使 ID 是 `cat-expense-*`。没有批量回写。

## 4. 尚未验证 / 边界

- 本轮没有从真实的 1.8.7 安装数据目录原地升级，也没有真机迁移；全部是同一 v7 结构的隔离数据库和备份往返测试。真机升级 / TestFlight 验证仍在 P6 人工验收清单中。
- 未做 iCloud Drive / 第三方 provider 的跨设备恢复验证。
- 新增的 zh-Hant 公开隐私 / 支持页面尚未推送；不影响本地旧数据 / 备份兼容。
- 中文旧备份里含旧版特有的 `template_*` 等历史表字段仍由既有 P2 兼容性路径处理；P3 没有修改这些路径。
