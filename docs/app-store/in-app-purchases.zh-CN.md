# 内购商品设置表 — 账页 Pro

> [English](in-app-purchases.md) · 为 1.8.5 (Build 18) 整理于 2026-12-20 · **一个非消耗型商品**
>
> 本文取代旧的四档消耗型打赏表。四个打赏商品从未在 App Store Connect 创建，App 也不再引用它们。

## 变更决定

App 是**免费下载**。核心记账保持免费：单页记一笔、明细、搜索、收支趋势与分类统计、手动多币种、完整 JSON 备份与完整替换恢复、应用锁、语言与外观。

**账页 Pro** 是一个可选、**非消耗型、一次买断**的 App 内购买，**不是订阅**；只解锁便捷功能：自动备份、范围备份与选择性合并、自定义分类图标、顶部指标自定义。改文案或代码时都要维持这条边界。

## 商品 ID 必须完全一致

| 字段 | 值 |
| --- | --- |
| 商品 ID | `com.personalledger.ios.pro` |
| 类型 | **非消耗型（Non-Consumable）** |
| 参考名称 | Ledger Pro |
| en-US 显示名 | Ledger Pro |
| zh-Hans 显示名 | 账页 Pro |
| en-US 描述 | One-time purchase for automatic backup, scoped backup and merge, custom category icons and headline-metric customisation. Not a subscription. |
| zh-Hans 描述 | 一次购买，解锁自动备份、范围备份与合并、自定义分类图标和顶部指标自定义。不是订阅。 |

商品 ID 存在 `Info.plist` 的 `ProProductID`（以及 `ProStore.swift` 里的 `LedgerProConfiguration.fallbackProductID`）。`PersonalLedger/Resources/LedgerPro.storekit` 只是本地 StoreKit Testing 配置，不会创建 App Store Connect 商品。它当前用 28.00 的测试价格，**这不是定价承诺**；正式价格在 App Store Connect 设置（之前建议可把人民币约 ¥28 / 美元约 $3.99 作为一次性买断的起点，由你决定）。

## App Store Connect 设置

1. 如尚未完成，先填好付费 App 协议、税务和收款信息。App 虽然免费下载，但有付费 IAP，所以这些仍然需要。
2. App 记录 → **App 内购买项目 → +**。类型选**非消耗型**，填上面的准确商品 ID、参考名称和价格。
3. 补 zh-Hans 与 en-US 本地化（显示名与描述）。
4. 给所有销售 App 的店面设置可用范围——计划包含中国大陆、美国、加拿大、英国 / 欧盟各店面、香港、台湾、日本，以及 App 可用的其他国家或地区。免费 App 可以在某个店面上架而不提供 IAP；如果你希望该店面的用户也能买 Ledger Pro，就把该店面选中。
5. 提交 1.8.5 时，把 **Ledger Pro** 加入版本的“App 内购买项目与订阅”区。新 IAP 随 App 版本一起审核。
6. 在 **用户和访问 → Sandbox → 测试员**（以当前 App Store Connect 路径为准）创建 Sandbox 测试员。用专用测试账号，不要把真实 Apple 账户凭据写进仓库或问题报告。

## 实现约定

- `ProStore` 在启动时读取 `Transaction.currentEntitlements` 并观察 `Transaction.updates`；只有打开账页 Pro 页面时才加载商品（`Product.products`）。
- 购买用 StoreKit 2 的 `Product.purchase()`；成功后结束已验证的交易，刷新当前权益。
- 可见的**恢复购买**按钮调用 `AppStore.sync()`；免费用户（包括重装后）必须一直能看到这个按钮。
- 不要把 UserDefaults 布尔值当作权益来源；StoreKit 当前权益才是事实来源。只有 DEBUG UI 测试 App 有 `-proUnlocked YES` 的覆盖。
- 退款 / 撤销通过 `Transaction.updates` 到达；权益消失后要刷新并重新隐藏 Pro 功能。
- 自动备份在 `AutoBackupController` 里检查权益闭包；没有权益时，启用、延迟快照、前台 / 后台触发和手动备份都不会执行。
- 上锁的 UI 入口：数据管理 → 自动备份；数据管理 → 自定义备份；恢复确认页 → 选择性合并；分类编辑 → 相册图标；我的 → 自定义顶部指标。保持免费：完整 JSON 导出、完整替换恢复、系统分类图标、默认顶部指标。

## 验收矩阵（TestFlight 前的真机 + Sandbox）

| 场景 | 操作 | 当前 App 的预期 |
| --- | --- | --- |
| 读取商品 | 用有效 Sandbox 账号、商品就绪时打开「我的 → 账页 Pro」（关于页也有入口） | 显示一个商品：ID `com.personalledger.ios.pro`，本地化名称 / 描述和店面价格。 |
| 购买成功 | 点「购买 Pro」并在 Sandbox 确认 | 显示「账页 Pro 已解锁」；Pro 门禁消失；**核心免费功能仍免费**；重启 App 仍保持 Pro。 |
| 取消 | 打开购买确认页后取消 | 仍为免费；不显示成功；App 正常可用。 |
| 失败 | 本地用可复现的 StoreKit 错误（如模拟 `productUnavailable`）；真机 Sandbox 断网只能作为较弱替代 | 显示错误、不解锁；记录实际情况。 |
| 重装后恢复 | 仅在测试设备删除 / 重装 App，在同一 Apple 账户下打开「账页 Pro → 恢复购买」 | Pro 恢复；不需要再次购买。 |
| 没有可恢复购买 | 没有买过 Pro 的 Sandbox 账号点「恢复购买」 | 显示「没有找到可恢复的购买。」；仍为免费。 |
| 商品不可用 | App Store 店面不提供该商品；或本地 StoreKit Testing 没有匹配商品 | 显示「当前 App Store 地区没有返回可用的 Pro 商品，不影响任何功能。」；免费功能正常。 |
| 免费核心 | 未购买 Pro | 记一笔、明细、搜索、趋势、分类统计、手动多币种、完整 JSON 导出 / 完整替换恢复、应用锁、语言与外观都可用。 |

现有单元测试使用 **StoreKit Testing**，不是 App Store Connect Sandbox：`ProStoreTests` 验证单个非消耗型商品、购买解锁、新 Store 读取权益、模拟失败、取消状态和店面显示价格变化；它们**不能证明真实 Sandbox 购买成功**。请在发布清单记录真机 Sandbox 结果：设备系统版本、构建、店面、测试账号类型（不要记账号本身），并留截图或日志。

## 不要做

- 不要创建旧的四档打赏商品，也不要用旧 ID。
- 不要加订阅、非消耗型打赏、广告、外部支付链接，或把核心功能 / 数据可携带性锁进 Pro。
- 商品 ID 一旦提交不要改；`Info.plist`、本地 `.storekit` 和 App Store Connect 必须一致。
- 不要把真实 Sandbox 凭据、Apple 账户资料、设备标识或收据放进仓库。
