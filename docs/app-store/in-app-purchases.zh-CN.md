# 内购商品设置表

> [English](in-app-purchases.md) · 整理于 2026-12-20 · 四档消耗型打赏

本 App **没有订阅，也没有解锁型非消耗商品**。四个商品都是**消耗型**打赏，不解锁任何功能。Xcode 的本地 StoreKit 配置（`PersonalLedger/Resources/TipTiers.storekit`）只用于 StoreKit Testing；它不会在 App Store Connect 创建商品。

## 商品 ID 必须完全一致

`Info.plist` → `TipProductIDs`（`TippingConfiguration.fallbackProductIDs` 里也有同一列表）按显示顺序包含：

| 商品 ID | 类型 | 参考名称 | en-US 显示名 | zh-Hans 显示名 |
| --- | --- | --- | --- | --- |
| `coffee.small` | 消耗型 | Coffee Small | Buy me a coffee | 一杯咖啡 |
| `coffee.medium` | 消耗型 | Coffee Medium | Two cups of coffee | 两杯咖啡 |
| `coffee.large` | 消耗型 | Coffee Large | Three cups of coffee | 三杯咖啡 |
| `coffee.support` | 消耗型 | Coffee Support | Support development | 支持开发 |

中英文描述可用：`打赏完全自愿，不会解锁任何功能。` / “A voluntary [small/medium/large/ongoing-support] tip. It unlocks nothing.”。App 显示 StoreKit 返回的本地化商品名、描述和显示价格；UI 里不硬编码人民币金额。

本地测试配置的显示价格是 CNY 6 / 18 / 30 / 68；这只是 StoreKit Testing 的价格，不是定价承诺。实际价格档位在 App Store Connect 决定；商店元数据里不要写价格。

## App Store Connect 设置

1. 如尚未完成，先填好付费 App 协议、税务和收款信息。账户 / 商品资料无效时，Sandbox 无法正常测内购。
2. App 记录 → **App 内购买项目 → +**。类型选**消耗型**，填表里的准确商品 ID、参考名称和价格。四个都要建。
3. 分别补 zh-Hans 与 en-US 本地化（显示名与描述）。用户的业务数据不翻译。
4. 设置销售范围，确认每个商品可售 / 可测试。商品缺元数据或等待审核时，StoreKit Sandbox 可能不返回它。
5. 提交 1.8.4 时，把**四个内购项目都加入**版本的“App 内购买项目与订阅”区。新商品随 App 版本一起审核。
6. 在 **用户和访问 → Sandbox → 测试员**（以当前 App Store Connect 路径为准）创建 Sandbox 测试员。使用专用测试账号，不要把开发者个人 Apple 账户凭据写进仓库或问题报告。

## 验收矩阵（TestFlight 前的真机 + Sandbox）

| 场景 | 操作 | 当前 App 的预期 |
| --- | --- | --- |
| 四个商品都能读取 | 我的 → 关于账页 → 查看打赏档位，Sandbox 账号正常且商品就绪 | 按配置顺序显示四个商品和本地化名称、店面价格；证据中记录 `coffee.small`、`coffee.medium`、`coffee.large`、`coffee.support`。 |
| 四个商品逐个购买成功 | 通过 App Store 确认页购买每一档 | 显示感谢：`谢谢你的支持！打赏已收到，不会解锁任何额外功能。`；交易完成；消耗型允许再次购买；没有任何功能因为打赏状态被锁定或解锁。 |
| 取消 | 打开购买确认页后取消 | 不显示感谢，不显示错误；App 仍可正常使用。 |
| 失败 | 优先用可复现的 StoreKit 错误（例如配置模拟 `productUnavailable`）。真机 Sandbox 上只能用断网等较弱替代。 | 显示 `购买失败：…`（或既有本地化错误），不显示感谢。把具体操作与结果记清。 |
| 商品未配置 | 在 StoreKit 返回空列表的构建 / 店面（商品尚未就绪，或当前店面不可用）。本地可用 StoreKit Testing 配置模拟。 | 显示 `当前 App Store 地区没有返回可用的打赏项目，不影响任何功能。`，其他功能正常。不要为了这个测试去改线上商品 ID。 |

现有单元测试用的是 **StoreKit Testing**，不是 App Store Connect Sandbox：覆盖四商品读取、成功购买与创建交易、模拟失败错误分支、取消状态和不同店面显示价格。它们**不能证明真实 Sandbox 购买成功**。请在发布清单里记录真机 Sandbox 结果：设备系统版本、App 构建、店面、测试账号类型（不要记账号本身），并留存截图或日志。

## 不要做

- 不要加订阅、非消耗型解锁、广告、外部支付链接或“打赏解锁某功能”。
- 商品 ID 一旦提交并被使用，不要改；`Info.plist` 与 App Store Connect 必须始终一致。
- 不要把真实 Sandbox 凭据、Apple 账户资料、设备标识或收据放进仓库。
