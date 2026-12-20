# 安全策略

> [English](SECURITY.md) · **简体中文**

## 报告漏洞

怀疑存在安全漏洞时，请**不要**开公开 Issue。请使用仓库的 **Security → Report a vulnerability** 私有安全公告流程：

https://github.com/skago/personal-ledger/security/advisories/new

请附 App 版本、iOS 版本和最小复现信息。不要附真实账本、导出、备份、Apple ID、设备标识或开发者签名凭据。这是一个业余项目，没有漏洞赏金，也没有保证的响应时间。

## 安全模型（v1.8.6）

- Personal Ledger 是**本地优先** App：没有账号、开发者服务器、CloudKit 容器、同步引擎、分析 SDK、广告 SDK 或业务网络请求。可选的 StoreKit Pro 权益检查（当前未开放购买）与用户主动选择的“文件”文件夹（iCloud Drive 或其他 provider）是仅有的 Apple/系统服务。
- 账本数据保存在 App 沙盒内 `Library/Application Support/PersonalLedger/` 下的 SQLite 中。App 依赖 iOS 的 App 沙盒与设备数据保护；**没有**实现额外的应用级数据库加密。
- **自动备份**是可选功能：完整快照会写入本机 `Documents/AutoBackups` 或用户通过系统“文件”选择器选定的文件夹（iCloud Drive 或第三方 provider）。所选文件夹通过设备本地 security-scoped bookmark 访问，书签不会进入 `LedgerBackup`。云端文件只在 iOS 与该 provider 提供的范围内加密。
- 自动备份文件是 zlib 压缩的 JSON（`.plbackup`），**没有加密**。JSON 导出、安全副本和自动备份都是包含财务信息的明文数据，请按敏感数据保管。
- **范围备份**（format_version 2）与选择性合并恢复同样是明文。选择性恢复会先校验、生成全量安全副本并原子提交；不会删除所选范围之外的数据，基准货币不一致时拒绝合并。同 ID/路径/名称的解析规则见功能说明。
- **应用锁**使用 `LocalAuthentication` 的 `.deviceOwnerAuthentication`（面容 ID / 触控 ID，失败回退设备密码）作为界面门禁。App 只在 UserDefaults 保存开关与宽限时长，不接收任何生物识别数据、不存 App 专用密码，也不加密数据库。App 非活跃时会用隐私遮罩覆盖切换器缩略图。
- App 不记录账本内容，也不内嵌 API key 或第三方凭据。
- 依赖数量有限，并在 `project.yml` / SwiftPM 解析结果中固定版本：GRDB（MIT）、ZIPFoundation（MIT），以及 Apple 框架（SwiftUI、Swift Charts、StoreKit 2）。

## 不在范围内 / 已知边界

- 越狱/被攻破的设备、已解锁的设备、被攻破的 iCloud 或电脑备份，以及用户为备份所选 iCloud/第三方云盘账号与服务商的安全性。
- 启用应用锁后忘记/移除设备密码：应用锁依赖用户在系统中配置的验证，不设独立恢复口令；设备或 App 数据的恢复不在应用锁模型内。
- 用户自建分类、标签、商户名、备注的内容；它们是用户数据，不会上传或自动翻译。
- 二进制混淆：源码是公开的。隐私控制不能依赖混淆。
