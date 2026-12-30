# 开发指南 · Developer guide

[中文首页](../README.md) · [English home](../README.en.md)

<a id="identity"></a>

## 签名与二次开发 · Signing and forks

在 [project.yml](../project.yml) 将三个 target 的 Bundle ID 换成自己的唯一标识。同步修改后台任务标识及 [AutoBackupController.swift](../PersonalLedger/Services/AutoBackupController.swift) 中的常量，两者必须完全一致。使用 XcodeGen 重新生成工程后，在 Xcode 的 Signing & Capabilities 中选择自己的团队。已有安装的数据不会自动转到新标识下。

Set unique bundle IDs for the app and both test targets. Match the background task ID in the two files above. Regenerate from the repository root, then choose your signing team in Xcode. A new app identifier has its own storage.

```sh
xcodegen generate
open PersonalLedger.xcodeproj
```

发布自己的版本前，检查 [Resources](../PersonalLedger/Resources) 下的三语显示名称、Face ID 用途、图标与隐私声明，并替换 [SupportConfiguration.swift](../PersonalLedger/Domain/SupportConfiguration.swift) 中的反馈和站点地址。请用自己的品牌，清楚标识维护者。

Before distributing a fork, supply your own app icon, localized names, Face ID purpose strings, support links and privacy details. Identify the maintainer clearly.

## 从哪里改 · Code map

| 目标 / Goal | 入口 / Start here |
|---|---|
| 启动、导航 / Startup and routes | [AppModel](../PersonalLedger/App/AppModel.swift) · [AppRouter](../PersonalLedger/App/AppRouter.swift) |
| 记账、搜索、趋势 / Entry, search and charts | [Features](../PersonalLedger/Features) → Entry, Search, Analytics |
| 金额、日期 / Amounts and dates | [Money](../PersonalLedger/Domain/Money.swift) · [DateOnly](../PersonalLedger/Domain/DateOnly.swift) |
| SQLite 存取 / Storage | [DatabaseManager](../PersonalLedger/Data/DatabaseManager.swift) · [Migrations](../PersonalLedger/Data/Migrations.swift) |
| 导入与导出 / Import and export | [ImportService](../PersonalLedger/Services/ImportService.swift) · [CSVExportService](../PersonalLedger/Services/CSVExportService.swift) |

## 数据格式 · Data formats

数据库和 JSON 中的金额使用对应币种的最小单位整数，CSV 金额使用十进制文本，交易日期使用 YYYY-MM-DD。勿假定所有币种都有两位小数。数据库 schema 7 与备份格式版本分别维护。

SQLite and JSON store amounts as integer minor units. CSV uses decimal text. Dates use YYYY-MM-DD. Database schema 7 and the backup format have separate version numbers.

| 文件 / File | 用途 / Purpose |
|---|---|
| CSV | 交易表格交换 / Tabular exchange |
| JSON | 完整备份格式 1，范围备份格式 2 / Full format 1, scoped format 2 |
| .plbackup | 四字节 PLB1 后接原始 DEFLATE 数据，无 zlib 头 / PLB1 followed by raw DEFLATE of JSON (RFC 1951, no zlib wrapper) |

恢复入口见 [BackupFileCodec](../PersonalLedger/Services/BackupFileCodec.swift) 和 [BackupService](../PersonalLedger/Services/BackupService.swift)。部分合并见 [BackupMergeService](../PersonalLedger/Services/BackupMergeService.swift)。更改格式时，请用虚构账本验证旧文件读取、损坏文件拒绝和恢复前安全副本。

When changing formats, test old backups, rejection of corrupted input and the pre-restore safety copy using disposable data.

### 旧账本兼容 · Legacy data

旧备份的记账模板和顶部统计偏好仅用于兼容。社区版不提供模板编辑、套用或顶部统计配置入口。请保留现有编解码和迁移逻辑。

Legacy entry templates and dashboard preferences are retained for backup compatibility. The community interface does not expose these editors or apply templates. Preserve the migration and serialization paths.
