# 账页 / Ledger 1.8.5 (Build 18)

> **历史记录：v1.8.5 的 Pro 门禁未经负责人批准，已由 1.8.6 P1 修正为现有功能全部免费。** 本页仅保留历史改动，不再代表当前行为。见[产品章程](product/PRODUCT.md)与[工程差异审计](product/ENGINEERING-AUDIT.md)。

**状态：发布准备版本。App Store / TestFlight 尚未上架。** 这个 GitHub Release 只记录源码、文档与验证状态，不附带可安装的 iOS 包。

## 简体中文

1.8.5 把原来的四个消耗型打赏（从未在 App Store Connect 创建）换成一个**非消耗型「账页 Pro」一次买断**；不是订阅。

- **免费下载，核心功能免费**：单页记一笔、明细、搜索、收支趋势、分类统计、手动多币种、完整 JSON 导出与完整替换恢复、应用锁、语言与外观。
- **账页 Pro 一次买断**（`com.personalledger.ios.pro`）：解锁自动备份、范围备份与选择性合并、自定义分类图标、顶部指标自定义。查看和导出数据、安全功能不上锁。
- **StoreKit 权益与恢复**：`ProStore` 读取 `Transaction.currentEntitlements` 并监听 `Transaction.updates`；购买成功、取消、失败、商品不可用和恢复购买都有界面；重装后用同一 Apple 账户恢复。非 Pro 时自动备份控制器也不会在后台写入。
- **更新文案与合规材料**：关于页、隐私政策、支持页、商店元数据、审核备注、IAP 设置表和发布清单均改为 Pro 模型；Localizable 与 fallback 补了英文文案。
- **验证**：模拟器 **110 个单元测试 + 47 个 UI 测试**通过；新增 `ProStoreTests`、自动备份权益门禁测试和免费版 Pro 门禁 UI 测试。版本 **1.8.5 (Build 18)**，schema 仍为 v7；`v1.8.4` / `v1.8.3` tag 未移动。

仍未验证：1.8.5 真机覆盖升级 / 全新安装 / 免费门禁 / Pro 购买与恢复 / 自动备份 / Face ID，真实 App Store Connect / StoreKit Sandbox 购买，App Store 审核，以及中国大陆 ICP 需求确认和 2026 App 合规声明。

发布前必读：[v1.8.5 发布清单](https://github.com/skago/personal-ledger/blob/main/docs/release-checklist-v1.8.5.zh-CN.md) · [内购设置表](https://github.com/skago/personal-ledger/blob/main/docs/app-store/in-app-purchases.zh-CN.md) · [更新日志](https://github.com/skago/personal-ledger/blob/main/CHANGELOG.zh-CN.md)

## English

1.8.5 replaces the four consumable tips (never created in App Store Connect) with one **non-consumable, one-time Ledger Pro purchase** — not a subscription.

- **Free download, free core**: one-page entry, ledger, search, income/expense trend, category charts, manual multi-currency, full JSON export and full-replace restore, App Lock, language and appearance.
- **One-time Ledger Pro** (`com.personalledger.ios.pro`) unlocks automatic backup, scoped backup and selective merge, custom category icons and headline-metric customization. Viewing, exporting and security features are not locked.
- **StoreKit entitlement and restore**: `ProStore` reads `Transaction.currentEntitlements` and watches `Transaction.updates`; purchase success, cancel, failure, product unavailable and Restore Purchases all have UI; reinstall restores with the same Apple Account. The automatic-backup controller refuses background writes without the entitlement.
- **Updated copy and compliance material**: About, privacy policy, support, store metadata, Review notes, IAP setup sheet and release checklist describe the Pro model; Localizable and the fallback gained English copy.
- **Verification**: simulator **110 unit tests + 47 UI tests** pass; added `ProStoreTests`, an automatic-backup entitlement-gate test and a free-plan Pro-gate UI test. Version **1.8.5 (Build 18)**, schema remains v7; the `v1.8.4` / `v1.8.3` tags were not moved.

Still unverified: real-device 1.8.5 upgrade / fresh install / free gates / Pro purchase and restore / automatic backup / Face ID, real App Store Connect / StoreKit Sandbox purchases, App Store review, plus the Mainland China ICP requirement and the 2026 App compliance declaration.

Read before release: [v1.8.5 release checklist](https://github.com/skago/personal-ledger/blob/main/docs/release-checklist-v1.8.5.md) · [IAP setup sheet](https://github.com/skago/personal-ledger/blob/main/docs/app-store/in-app-purchases.md) · [Changelog](https://github.com/skago/personal-ledger/blob/main/CHANGELOG.md)
