# Required-reason API 隐私清单审计

> **P0/P1 已按负责人 2026-12-20 决定实施（1.8.6）：现有功能全部免费；Pro 暂未开放购买。** 详见[产品章程](../product/PRODUCT.md)与[工程差异审计](../product/ENGINEERING-AUDIT.md)。

> [English](privacy-manifest-audit.md) · 审计日期：2026-12-20 · 适用版本：1.8.6 (Build 19) · 数据库 schema v7

## 结论

App 自身代码只使用 **UserDefaults** 这一类需要声明原因的 API。`PrivacyInfo.xcprivacy` 的 `NSPrivacyAccessedAPITypes` 现声明：

| API 类别 | 原因 | 用途 |
| --- | --- | --- |
| `NSPrivacyAccessedAPICategoryUserDefaults` | `CA92.1` | 只读写本 App 可访问的偏好：时间范围、记一笔币种输入开关、自动备份状态与书签、应用锁开关/宽限时长、UI 测试专用 suite。 |

`NSPrivacyTracking=false`、`NSPrivacyTrackingDomains=[]`、`NSPrivacyCollectedDataTypes=[]` 保持不变。没有新增数据收集或追踪。

## 对照方法

1. 对照 Apple 的 [TN3183](https://developer.apple.com/documentation/technotes/tn3183-adding-required-reason-api-entries-to-your-privacy-manifest) 与 [Describing use of required reason API](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api) 中五类 API 的符号清单。
2. 在 `PersonalLedger/` 的全部 Swift 源文件中搜索 `UserDefaults`、`@AppStorage`、文件时间戳 API、磁盘空间 API、启动时间 API 和 `activeInputModes`。
3. 检查 SwiftPM 依赖（GRDB 7.12.1、ZIPFoundation 0.9.21）的源码和各自捆绑的 `PrivacyInfo.xcprivacy`。
4. 构建后检查 `PersonalLedger.app` 中的 `PrivacyInfo.xcprivacy` 与 `Info.plist`。结果见下文的“验证”。

## 五类 API 逐项结果

| 类别 | App 自身代码 | 证据 / 说明 |
| --- | --- | --- |
| `NSPrivacyAccessedAPICategoryUserDefaults` | **使用，已声明 CA92.1** | `AppModel`、`EntryCurrencyPreference`、`TimeRangeSelection`、`AutoBackupController`、`AppLockController`；`CurrencySettingsViews` 与 `EntryFlowView` 的 `@AppStorage`。均为本 App 的 `UserDefaults.standard` 或 App 内命名 suite，没有 App Group、跨 App 共享或 MDM 配置读取。 |
| `NSPrivacyAccessedAPICategoryFileTimestamp` | 未使用 | App 源码没有 `creationDate` / `modificationDate` / `contentModificationDateKey` / `getattrlist` / `stat` 等时间戳 API。唯一的 `URL.resourceValues` 只请求 `.isDirectoryKey`（判断备份文件夹），不读取时间戳。 |
| `NSPrivacyAccessedAPICategoryDiskSpace` | 未使用 | App 源码没有容量 key、`statfs` / `statvfs` / `systemFreeSize` 等调用。备份失败由写入错误报告，不预检磁盘空间。 |
| `NSPrivacyAccessedAPICategorySystemBootTime` | 未使用 | App 源码没有 `systemUptime`、`mach_absolute_time` 等调用。 |
| `NSPrivacyAccessedAPICategoryActiveKeyboards` | 未使用 | App 源码没有 `UITextInputMode.activeInputModes` 调用；使用 SwiftUI 的标准键盘类型。 |

### 依赖自带的清单

- **GRDB 7.12.1**：检查源码后未发现上述 required-reason API；它自带的隐私清单 `NSPrivacyAccessedAPITypes` 为空。
- **ZIPFoundation 0.9.21**：自带清单声明 `NSPrivacyAccessedAPICategoryFileTimestamp` / `0A2A.1`。这是第三方 SDK 自己的声明，保留在它的资源 bundle 中；App 清单不重复声明我们没有直接调用的文件时间戳 API。
- 没有分析、广告、崩溃上报、归因或其他第三方 SDK。Apple 系统框架（SwiftUI、Swift Charts、StoreKit、LocalAuthentication 等）不属于要在 App 清单中申报的 SDK。

## 结果与边界

- UserDefaults 中保存的是偏好和状态，不是账本正文；账本正文在 `Library/Application Support/PersonalLedger/ledger.sqlite`。
- 应用锁的 UserDefaults 只存开关和宽限时长，不存生物识别数据或密码，也不加密数据库。
- 用户主动选择“备份到文件夹”时，App 通过 security-scoped bookmark 访问该文件夹并写入 `.plbackup`；这属于用户授权的文件访问，不是磁盘空间或时间戳集合。
- 之后若引入新的 required-reason API，必须同时更新本文件、清单和 `PrivacyManifestTests`。任何新增 SDK 也应先审其清单和数据行为。

## 验证

- `plutil -lint PersonalLedger/Resources/PrivacyInfo.xcprivacy` 通过。
- `PrivacyManifestTests.testUserDefaultsIsDeclaredAndNoDataIsCollectedOrTracked` 断言 App bundle 内的清单存在、只声明 UserDefaults/CA92.1、无追踪、无收集数据类型。
- 模拟器构建产物的 `PersonalLedger.app/PrivacyInfo.xcprivacy` 与源码清单一致。测试运行结果记录在 v1.8.6 的交付报告中。

## 参考

- [TN3183: Adding required reason API entries to your privacy manifest](https://developer.apple.com/documentation/technotes/tn3183-adding-required-reason-api-entries-to-your-privacy-manifest)
- [Describing use of required reason API（含五类 API 与原因原文）](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api)
- [App privacy configuration / NSPrivacyAccessedAPITypes](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes)
