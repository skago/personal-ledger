# 文档

> **P0–P3 已关闭，当前为 1.8.8：现有功能全部免费；Pro 暂未开放购买。P4.0 / P4.0.1 已通过独立审核；P4.1.1 已通过独立审核；P4.1.2 月度回顾正式界面已实现并等待独立审核；P4.1.3 质量 / 三语 / 隐私 / 完整回归收口已完成并等待独立审核。** 详见 [P4.1.2 UI 实现](product/P4.1.2-UI-IMPLEMENTATION.md)、[测试报告](product/P4.1.2-TEST-REPORT.md)、[截图索引](product/P4.1.2-SCREENSHOT-INDEX.md)、[P4.1.1 数据引擎](product/P4.1.1-DATA-ENGINE.md)、[P4.1 实施计划](product/P4.1-IMPLEMENTATION-PLAN.md)、[P4.0.1 审核修复](product/P4.0.1-REVIEW-FIX.md)、[P2 数据安全报告](product/P2-DATA-SAFETY.md)、[P3 本地化与支持报告](product/P3-LOCALIZATION-SUPPORT.md)、[P4.0 决策记录](product/P4.0-DECISIONS.md)、[产品章程](product/PRODUCT.md)与[工程差异审计](product/ENGINEERING-AUDIT.md)。

> [English](README.md) · **简体中文**

- [产品规划（负责人决定已记录，P0–P2 已实施）](product/PRODUCT.md)：产品章程、商业模式、品牌、P0–P8 路线图、发布审计、运营与工程差异审计。
- [P2 数据安全交付报告](product/P2-DATA-SAFETY.md) · [P2.5 审核修复](product/P2.5-REVIEW-FIX.md) · [P2.6 CSV 列数守卫](product/P2.6-CSV-COLUMN-GUARD.md) · [P2 数据界面截图](screenshots/p2-data-safety/)
- [P3 本地化与支持](product/P3-LOCALIZATION-SUPPORT.md) · [P3.6 无障碍与文案收尾](product/P3.6-UX-REVIEW-FIX.md) · [本地化覆盖与残留](product/P3-LOCALIZATION-COVERAGE.md) · [三语验收矩阵](product/P3-TRILINGUAL-ACCEPTANCE-MATRIX.md) · [P3 截图索引](product/P3-SCREENSHOT-INDEX.md) · [测试结果](product/P3-TEST-RESULTS.md) · [历史数据兼容](product/P3-HISTORICAL-COMPATIBILITY.md)
- **[P4.0.1 个人财务回顾 — 唯一推荐设计](product/P4.0.1-REVIEW-FIX.md)**：[P4.1 实施计划](product/P4.1-IMPLEMENTATION-PLAN.md) · [决策记录](product/P4.0-DECISIONS.md) · [指标规范](product/P4.0-METRICS-SPEC.md) · [技术方案](product/P4.0-TECHNICAL-PLAN.md) · [可交互原型](prototypes/p4-financial-review/index.html) · [原型使用说明](prototypes/p4-financial-review/README.md) · [当前截图索引](product/P4.0.1-SCREENSHOT-INDEX.md) · [P4.0 A/B 历史截图](product/P4.0-SCREENSHOT-INDEX.md)。[旧 P4 候选预研](product/P4-FEATURE-ASSESSMENT.md) 保留为历史。
- **P4.1.1 月度财务回顾数据与计算**：[数据引擎契约](product/P4.1.1-DATA-ENGINE.md) · [测试与性能报告](product/P4.1.1-TEST-REPORT.md)。只读 SQLite 查询 + 纯规则。
- **P4.1.3 月度回顾质量收口**：[质量报告](product/P4.1.3-QUALITY-REPORT.md) · [测试报告](product/P4.1.3-TEST-REPORT.md) · [性能报告](product/P4.1.3-PERFORMANCE-REPORT.md) · [截图索引](product/P4.1.3-SCREENSHOT-INDEX.md) · [P7 发布准备](product/P7-RELEASE-READINESS.md) · [P7 负责人行动](product/P7-OWNER-ACTIONS.md) · [审核修复报告](product/P4.1.3-REVIEW-FIX.md)。
- **P4.1.2 月度财务回顾正式界面**：[实现说明](product/P4.1.2-UI-IMPLEMENTATION.md) · [测试报告](product/P4.1.2-TEST-REPORT.md) · [截图索引](product/P4.1.2-SCREENSHOT-INDEX.md)。正式 SwiftUI 页面、两个入口、相关账单追溯、隐私与刷新状态。
- [公开隐私政策](privacy/zh-Hans/index.md) · [公开支持页面](support/zh-Hans/index.md)
- [App Store 提交材料](app-store/README.zh-CN.md)
- [当前发布审计（1.8.7 P2 后）](product/RELEASE.md) · [v1.8.5 历史发布清单](release-checklist-v1.8.5.zh-CN.md)
- [推广素材包](marketing/README.zh-CN.md)
- [当前 App Store 截图（1.8.6 UI；P2 数据界面另列）](screenshots/app-store/) · [P2 数据界面截图](screenshots/p2-data-safety/) · [V1.3 历史动图](screenshots/feature-tour.gif)
- [自动备份与应用锁](auto-backup-and-app-lock.zh-CN.md)
- [自定义备份与合并恢复](custom-backup-and-merge-restore.zh-CN.md)
- [V1.6 性能与用户体验优化报告](performance-and-ux-report-v1.6.zh-CN.md)
- [开发与测试公共规范](development-testing-conventions.zh-CN.md)
- [V1.6.1 真机验收报告](v1.6.1-device-acceptance-report.zh-CN.md)
- [V1.7.0 记账优先的首页与记一笔](v1.7.0-bookkeeping-first-ui.zh-CN.md)
- [V1.7.1 单页快捷记账](v1.7.1-one-page-entry.zh-CN.md)
- [架构与维护者地图](../ARCHITECTURE.zh-CN.md)
- [UX 交互规格 V1.3](ux-interaction-spec-v1.3.zh-CN.md) — 截至 V1.3 的完整交互规则；v1.4 / v1.5 新增见上面的说明
- [UX 交互规格 V1.2](ux-interaction-spec-v1.2.zh-CN.md) — 上一版，历史保留
- [更新日志](../CHANGELOG.zh-CN.md)
- [贡献指南](../CONTRIBUTING.zh-CN.md)
- [安全策略](../SECURITY.zh-CN.md)

旧的实现交付报告与签名构建产物有意不包含在这个公开仓库中。
