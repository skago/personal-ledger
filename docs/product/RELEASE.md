# 发布前专项审计（P1 后）

> **审计快照 2026-12-20；P3 已在 `1.8.8 (21)` 实施，等待独立审核（2026-12-21 更新）。** 未推送、未上传、未提交 App Store。P0–P3 的实现细节见 [P2-DATA-SAFETY.md](P2-DATA-SAFETY.md) 与 [P3-LOCALIZATION-SUPPORT.md](P3-LOCALIZATION-SUPPORT.md)；以下表格是 1.8.7 审计快照，相关 P3 缺失项以 P3 报告为准。
>
> 结论：**仍为 NO-GO**。旧收费门禁与数据取回阻断已在 P1 修复；剩下的是首发规划中的免费能力（CSV、安全副本回滚、备份提醒等）、App 内隐私 / 支持、本地化以及真机 / StoreKit / 地区合规。它们属于后续阶段，不表示 P1 失败。

## 1. P1 完成后的关键事实

**【现状 · 已验证于本地】**

- `FeatureAccessPolicy.current` 中五个旧门禁（顶部指标、相册分类图标、自动备份含 5/10/20 保留、范围导出、选择性合并）全部 `.everyone`。旧 UI / 保存 / 自动备份 / RootView 的直接 `isPro` 门禁已移除。
- 自动备份已不依赖 Pro：旧设置、目录与备份文件兼容；新增单元测试验证无权益也能启用与写入；RootView 不再等 StoreKit 完成后才启动自动备份。
- 范围备份恢复（包括已有文件）不再被 Pro 拦截；选择性合并可在免费状态使用并保留冲突处理。
- `ProStore` 保留并已由 StoreKit Testing 测试；`ProUpgradeView` 变为“Pro 计划 / 暂未开放购买”说明，没有购买按钮、没有恢复购买按钮、不加载商品；`ManageHomeView` 的 Pro 销售入口已移除。
- 测试：单元 **115 / 115 通过**；UI **48 / 48 通过**（43 功能 + 5 性能，`.build/verify-v186-ui.log`）。**真实 StoreKit Sandbox、真实设备 1.8.6 未做。**
- App Store Connect、真实 IAP 商品、TestFlight、正式审核、ICP / 2026 App 合规、EU DSA 都没有由本轮完成或验证的证据。App Store 公开查询按 bundle ID 仍找不到条目（2026-12-20，6 个店面）。
- 版本 `1.8.6 (19)`；`v1.8.5` / 更早 tag 未重写；未推送、未提交 App Store。新版本是 D-11 的“通过新版本修正”。

## 2. 负责人 17 项专项审计（P1 后）

| # | 审计项 | 结论 | 完成情况 / 未完成证据 | 下一步 |
| ---: | --- | --- | --- | --- |
| 1 | 免费 / Pro 权限合理性 | **P1 已修正** | 负责人 D-01/D-03/D-04 已允许且要求：所有现有成熟功能免费。旧门禁已全部解除，`FeatureAccessPolicy` 五个旧 feature 均 `.everyone`；当前无可售 Pro 权益。候选未批准，不实现。 | 后续仅对新功能经批准设权限；参见 MONETIZATION。 |
| 2 | CSV 导入导出 | **未实现用户入口** | `ImportFlowView`、`CSVExportService` 与单测仍在；数据管理仍无入口。D-12 已确认纳入首发规划，但本轮 P1 明令不做。 | P2 做 UI / 错误 / 回滚 / 导出。 |
| 3 | 备份、恢复、安全副本、回滚 | **部分** | 完整备份 / 范围备份 / 选择性合并 / 旧范围备份取回都已免费；`v1.8.5` 的门禁已移除。恢复前安全副本仍只生成、成功页仅显示文件名；没有浏览 / 重新恢复 / 回滚 UI。 | P2 做安全副本回滚与保留；不改变已有格式。 |
| 4 | 可能导致数据无法取回 | **部分已消除** | 已消除：无 Pro 时旧范围备份被阻断；自动备份被权益挡回；启动等待 StoreKit；手动旧自动备份设置失效。仍存在：安全副本不能自助回滚；删除 App 会删除本机自动备份（文档提示、用户导出才可保留）。 | P2 数据安全；加强导出 / 回滚；真机验证。 |
| 5 | App 内隐私政策链接 | **仍缺失** | `AboutView` 没有隐私链接。公开 Privacy 页面可访问；Apple **5.1.1(i)** 要求 App 内可便捷找到。 | P3 加链接并核对。 |
| 6 | App 内帮助与反馈 | **仍缺失** | 仅公开 Support / GitHub。 | P3。 |
| 7 | 支持邮箱 / GitHub 反馈 | **部分** | GitHub Issues / Discussions / security advisory / 模板存在。仓库仍无支持邮箱；D-10 地址待负责人提供。 | 负责人给邮箱；P3 在 App 内 / 支持页 / ASC 加。 |
| 8 | 简体中文 / 英文 / 繁体中文 | **部分** | 简中 / English 已有；`AppLanguage` 无 zh-Hant，`zh*` 回退 zh-Hans。D-07 已确认将繁体中文列入规划，P1 未实现。 | P3（本轮未做）。 |
| 9 | 预置分类名称国际化 | **未实现** | `SeedData` 中文硬编码；README 说明用户数据包括预置分类名不翻译。D-07 已确认纳入规划。 | P3 设计不破坏数据的本地化。 |
| 10 | 日期 / 数字 / 货币地区适配 | **部分** | 金额 / 货币 formatter 用 `L10n.locale`；但 locale 只由 `zh-Hans` / `en` 决定，缺少 region 区分。D-07 要求完善。 | P3 做地区样例与测试。 |
| 11 | App Store 截图 / 本地化素材 | **待更新** | 现有 9 张中文 1206×2622 图来自 1.8.5 界面；没有英文截图，未上传；旧的截图 / 元数据仍写 1.8.5。 | P3/P7 按 1.8.6 更新（尤其 Pro 页不再销售）。 |
| 12 | 真机、覆盖升级、数据完整性 | **未验证（1.8.6）** | 最近真实设备证据仍只是 v1.8.3 只读；1.8.6 真机未安装 / 未跑 UI；本轮没有动负责人真机或真实账本。 | P6。 |
| 13 | StoreKit Sandbox 购买 / 恢复 / 退款 / 离线 / 不可用 | **未验证真实；当前不售卖** | StoreKit Testing 5 项通过；真实 Sandbox 未做；当前没有商品 / 购买 UI；D-02 保留基础设施，D-05 价格只是目标。不再展示可购买但无确定权益的商品。 | 仅在批准 Pro 候选并完成后，P5 做真实 Sandbox；否则本项不适用。 |
| 14 | 中国大陆 ICP / 合规 | **未验证；并行** | 没有 ICP / 2026 App 合规证据。D-08：并行确认，不阻塞其他地区研发。官方页面：Apple 要求“部分 App”有效 ICP；中国互联网协会 FAQ：单机不联网 APP 无需核准。App 有 StoreKit / 可选 iCloud，适用性需确认。 | 独立并行：负责人向 Apple / 接入方确认；未确认不勾大陆。 |
| 15 | 欧盟 DSA | **未验证；后续** | D-09 后续单独处理；没有 EU 分发。官方：即使不在 EU 分发也需声明 trader status，IAP 等是因素。 | P7 / 后续；不阻塞 P2–P4。 |
| 16 | 开源协议与品牌保护 | **部分** | MIT LICENSE 存在；无商标注册 / 商标政策；D-06 已确认 A 一粒 / TallySeed 为首选，待核验，暂不更名。正式商标检索未完成。 | 独立品牌核验；不阻塞代码。 |
| 17 | App Store 审核与隐私声明 | **部分** | `PrivacyInfo.xcprivacy` 已声明 UserDefaults / CA92.1、无追踪；隐私标签建议「不收集数据」文档存在；审核备注 / 元数据为 1.8.5 旧稿，App 内隐私链接缺（#5）。 | P3 / P7 更新文案与审核；本轮不提交。 |

**P1 明确不做（留待后续）**：CSV UI、安全副本回滚 UI、备份提醒、帮助反馈、繁体中文完整实现、品牌更名、新增 Pro 功能、打赏、分群、App Store 提交。这些未做不构成 P1 失败，但导致当前仍是 NO-GO。

## 3. 当前阻断上架的 P0/P1 后事项（建议）

- `P1` 的核心要求已满足；没有待移除的旧收费门禁。**但还不能上架**：P2/P3 的已确认免费能力仍未做，隐私 / 支持入口缺失；D-12 的 CSV / 模板 / 提醒等。
- 真实设备 / 真实 Sandbox / 正式 App Store 提交 / 地区合规尚未完成。
- 目前没有可售 Pro 权益；**不要为了收费而阻塞首发**，也不要上线空商品。
- 下一阶段建议：先 P2（CSV、安全副本回滚、备份提醒）；P3（隐私 / 支持 / 本地化）可并行；P4 等负责人决定。

## 4. 官方依据（读取于 2026-12-20；会变化，提交前重查）

| 来源 | 本轮用到的要点 |
| --- | --- |
| [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) | 2.3.1 功能说明真实；2.3.2 有 IAP 时商店说明 / 截图明确披露；3.1.1 解锁功能须用 IAP 并提供恢复；**5.1.1(i) 要求 App Store Connect 与 App 内都提供便捷隐私政策链接**。 |
| [App privacy details](https://developer.apple.com/app-store/app-privacy-details/) | "collect" 的定义；App Privacy 答案要与实际代码 / SDK 一致。 |
| [App and compliance information](https://developer.apple.com/help/app-store-connect/reference/app-information/app-and-compliance-information) | 中国大陆：MIIT 要求“部分 App”有效 ICP；还包括 AI / 安全评估等受监管功能字段。 |
| [View China mainland compliance information](https://developer.apple.com/help/app-store-connect/manage-compliance-information/view-china-mainland-compliance-information) | 2026 年中国大陆受监管功能 / AI 生成合成 / 安全评估的声明入口；当前 App 没有这些功能，按实际作答。 |
| [MIIT 备案通知解读](https://www.miit.gov.cn/jgsj/xgj/hlwgl/art/2023/art_564bf0759d7e41d5b4aa8ce4996b9e84.html) | 境内从事互联网信息服务的 APP 须备案；未备案不得获得网络接入、分发、预置。 |
| [中国互联网协会：无需核准的情形](https://www.isc.org.cn/article/17570944022605824.html) | 2026-01-07 FAQ：“单机不联网的 APP、小程序无需核准。”这是 FAQ，非本 App 的适用决定；本 App 有 StoreKit / 可选 iCloud 与文件备份，需向 Apple / 接入方确认。 |
| [EU DSA trader requirements](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements) | 在 EU 分发的 trader 需验证 / 公开地址、电话、邮箱；即使不分发 EU 也要声明 trader status。IAP 收入、商业推广、VAT 等是交易者自评因素。 |
| [Screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications) | 目前 iPhone 至少一张 “iPhone with Dynamic Island (medium display)” 截图。 |
| [Localize app information](https://developer.apple.com/help/app-store-connect/manage-app-information/localize-app-information) | 新增语言的截图 / 属性默认沿用主语言（描述、关键词除外）；本地化需逐一核对。 |

**边界**：没有法律意见；没有向 Apple 支持提交 ICP 适用咨询；没有实际操作 App Store Connect；没有完成商标代理检索。上述为公开官方页面阅读结果，日期有限。

## 5. 发布门槛（更新）

当前仍 **NO-GO**；至少：
- 负责人同意进入下阶段并完成 P2 / P3 必要项；
- App 内隐私政策、帮助 / 反馈、支持邮箱可达；无账号且不自动附账本；
- 安全副本可回滚、备份提醒 / CSV 如 D-12 纳入首发的已实现；
- 语言 / 地区本地化 / 截图 / 商店素材在批准后同步；**Pro 说明不再把免费功能列作 Pro**；
- 真机覆盖升级 / 全新安装 / 数据完整性 / 自动备份 / 应用锁验收；如果售卖 Pro（仅在 P4 后）真实 Sandbox 全矩阵；
- 地区合规由负责人按 D-08 / D-09 确认；不把品牌、ICP、DSA 当作所有地区的研发前置；
- App Store Connect 记录 / 协议 / 税务 / 银行 / 审核由负责人完成。

## 6. 证据索引

- `PersonalLedger/Domain/FeatureAccess.swift`：集中权限表；当前所有旧门禁 `.everyone`。
- `PersonalLedger/Services/ProStore.swift`、`Resources/LedgerPro.storekit`：保留的 StoreKit 基础设施。
- `PersonalLedger/Features/Settings/ProUpgradeView.swift`：改为不可购买的 Pro 计划页。
- `PersonalLedger/Services/AutoBackupController.swift`：不再用购买权益，只在集中 feature closure 下工作；自动备份设置 / 5-10-20 保留一致。
- `PersonalLedger/Features/Data/RestoreConfirmSheet.swift`：范围恢复不再有 Pro 阻断；合并可选 / 冲突策略仍存在。
- `PersonalLedgerTests/FeatureAccessPolicyTests.swift`、`AutoBackupAndAppLockTests.swift`、`BackupScopeV15Tests.swift`、`ProStoreTests.swift`。
- 历史清单 [release-checklist-v1.8.5.zh-CN.md](../release-checklist-v1.8.5.zh-CN.md) 描述的是 P1 前；以本文件与代码为准。
