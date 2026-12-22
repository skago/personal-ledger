# 账页 Pro / StoreKit 基础设施与未来内购设置表

> **当前状态（2026-12-20，1.8.8 / P4.1.3 预审）：不售卖 Pro，不在 App Store Connect 创建或提交 IAP 商品。** 现有功能全部免费；当前没有已批准、已实现、已验收的 Pro 专属权益。详见[产品章程](../product/PRODUCT.md)与 [P1 审计](../product/ENGINEERING-AUDIT.md)。
>
> [English](in-app-purchases.md) · 保留的一次性购买模式：D-02；目标价 D-05；Pro 新功能必须单独审批并完成正式发布质量验收（PRODUCT 的 Pro 生命周期）。

## 当前该做什么、不该做什么

- **Do not** 在 App Store Connect 创建 / 提交 `com.personalledger.ios.pro`，不要把旧的四档消耗型商品建回来，不要给 1.8.8 增加 Pro 购买按钮或恢复购买按钮。
- 当前 `1.8.8`：**无 Pro 销售入口**，`ProUpgradeView` 是“Pro 计划 / 暂未开放购买”说明页——没有购买、恢复购买、价格或商品加载。
- 保留的 `ProStore` / `LedgerPro.storekit` / `com.personalledger.ios.pro` 仅用于将来经批准的真实 Pro 权益；目前不得作为收入测算或可售商品的依据。
- 没有创建过任何真实旧打赏或 Pro 商品。本地 StoreKit Testing 的 28.00 只是测试配置，不是正式价格。

## 保留的标识（不要更改）

| 字段 | 保留值 |
| --- | --- |
| Product ID | `com.personalledger.ios.pro` |
| 类型 | **非消耗型 Non-Consumable** |
| 参考名称 | Ledger Pro |
| 显示名 | en-US: Ledger Pro；zh-Hans: 账页 Pro |

- `Info.plist` 的 `ProProductID` 与 `ProStore.swift` 的 fallback 必须一致。
- `PersonalLedger/Resources/LedgerPro.storekit` 只是本地 StoreKit Testing 配置，不创建 App Store Connect 商品。
- **不要为当前 P1 填写 / 发送旧商品描述**。旧文案把自动备份、范围备份合并、自定义图片、顶部指标写成 Pro；这些现在全部免费，已经作废（D-01/D-03/D-04）。
- 未来真实 Pro 商品显示名、描述、价格必须描述当时真正获批且已完成验收的新增权益；不能用“支持开发者”代替明确权益，也不能宣称未完成功能。

## 目标价与售卖条件（尚未生效）

- D-05 目标：中国大陆 **CNY 28**、美国 **USD 3.99**；其他地区后续按 App Store 定价体系确认。正式价以 App Store Connect 设置为准，本轮不设置。
- 售卖前的必要条件：负责人批准该候选 → 开发 / 内部验证 → 正式发布质量验收（G-12）→ 才有真实可售权益；不能使用 TestFlight、测试资格或未完成代码作为 Pro 卖点。
- 只有在上述条件满足后，才按本表创建 IAP、接入购买 / 恢复 UI 并加入版本提交。
- 还要先有真实可售权益、清除旧免费功能的 `.pro` 门禁（当前没有）。合规、ICP、DSA、品牌是独立轨道，不阻塞除其所涉地区外的研发；详见 [ROADMAP](../product/ROADMAP.md)。

## 将来启用时的 App Store Connect 步骤

1. 先确认付费 App 协议、税务、收款信息有效（负责人操作）。
2. App 内购买项目 → + → **非消耗型**，填准确 ID、参考名、价格；本地化名称 / 描述只能描述已批准的 **新增** Pro 权益。
3. 设置可用店面；由负责人决定是否含中国大陆等。未确认 ICP / 地区前不要勾选。
4. 把商品加入对应版本的 In-App Purchases 提交区；创建 Sandbox 测试员。
5. 把实际商品描述、审核备注、隐私 / 支持页面、App 内 Pro 页改为该权益的准确说明；不可再宣传免费功能为 Pro。

## StoreKit 基础设施保留（P1 已实现）

- `ProStore`：非消耗型，`Transaction.currentEntitlements` 判定权益，`Transaction.updates` 监听，`AppStore.sync()` 恢复购买，`Product.purchase()` 及取消 / pending / 失败处理。
- `RootView` 仍启动权益监听，但不再让自动备份或任何现有免费功能等待 StoreKit。
- `ProStoreTests`（StoreKit Testing，5 项）通过：加载单一非消耗商品、购买解锁、fresh 实例恢复权益、失败、取消、店面显示价格；**不是真实 Sandbox**。
- 当前所有现有功能在 `FeatureAccessPolicy` 是 `.everyone`，不依赖上述权益。改回销售前必须新增经批准的 `.pro` 权益并完成验收。

## 将来真实 Silicon / Sandbox 验收矩阵

| 场景 | 预期 |
| --- | --- |
| 商品加载 | 一个 `com.personalledger.ios.pro` 非消耗型，本地化名称 / 描述和店面价格正确 |
| 购买成功 | 解锁获批的新增权益；免费现有功能不变；重启仍为 Pro；不是订阅 |
| 取消 / 失败 / pending / 离线 / 商品不可用 | 各有正确状态，无错误解锁；免费功能不受影响 |
| 重装后恢复 | App Store.sync 后恢复；不重复收费 |
| 未购买者恢复 | 显示没有可恢复购买，仍免费 |
| 退款 / 撤销 | `Transaction.currentEntitlements` + updates 重新读取权益；停止今后 Pro 权益但所有当前免费功能和已有数据照常可用 |
| 免费旧功能 | 自动备份（含 5/10/20）、范围备份 / 合并 / 取回、顶部指标、分类相册图标始终免费，不依赖真实商品 |
| 部分 Pro 分组 | 本轮仅评估，不实现；本地无账号 / 无服务器不能稳定跨设备分组 |

## 不要做

- 不要创建 / 提交 IAP 商品或恢复购买按钮来“占位”；不要展示可购买但无明确权益的商品。
- 不要再把任何现有免费功能重新设为 Pro（D-14）。
- 不要增加订阅、打赏、外部支付链接、广告或非本地服务。
- 不要记录真实 Sandbox 凭据、Apple Account、收据或设备标识于仓库。
