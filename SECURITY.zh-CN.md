# 安全策略

> [English](SECURITY.md) · **简体中文**

## 报告漏洞

怀疑存在安全漏洞时，请**不要**开公开 Issue。请使用仓库的 **Security → Report a vulnerability** 私有安全公告流程：

https://github.com/skago/personal-ledger/security/advisories/new

请附 App 版本、iOS 版本和最小复现信息。不要附真实账本、导出、备份、Apple ID、设备标识或开发者签名凭据。这是一个业余项目，没有漏洞赏金，也没有保证的响应时间。

## 安全模型（v1.3.0）

- Personal Ledger 是**纯本地** App：没有账号、服务器、同步、分析 SDK、广告 SDK 或业务网络请求。唯一可选的 Apple 服务是 StoreKit 打赏，并且只有用户主动加载后才会查询。
- 账本数据保存在 App 沙盒内 `Library/Application Support/PersonalLedger/` 下的 SQLite 中。App 依赖 iOS 的 App 沙盒与设备数据保护；**没有**实现额外的应用级数据库加密。
- JSON 备份、安全副本和用户主动导出的文件是包含财务信息的明文文件，请按敏感数据保管。
- App 不记录账本内容，也不内嵌 API key 或第三方凭据。
- 依赖数量有限，并在 `project.yml` / SwiftPM 解析结果中固定版本：GRDB（MIT）、ZIPFoundation（MIT），以及 Apple 框架（SwiftUI、Swift Charts、StoreKit 2）。

## 不在范围内 / 已知边界

- 越狱/被攻破的设备、已解锁的设备、被攻破的 iCloud 或电脑备份的安全性。
- 用户自建分类、标签、商户名、备注的内容；它们是用户数据，不会上传或自动翻译。
- 二进制混淆：源码是公开的。隐私控制不能依赖混淆。
