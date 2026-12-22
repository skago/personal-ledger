# Required-reason API 隐私清单审计

> [English](privacy-manifest-audit.md) · 审计日期：2026-12-22 · 适用版本：1.8.8 (Build 21) · 数据库 schema v7
>
> 2026-12-22 P4.1.3 预审更正：2026-12-20 的审计遗漏了 `SafetyBackupStore` 对安全副本文件时间戳的读取。本轮已将 `NSPrivacyAccessedAPICategoryFileTimestamp` / `C617.1` 加入 `PrivacyInfo.xcprivacy`，并更新 `PrivacyManifestTests`。

## 结论

App 自身代码使用 **UserDefaults** 与 **FileTimestamp** 两类 required-reason API。`PrivacyInfo.xcprivacy` 的 `NSPrivacyAccessedAPITypes` 现声明：

| API 类别 | 原因 | 用途 |
| --- | --- | --- |
| `NSPrivacyAccessedAPICategoryUserDefaults` | `CA92.1` | 只读写本 App 可访问的偏好：时间范围、记账币种输入开关、自动备份状态与书签、应用锁开关/宽限时长、UI 测试专用 suite 等。 |
| `NSPrivacyAccessedAPICategoryFileTimestamp` | `C617.1` | `SafetyBackupStore` 读取 App 容器内 `SafetyBackups/` 下自身生成文件的 `creationDateKey` / `contentModificationDateKey`，用于在安全副本列表中显示时间并排序；文件大小也用于列表展示。只访问本 App 容器内由本 App 创建的副本。 |

`NSPrivacyTracking=false`、`NSPrivacyTrackingDomains=[]`、`NSPrivacyCollectedDataTypes=[]` 保持不变。没有新增数据收集、追踪或网络。

## 五类 API 逐项结果

| 类别 | App 自身代码 | 证据 / 说明 |
| --- | --- | --- |
| `NSPrivacyAccessedAPICategoryUserDefaults` | **使用，已声明 CA92.1** | `AppModel`、`EntryCurrencyPreference`、`TimeRangeSelection`、`AutoBackupController`、`AppLockController`；`CurrencySettingsViews` 与 `EntryFlowView` 的 `@AppStorage`。均为本 App 的 `UserDefaults.standard` 或 App 内命名 suite，没有 App Group 或 MDM 读取。 |
| `NSPrivacyAccessedAPICategoryFileTimestamp` | **使用，已声明 C617.1** | `Services/SafetyBackupStore.swift:55-63` 使用 `.creationDateKey` / `.contentModificationDateKey` / `.fileSizeKey` 列示和排序安全副本；文件位于同一 App 容器的 `Application Support/PersonalLedger/SafetyBackups/`。`AutoBackupController` 只读取 `.isDirectoryKey`（无时间戳）。没有访问用户选择之外的文件时间戳。 |
| `NSPrivacyAccessedAPICategoryDiskSpace` | 未使用 | 没有容量 key、`statfs` / `statvfs` 等调用。备份写入失败由错误处理展示。 |
| `NSPrivacyAccessedAPICategorySystemBootTime` | 未使用 | 没有 `systemUptime`、`mach_absolute_time` 等调用。 |
| `NSPrivacyAccessedAPICategoryActiveKeyboards` | 未使用 | 没有 `UITextInputMode.activeInputModes` 调用。 |

### 依赖自带的清单

- **GRDB 7.12.1**：自带隐私清单的 `NSPrivacyAccessedAPITypes` 为空。
- **ZIPFoundation 0.9.21**：自带清单声明 `NSPrivacyAccessedAPICategoryFileTimestamp` / `0A2A.1`（第三方 SDK 自身对归档文件时间戳的声明）；其清单保留在资源 bundle 中，App 不重复声明 SDK 自己的用途。
- 没有分析、广告、崩溃上报、归因或其他第三方 SDK。SwiftUI、Swift Charts、StoreKit、LocalAuthentication 等系统框架不属于 App 清单中的第三方 SDK。
- 没有网络请求、没有远程日志或分析；所有业务文件都在 App 沙盒。

## 验证

- `plutil -lint PersonalLedger/Resources/PrivacyInfo.xcprivacy` 通过。
- `PrivacyManifestTests` 断言 App bundle 内的清单存在、声明 UserDefaults `CA92.1` 与 FileTimestamp `C617.1`、无追踪、无收集数据类型；测试运行结果见 [P4.1.3 测试报告](../product/P4.1.3-TEST-REPORT.md)。
- 模拟器构建产物的 `PersonalLedger.app/PrivacyInfo.xcprivacy` 与源码清单一致（Release 构建另查）。
- 后续若增加 required-reason API、SDK、服务器、云同步或分析，必须同步更新本文件、清单与测试。
