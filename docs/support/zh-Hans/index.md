---
layout: default
title: 支持
description: 账页 / Ledger 支持：本地优先的 iPhone 个人账本。
lang: zh-Hans
---

# 支持

<p class="small"><a href="{{ '/support/' | relative_url }}" lang="en">English</a> · <a href="{{ '/privacy/zh-Hans/' | relative_url }}">隐私政策</a></p>

账页 / Ledger 是由一个人利用业余时间维护的项目。欢迎中文或英文反馈。下面先给出最快的联系方式，以及大家最常问的问题。

## 联系

- **报告问题或提需求：**[开 Issue](https://github.com/skago/personal-ledger/issues/new/choose)。模板会询问 App 版本和复现步骤。
- **一般问题或想法：**[GitHub Discussions](https://github.com/skago/personal-ledger/discussions)。
- **安全问题：**请使用[私有安全公告流程](https://github.com/skago/personal-ledger/security/advisories/new)，不要开公开 Issue。

请附 App 版本（我的 → 关于账页）、iOS 版本、操作步骤、预期和实际结果。请**不要**贴出真实账本、备份、导出文件、Apple 账户信息、设备标识或签名凭据；用合成的简单示例即可。回复不保证时限。

## 常见问题

### 需要账号或登录吗？

不需要。App 直接打开本地账本，不要求注册。没有开发者服务器或云端账号需要登录。

### 会在设备之间同步吗？

不会。**没有云同步。** 你可以选择把自动备份写到 iCloud Drive 或其他云盘的文件夹中，但那是文件快照：没有基于账号的跨设备合并、冲突处理或实时同步。复制或恢复备份需要你手动操作。

### 怎样备份和恢复？

我的 → 数据管理：

- **导出完整 JSON 备份：** 通过系统文件导出器生成可读的完整备份。这个功能免费。
- **从备份文件恢复：** 接受 JSON 和 `.plbackup`；完整备份的完整替换免费。
- **自定义备份**（按日期、收支类型或分类生成范围备份）、**选择性合并**和**自动备份**需要一次买断的账页 Pro。
- **自动备份：** 开启后，把压缩的 `.plbackup` 快照写入本机或你选择的文件夹；按设置保留最近 5、10 或 20 份。

备份是明文（压缩不等于加密），请妥善保管。

### 怎样删除全部数据？

要删除 App 存在这台 iPhone 上的所有数据，请删除 App。这会移除本地账本数据库、设置、本机自动备份和保存的分类图标。JSON 导出文件以及 iCloud Drive、Mac 或其他文件夹中的备份不会随之删除，需要你在“文件”App 或相应服务中自行删除。边界说明见[隐私政策]({{ '/privacy/zh-Hans/' | relative_url }})。

### 账本有加密吗？

App 依赖 iOS 的 App 沙盒和设备数据保护，没有额外实现数据库加密。**应用锁是本机界面门禁，不是数据库加密。** 备份也没有加密。详见[安全策略](https://github.com/skago/personal-ledger/blob/main/SECURITY.zh-CN.md)和隐私政策。

### 多币种怎么工作？

基准货币在“我的 → 货币与汇率”设置。汇率需要**手动维护**，App 不会联网抓取。记一笔时的交易货币输入默认关闭；可在“我的 → 货币与汇率 → 记一笔时显示交易货币”开启。关闭该开关不会改写已有的外币账单。

### 应用锁怎么工作？

“我的 → 应用锁”可以让 App 再次打开时要求面容 ID、触控 ID 或设备密码。它使用 iOS 的 LocalAuthentication，只是界面门禁，不加密数据库。

### App 免费吗？账页 Pro 是什么？

App 免费下载，核心记账功能免费：单页记一笔、明细、搜索、收支趋势与分类统计、手动多币种、完整 JSON 备份与恢复、应用锁、语言与外观。可选的**账页 Pro** 是一个非消耗型、一次买断的内购（`com.personalledger.ios.pro`），不是订阅；解锁自动备份、范围备份与选择性合并、自定义分类图标和顶部指标自定义。购买由 Apple 处理；同一 Apple 账户可在 iPhone 上恢复购买。退款与付款问题由 Apple 处理，可查看 [Apple 的“报告问题”页面](https://reportaproblem.apple.com/)。

### App Store 或 TestFlight 能下载吗？

截至 2026-12-20，**还没有公开的 App Store 或 TestFlight 版本**。在上架前分享的构建都属于预发布测试。有商店页面后会更新这里。源码和开发文档在 [GitHub 仓库](https://github.com/skago/personal-ledger)。

### 有哪些已知限制？

没有云同步或账号，汇率手动维护，不会自动下载汇率；自动备份是快照，不是同步引擎。旧 CSV/XLSX 导入代码为兼容保留，当前没有用户入口。完整列表见项目的 [README](https://github.com/skago/personal-ledger/blob/main/README.zh-CN.md)。
