# 发布状态总览（P4.1.3 / P7 预审）

> 2026-12-22 · 基线 `1.8.8 (21)` / schema v7 / bundle `com.personalledger.ios`
> 本文件取代此前 2026-12-20 的 P1 发布审计快照。P1 的历史细节见 git 历史和 [ENGINEERING-AUDIT.md](ENGINEERING-AUDIT.md)；**不要把旧 P1 的结论当成当前结果**。

## 一句话结论

**本地模拟器工程验证通过；公开上架 / TestFlight 仍为 NO-GO，直到负责人完成外部账号、签名、ASC、公开链接与真机事项。** 详细分阶段结论与证据见 [P7-RELEASE-READINESS.md](P7-RELEASE-READINESS.md)，逐项点击清单见 [P7-OWNER-ACTIONS.md](P7-OWNER-ACTIONS.md)。

| 阶段 | 状态 |
| --- | --- |
| 本地模拟器 / 开发自用 | **GO（工程侧）** —— 审核修复后 263 单元 + 88 个 UI 测试方法，P4.1.3 主回归 + 焦点 / 矩阵 / 设备条件批次通过 |
| 负责人真机自用 | **CONDITIONAL** —— 需要 Team / 签名；无真机证据，未动真实账本 |
| TestFlight 内测 | **NO-GO** —— 无签名 Archive / ASC / 上传 |
| App Store Connect 上传 | **NO-GO** —— 无 ASC 记录、协议、隐私问卷、年龄分级或出口合规答复 |
| 正式 App Review | **NO-GO** —— 有待负责人完成的 P1 项（公开链接、签名、真机、支持联系人、三语母语审读） |
| 中国大陆 / 欧盟 | **NOT VERIFIED** —— ICP 适用性、EU DSA trader status 仍未完成 |

## 当前正式事实

- 版本 `1.8.8 (21)`、schema v7、bundle ID、iOS 17 目标、权限文案、StoreKit 商品 ID、依赖版本、签名设置均未变。
- `P4.1.3` 已完成：A1 分页失败状态机 / 手动重试 / 旧期间隔离；A2 可注入 clock + 系统日期通知 + 历史月不重置；A3 大金额 / 长标题 / 小屏 / AXL/XXXL 响应式（3/2/1 列、金额 token 不拆行、相关账单行重排）；B 文案 / 帮助 / 导航回归；C 3 语言 × 3 字号 × 2 主题矩阵、3 设备、故障注入、数据变化与 1k/10k/50k 性能。
- 单元 **263 / 263 通过**；UI **88 个测试方法**分主回归和条件批次通过（原 60 + P4.1.2 14 + P4.1.3 14；审核修复后重跑）。测试报告：[P4.1.3-TEST-REPORT.md](P4.1.3-TEST-REPORT.md)，质量报告：[P4.1.3-QUALITY-REPORT.md](P4.1.3-QUALITY-REPORT.md)，性能：[P4.1.3-PERFORMANCE-REPORT.md](P4.1.3-PERFORMANCE-REPORT.md)。
- 本轮修复一项真实隐私清单漏报：`SafetyBackupStore` 的 `creationDateKey` / `contentModificationDateKey` 需要在 `PrivacyInfo.xcprivacy` 声明 `NSPrivacyAccessedAPICategoryFileTimestamp` / `C617.1`。已补并加测试；其他声明 / “不收集数据” 结论未变。
- 公开站点实测：`privacy/`、`support/` 与 zh-Hans 返回 200 但仍是 **1.8.5 (Build 18)**；**zh-Hant 隐私 / 支持 URL 404**（本地有文件但没 push / 没重新部署 GitHub Pages）。见 P7-01。
- `DEVELOPMENT_TEAM` 为空、`CODE_SIGN_STYLE=Automatic`、无 entitlements 文件；没有签名 Archive，没有上传，没有 TestFlight，没有 ASC 登录，没有 App Store 条目（iTunes lookup 2026-12-22 返回 0）。
- 所有现有功能免费，无 Pro 可售权益，不创建 IAP 商品。不得为“发布完整”擅自启用 Pro 销售、改价格、加权限 / 网络 / 分析。
- 真机、VoiceOver、母语审读、真实 StoreKit Sandbox 与地区合规均**没有本轮证据**。严禁将模拟器结果称为真机 / 正式提交结果。

## 本轮验收文档

- [P4.1.3-QUALITY-REPORT.md](P4.1.3-QUALITY-REPORT.md)
- [P4.1.3-TEST-REPORT.md](P4.1.3-TEST-REPORT.md)
- [P4.1.3-PERFORMANCE-REPORT.md](P4.1.3-PERFORMANCE-REPORT.md)
- [P4.1.3-SCREENSHOT-INDEX.md](P4.1.3-SCREENSHOT-INDEX.md)
- [P7-RELEASE-READINESS.md](P7-RELEASE-READINESS.md) · [P7-OWNER-ACTIONS.md](P7-OWNER-ACTIONS.md)
- [P4.1.2 测试报告](P4.1.2-TEST-REPORT.md) · [P4.1.1 数据引擎](P4.1.1-DATA-ENGINE.md)
- [App Store submission pack](../app-store/README.zh-CN.md)（候选材料，未上传）

## 什么是绝对不能做的

- 不要填写 / 假装已完成的 App Privacy、年龄分级、出口合规或审核提交。
- 不要为了完成上架创建 Pro IAP、收费门禁、分析 SDK、远程服务器或未批准权限。
- 不要把 `zh-Hans` 或英文静态页面的 200 当作“1.8.8 已上线”；要检查页面版本、日期与 zh-Hant 404。
- 不要把历史 P1 / P3 审计快照中的“仍缺失”当作当前状态；那些在 P2 / P3 已关闭。
