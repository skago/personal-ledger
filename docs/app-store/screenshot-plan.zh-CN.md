# App Store 截图计划 — 账页 / Ledger 1.8.8

> **P4.1.3（2026-12-22）：** 请使用新的 [P4.1.3 截图索引](../product/P4.1.3-SCREENSHOT-INDEX.md)（38+ 张本轮图：自然文案、帮助、五种币大金额、AXL/XXXL、小屏设备）；旧 1.8.6 / 1.8.8 文件仅保留为历史。

> **P0/P1 已按负责人 2026-12-20 决定实施（1.8.8）：现有功能全部免费；Pro 暂未开放购买。** 详见[产品章程](../product/PRODUCT.md)与[工程差异审计](../product/ENGINEERING-AUDIT.md)。

> [English](screenshot-plan.md) · 整理于 2026-12-20

## 当前要求（2026-12-20 核对）

Apple 的[截图规格](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications)现在要求至少提供一张 **“iPhone with Dynamic Island (medium display)”** 截图。这一类可接受的竖屏尺寸包括 **1206 × 2622**（iPhone 17 Pro、16 Pro、15 Pro 等）。过去常说的“6.9 英寸”现在属于 large display 类，不再是最低必填类。提交前请再看一次该页面，Apple 会调整截图要求。

- 格式：PNG 或 JPEG，**无 alpha / 透明通道**。
- 数量：每个设备类、每个本地化至少 1 张，最多 10 张。
- 本计划使用：**1206 × 2622**，在 iPhone 17 Pro 模拟器（iOS 26.5）用 App 的隔离 `-uiTesting -seedDemo` 数据截取。
- 不使用设备外框、营销徽章、App Store 奖项、价格或伪造界面。如果以后加标题，必须描述真实界面且不遮挡 App 自己的控件。
- App Store 页面尚未上线，所以截图里不放商店链接。

## 建议上传组（简体中文）

图片在 [`docs/screenshots/app-store/`](../screenshots/app-store/)。它们是 1206×2622 的原始模拟器截图，标题层可选。

| 顺序 | 文件 | 画面 | 可选短标题 |
| ---: | --- | --- | --- |
| 1 | `01-ledger-home.png` | 明细首页：本月汇总与演示账单 | 账本留在本机，一页看清本月 |
| 2 | `02-one-page-entry.png` | 已填分类和金额的「记一笔」 | 常用分类 + 金额键盘，少几步记一笔 |
| 3 | `03-category-pie.png` | 分类统计的可旋转环形图，已选中分类 | 拖动圆环，选中你的分类 |
| 4 | `04-category-bars.png` | 分类统计的条形排行榜 | 分类排行，点一行直达明细 |
| 5 | `05-analytics-trend.png` | 统计分析收支趋势 | 收支趋势和分类统计一起看 |
| 6 | `06-data-management.png` | 数据管理：JSON 导出与备份入口 | 备份由你掌握，不是云同步 |

如第 7–10 张有位置，可选：搜索筛选、自动备份设置、应用锁设置。自动备份、范围备份 / 合并、自定义照片图标、顶部指标自定义现在全部免费，直接使用当前 1.8.8 的免费构建截图即可，不要标注为 Pro。所有现有功能均免费。

### 这些截图刻意不写的内容

不写“云同步”“自动汇率”“AI”“预算”“银行连接”“订阅”“永久免费”。自动备份是写到用户所选文件夹的快照；应用锁是界面门禁，不是数据库加密。

## English (U.S.) 本地化

App Store Connect 允许每种本地化单独上传截图。如果没有英文组，英文页面可能回退使用主语言（简体中文）截图。用同样的六个画面，把 App 语言切到 English（我的 → 语言）后截取即可。演示数据里的默认分类名因为是用户数据仍为中文；不要为了营销去改数据库。

## 截取步骤

1. 只用**隔离**的 UI 测试数据库：`-uiTesting YES -resetStore YES -seedDemo YES -AppleLanguages (zh-Hans) -AppleLocale zh_CN`。不得使用真实账本。
2. 用 iPhone 17 Pro 模拟器，1206×2622。可以设置干净的状态栏（`simctl status_bar … override --time 9:41`），之后清除；不要添加误导性的运营商或通知文字。
3. 运行相关 UI 测试（`PersonalLedgerUITests`），让 XCTest 保存附件，再用 `xcrun xcresulttool export attachments --path <xcresult> --output-path <dir>` 导出，逐张检查。当前图片来自 2026-12-20 的完整 UI 回归。
4. 检查尺寸、无 alpha、无个人数据、关键金额未被截断。不要用旧 V1.3 截图：它们展示 V1.7 前的界面和已废弃的 `+¥` 金额样式。
5. 按上表顺序上传 6 张，再录入本地化商店元数据。

## 旧素材

`docs/screenshots/home-v1.3.png` 与 `docs/screenshots/feature-tour.gif` 是历史 V1.3 素材，不能当作当前 App Store 截图。
