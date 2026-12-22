# P7 发布准备专项预审

> 审计日期：2026-12-22 · 基线：`1.8.8 (21)` · schema v7 · bundle `com.personalledger.ios`
> 范围：P4.1.3 收尾后的本地工程、隐私 / 多语言 / 商店资料 / 签名与地区条件。
> **这不是上架授权。** 本轮没有 App Store Connect、签名证书、真机、TestFlight、上传或提交权限；所有云端口项均为负责人行动。

## 1. 分阶段结论（不做一个含糊的 GO）

| 阶段 | 结论 | 事实与边界 |
| --- | --- | --- |
| 本地模拟器验证 / 开发自用 | **GO（工程侧）** | 无开放 P0 工程缺陷；Debug / Release 模拟器构建、单元与 UI 回归的结果见 [P4.1.3 测试报告](P4.1.3-TEST-REPORT.md)。这不等于真实设备验收。 |
| 负责人真机自用 | **CONDITIONAL — 负责人动作** | 需要有效的 Apple Developer 账号 / Team 才能签名安装；本轮没有真机证据，也没有动负责人设备或真实账本。 |
| TestFlight 内测 | **NO-GO，直到 [#P7-02–#P7-04 / 签名、ASC、真机] 完成** | 工程未配置 Team / 描述文件；没有签名 Archive，没有上传，也没有 TestFlight 构建。 |
| App Store Connect 上传 | **NO-GO** | 没有 ASC 记录、协议、隐私问卷、年龄分级、出口合规答复、上传构建；本轮没有登录 ASC。 |
| 正式 App Review 提交 | **NO-GO** | 需先完成上传阶段，并解决公开的 zh-Hant 隐私 / 支持 404、真机验收、支持联系人、评论审阅与三语母语审校。 |
| 中国大陆上架 | **NOT VERIFIED（独立并行）** | 没有 ICP / 监管适用性结论。App 有 StoreKit 基础设施及可选 iCloud Drive / 文件选择器备份，不能仅凭“本地优先”自行认定免备案。 |
| 欧盟 / 其他市场 | **负责人决定；未验证** | 未完成 EU DSA trader status 等字段；本轮不锁地区。 |

## 2. 本轮已核实的工程事实

### 2.1 构建 / 版本 / 数据契约

- `MARKETING_VERSION=1.8.8`、`CURRENT_PROJECT_VERSION=21`、bundle `com.personalledger.ios`、iOS 17.0、iPhone only、schema v7 未变。
- 没有改 StoreKit 商品 ID / 增加可售商品、权限文案、依赖版本、签名设置、版本号或数据库 schema。
- 工程设置：`CODE_SIGN_STYLE=Automatic`，`DEVELOPMENT_TEAM=""`；`CODE_SIGN_ENTITLEMENTS` 未设置，无 entitlements 文件。自动化签名需负责人 Team / 证书 / 描述文件。
- 本轮新文件的 DEBUG-only 测试入口（场景造数、时钟覆盖、故障注入、时序记录、`uiTesting` 等）必须在 Release 二进制中不存在。**Release 字符串核验结果见 P4.1.3‑TEST‑REPORT.md。**
- 本轮没有改变 SwiftPM 依赖：GRDB 7.12.1、ZIPFoundation 0.9.21。
- ARC / Strong 等设置未改；`ITSAppUsesNonExemptEncryption=false` 保留。工程初查无自定义网络请求或非豁免加密；负责人仍需在 ASC 完成出口合规声明。

### 2.2 隐私清单（本轮修正一项漏报）

- 2026-12-20 的审计漏了 `SafetyBackupStore` 在 App 容器内读取安全副本 `creationDateKey` / `contentModificationDateKey` 的事实。
- 本轮在 `PersonalLedger/Resources/PrivacyInfo.xcprivacy` 增加 `NSPrivacyAccessedAPICategoryFileTimestamp` → `C617.1`；`UserDefaults` → `CA92.1` 保留；`NSPrivacyTracking=false` / 无收集类型不变。详见 [隐私清单审计](../app-store/privacy-manifest-audit.zh-CN.md)。
- App 无账号、无开发者服务器、无 analytics / crash SDK、无业务 URLSession。`StoreKit` 只用于当前权益检查，当前无 IAP 可售；不加载商品。
- 第三方清单：GRDB 空；ZIPFoundation 自带 FileTimestamp `0A2A.1`（其 SDK 自己声明）。
- **建议在 ASC** 选“不收集数据”前，负责人逐项重新确认并牢记：用户主动选择第三方云盘（iCloud Drive 等）的备份不是开发者收集。

### 2.3 公开链接（2026-12-22 实测）

| 目标 | 结果 | 备注 |
| --- | --- | --- |
| `privacy/`（English）、`support/` | HTTP 200 | 线上内容仍是 **1.8.5 (Build 18)**，不是当前 1.8.8 文案；是旧 GitHub Pages 构建。 |
| `privacy/zh-Hans/`、`support/zh-Hans/` | HTTP 200 | 同上，旧 1.8.5。 |
| `privacy/zh-Hant/`、`support/zh-Hant/` | **HTTP 404** | 本地 `docs/privacy/zh-Hant/` / `docs/support/zh-Hant/` 存在，但尚未推送到 Pages / 未重新部署。App 的 zh-Hant 语言下 `SupportConfiguration.privacyURL` 会打开该 404。 |
| 根站点 | HTTP 200 | 旧版本。 |
| GitHub Issues / Discussions / security advisory | HTTP 200 | 是外部支持渠道；不替代 App 内或 ASC 的隐私政策链接。 |
| App Store lookup（CN / US，按 bundle ID） | `resultCount: 0` | 没有已公布的 App Store 条目。 |

> 本轮只做本地提交，没有 push / 触发 Pages。**#P7-01 是公开上架的 P1 阻断项。**

### 2.4 App Store 资料准备

- 已更新 [metadata.zh-Hans.md](../app-store/metadata.zh-Hans.md)、[metadata.en-US.md](../app-store/metadata.en-US.md)，并新增 [metadata.zh-Hant.md](../app-store/metadata.zh-Hant.md)，标明 1.8.8 的月度回顾、三语与 2026-12-22 日期。
- 已有 App Review notes（zh-Hans / en）、privacy label、screenshot plan、IAP 说明；本轮已把 1.8.6 的旧版本引用改为 1.8.8。它们仍是 **candidate copy**，未录入 ASC、未获母语审读、未上传截图。
- 工程仍沿用 `账页`（Home 名称）与 `Ledger`（英文候选）；品牌更名未获批准，没有把其他候选写入生产工程。
- **没有上传 / 没有提交**。审核联系人姓名 / 电话 / 邮箱只能在 ASC 填，不应写进仓库；支持邮箱 D-10 仍未配置。

### 2.5 商业化 / 合规

- `FeatureAccessPolicy` 仍为所有现有功能免费；没有可售 Pro 权益，不创建 IAP 商品；`ProUpgradeView` 是无购买说明页。StoreKit 基础设施保留。此状态与此前负责人决定一致。
- 审核指南与 App Privacy 要点见 [OPERATIONS.md](OPERATIONS.md)；官方来源已 2026-12-22 重新检查可达，提交前需再核对。
- AI 深度合成、新闻资讯、社区 / 游戏等受监管能力：本 App 不提供，按实际作答；大陆 ICP 与本 App 是否适用仍需负责人向 Apple / 接入方确认。
- 没有商标检索 / 最终品牌批准；这是品牌与上架资料事项，不是本轮工程缺陷。

## 3. 开放阻断项（按发布阶段）

| ID | 级别 | 事项 | 谁 | 何时阻塞 |
| --- | --- | --- | --- | --- |
| P7-01 | **P1** | GitHub Pages 仍为 1.8.5 旧站点；zh-Hant 隐私 / 支持 404 | 负责人 push / 部署 | App 外链接、zh-Hant 用户、App Review |
| P7-02 | **P1** | Apple Developer Team / 分发证书 / 描述文件 / 签名 Archive | 负责人 | TestFlight / 上传 / 审核 |
| P7-03 | **P1** | ASC 记录、协议、App Privacy、年龄分级、出口合规、上传构建 | 负责人 | 上传 / 提交 |
| P7-04 | **P1** | 真机 / TestFlight 安装、VoiceOver 与三语母语审读 | 负责人 + 母语审读人 | 正式提交前（模拟器不能替代） |
| P7-05 | **P1** | 支持邮箱与审核联系人；D-10 的负责人决定 | 负责人 | App Review 信息 / 用户支持 |
| P7-06 | **P2** | EU DSA trader status；大陆 ICP / 适用性决定 | 负责人 | 相关地区上架前 |
| P7-07 | **P2** | 最终品牌、商标检索、截图与商店候选文案 | 负责人 | 商店页面首发前 |
| P7-08 | **P2** | ASC 最终确认 App Store 隐私答案与当前 Release 一致 | 负责人 + 工程 | 提交前 |

**P0（已关闭）**：2026-12-20 隐私清单漏报 FileTimestamp / C617.1，本轮已修复并加入测试；App Store 提交前仍需按构建复核。除该项外，本轮没有开放 P0。  
**P1** 是公开上架的硬阻断；**P2** 是地区 / 资料 / 流程；**P3** 为持续改进。逐项操作见 [P7-OWNER-ACTIONS.md](P7-OWNER-ACTIONS.md)。

## 4. 明确尚未验证 / 不应声称的事项

- 没有真实 iPhone 安装、覆盖升级、真实账本数据库、Face ID 真机、VoiceOver 真人与 StoreKit Sandbox 的真实证据。本轮全部 UI 证据来自 iOS Simulator（iPhone 17 / iPhone 16e / iPhone 17 Pro Max）。
- 没有签名 Archive、没有不签名的分发文件、没有上传成功 / TestFlight 邀请 / 审核提交 / 上线。不能把本地构建称为“可提交构建”。
- 没有检查 ASC 的实时账号状态、付费应用协议、税务 / 银行、App Privacy 录入结果，也没有填任何地区合规问卷。
- 公开 URL 的 200 不等于“内容已是 1.8.8”；本轮实测出来的旧版本与 zh-Hant 404 恰恰说明不能只查 200。
- “Data Not Collected” 仅是工程侧建议答案，需负责人在 ASC 确认；未来加入服务器 / 同步 / 分析必须重审。
- 本轮没有执行 push、App Store 上传、邮件、商店评价或任何对外发布动作。

## 5. 官方来源（2026-12-22 重新读取 / 可达性检查）

| 来源 | 用途 / 注意 |
| --- | --- |
| [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) | 2026-10-16 版本页面可读；5.1.1(i) App 内与 ASC 隐私政策链接、2.3.1、3.1.1 等，提交前重查。 |
| [App privacy details](https://developer.apple.com/app-store/app-privacy-details/) | 定义“收集”、App Privacy 答案和第三方边界。 |
| [Upcoming Requirements](https://developer.apple.com/news/upcoming-requirements/) | 提交 SDK / 系统版本要求会变；本机 Xcode 27.2 / iOS 27.2 SDK 高于页面所列最低门槛，仍以提交时页面为准。 |
| [NSPrivacyAccessedAPIType](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype) | FileTimestamp / UserDefaults required-reason API 的官方原因码。 |
| [App and compliance information](https://developer.apple.com/help/app-store-connect/reference/app-information/app-and-compliance-information) | 中国大陆合规字段适用性。 |
| [EU DSA trader requirements](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements) | EU trader 声明 / 验证。 |
| [App Store age ratings update](https://developer.apple.com/news/?id=ks775ehf) | Apple 2025-07-24 公告的新年龄分级问题；负责人须在 ASC 重新完成问卷。 |
| [TestFlight](https://developer.apple.com/testflight/) | 内测分发需先有签名构建与 ASC 记录。 |

*这是工程预审与公开资料核对，不构成法律意见。地区合规以 Apple / 监管机构要求与负责人决定为准。*
