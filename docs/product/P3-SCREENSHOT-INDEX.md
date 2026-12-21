# P3 三语与无障碍截图索引

> 设备：iPhone 17 Pro · iOS 26.5 · 1206 × 2622（402 × 874 pt @3x）· 竖屏。版本 `1.8.8 (21)` · schema v7。
> 全部为真实 App 的 XCUIScreen 截图（`XCUITest` attachment），非合成图；使用隔离 `-seedDemo` 数据和 DEBUG 导入夹具 `p26-duplicate-review.csv`。未使用真实账本 / 真机。
> **P3.6 更新**：三语 48 张、AXL 浅色 / 深色与设备集均由最终 P3.6 代码重跑；演示商户 / 备注 / 标签 / 导入表头已按系统语言准备。修复前后与交互证据见 [P3.6-UX-REVIEW-FIX.md](P3.6-UX-REVIEW-FIX.md)。

## 1. 标准三套（浅色，各 16 张，共 48 张）

根目录：[`docs/screenshots/v1.8.8/`](../screenshots/v1.8.8/)

| 序号 | 页面 | 简体中文 | 繁體中文 | English |
| --- | --- | --- | --- | --- |
| 01 | 首页 / 明细 | [01-home](../screenshots/v1.8.8/zh-Hans/01-home.png) | [01-home](../screenshots/v1.8.8/zh-Hant/01-home.png) | [01-home](../screenshots/v1.8.8/en/01-home.png) |
| 02 | 记一笔 | [02-entry](../screenshots/v1.8.8/zh-Hans/02-entry.png) | [02-entry](../screenshots/v1.8.8/zh-Hant/02-entry.png) | [02-entry](../screenshots/v1.8.8/en/02-entry.png) |
| 03 | 分类选择器 | [03](../screenshots/v1.8.8/zh-Hans/03-category-picker.png) | [03](../screenshots/v1.8.8/zh-Hant/03-category-picker.png) | [03](../screenshots/v1.8.8/en/03-category-picker.png) |
| 04 | 搜索 | [04](../screenshots/v1.8.8/zh-Hans/04-search.png) | [04](../screenshots/v1.8.8/zh-Hant/04-search.png) | [04](../screenshots/v1.8.8/en/04-search.png) |
| 05 | 趋势 / 统计分析 | [05](../screenshots/v1.8.8/zh-Hans/05-trends.png) | [05](../screenshots/v1.8.8/zh-Hant/05-trends.png) | [05](../screenshots/v1.8.8/en/05-trends.png) |
| 06 | 分类统计 | [06](../screenshots/v1.8.8/zh-Hans/06-category-stats.png) | [06](../screenshots/v1.8.8/zh-Hant/06-category-stats.png) | [06](../screenshots/v1.8.8/en/06-category-stats.png) |
| 07 | 我的 | [07](../screenshots/v1.8.8/zh-Hans/07-me.png) | [07](../screenshots/v1.8.8/zh-Hant/07-me.png) | [07](../screenshots/v1.8.8/en/07-me.png) |
| 08 | 分类管理 | [08](../screenshots/v1.8.8/zh-Hans/08-categories.png) | [08](../screenshots/v1.8.8/zh-Hant/08-categories.png) | [08](../screenshots/v1.8.8/en/08-categories.png) |
| 09 | 数据管理 | [09](../screenshots/v1.8.8/zh-Hans/09-data-management.png) | [09](../screenshots/v1.8.8/zh-Hant/09-data-management.png) | [09](../screenshots/v1.8.8/en/09-data-management.png) |
| 10 | 安全副本列表 | [10](../screenshots/v1.8.8/zh-Hans/10-safety-copies.png) | [10](../screenshots/v1.8.8/zh-Hant/10-safety-copies.png) | [10](../screenshots/v1.8.8/en/10-safety-copies.png) |
| 11 | 安全副本详情 | [11](../screenshots/v1.8.8/zh-Hans/11-safety-copy-detail.png) | [11](../screenshots/v1.8.8/zh-Hant/11-safety-copy-detail.png) | [11](../screenshots/v1.8.8/en/11-safety-copy-detail.png) |
| 12 | 帮助与反馈 | [12](../screenshots/v1.8.8/zh-Hans/12-help.png) | [12](../screenshots/v1.8.8/zh-Hant/12-help.png) | [12](../screenshots/v1.8.8/en/12-help.png) |
| 13 | 反馈表单 | [13](../screenshots/v1.8.8/zh-Hans/13-feedback-form.png) | [13](../screenshots/v1.8.8/zh-Hant/13-feedback-form.png) | [13](../screenshots/v1.8.8/en/13-feedback-form.png) |
| 14 | 关于账页 | [14](../screenshots/v1.8.8/zh-Hans/14-about.png) | [14](../screenshots/v1.8.8/zh-Hant/14-about.png) | [14](../screenshots/v1.8.8/en/14-about.png) |
| 15 | CSV 导入字段映射 | [15](../screenshots/v1.8.8/zh-Hans/15-import-mapping.png) | [15](../screenshots/v1.8.8/zh-Hant/15-import-mapping.png) | [15](../screenshots/v1.8.8/en/15-import-mapping.png) |
| 16 | CSV 导入预览 | [16](../screenshots/v1.8.8/zh-Hans/16-import-preview.png) | [16](../screenshots/v1.8.8/zh-Hant/16-import-preview.png) | [16](../screenshots/v1.8.8/en/16-import-preview.png) |

**内容说明**

- 01 首页、02 记一笔、04 搜索、05 趋势、06 分类统计用演示数据；货币和日期随简体 / 繁体 / English 地区适配。
- 02 / 03 / 08 / 06 中的分类显示名是预置分类的本地化显示；存储分类名仍是规范中文（见 [历史数据兼容性](P3-HISTORICAL-COMPATIBILITY.md)）。
- 04 搜索词在 English 为 `Lunch`、简繁为 `午餐`；这是搜索稳定 ID 的本地化名称，不是存储名改写。
- 10 / 11 是隔离 `-seedSafetyBackup` 写入的安全副本，详情页只读显示；未恢复真实账本。
- 12 / 13 帮助与反馈为离线静态内容，没有自动附件；支持邮箱未配置，本截图不包含假邮箱入口。
- 15 / 16 的右侧中文列名（「日期 / 类型 / 原始金额」等）是导入 CSV 文件自身的列头，属于文件数据，English 界面不会偷偷改写它；界面标签、映射说明和预览文案为英文。
- 截图里的商户 / 备注（如「豆浆和包子」「食堂」）是演示 / 用户数据，按设计不翻译。

## 2. 大字与深色（简体，各 16 张，共 32 张）

| 条件 | 目录 | 说明 |
| --- | --- | --- |
| 大字（浅色） | [accessibility-large-text](../screenshots/v1.8.8/accessibility-large-text/) | `UICTContentSizeCategoryAccessibilityXL` 启动参数；16 个页面同顺序、同名文件 |
| 大字 + 深色 | [accessibility-dark-large-text](../screenshots/v1.8.8/accessibility-dark-large-text/) | 系统外观设为 dark（`xcrun simctl ui … appearance dark`），同样 AccessibilityXL；测试后恢复 light |

这两套都覆盖 01–16 的同一顺序。视觉检查发现并修复了首页 hero 三列金额在 AccessibilityXL 下被截断、英文分类磁贴的 `Default` 徽标挤压分类名、分类设置磁贴截断等；大字号 flow 现在用 ISO/正常滚动可达，截图保存了每页。最大字号下少数紧凑分段筛选控件会换行，仍建议设计复核；未发现关键金额 / 分类名丢失。

## 3. 小 / 标准 / 大设备补充集

同一条简体中文 screenshot flow 还在以下设备独立运行通过（iOS 26 simulator；16 张 / 设备）：

- 小设备 [iPhone 16e](../screenshots/v1.8.8/device-iphone16e/)（iOS 26.2，1170 × 2532）。首次启动时顶部有模拟器系统通知「Apple 智能已就绪」，覆盖状态栏 / 页面顶部的一小条通知横幅，不遮住主要页面内容；这是系统 UI，不是 App 文案。
- 标准设备 iPhone 17 Pro：即上面三语集（402 × 874 pt，1206 × 2622）。
- 大设备 [iPhone 17 Pro Max](../screenshots/v1.8.8/device-iphone17promax/)（iOS 26.5，1320 × 2868）。

视觉检查确认三种尺寸无关键金额 / 分类 / 按钮丢失；小设备的状态栏通知是只在补充集出现的系统层提示。标准 + 16e + 17 Pro Max 的截图是同一 P3.6 最终代码、同一 seed 流程。P3.6 真实交互（AXL / XXXL、浅 / 深、小 / 标准屏）见 P3.6 报告；本次 16e / 17 Pro Max 仍仅重跑简体 screenshot flow。

## 4. 复现与归属

- 生成测试：`PersonalLedgerUITests/P3TrilingualScreenshotTests.swift` 的四个方法（zh-Hans / zh-Hant / en / 大字号）。标准三语言和 AccessibilityXL 均通过；大字号 + 深色的独立 run 也通过。
- 结果与时间见 [P3 测试结果](P3-TEST-RESULTS.md)；全量 UI result bundle 为 `.build/verify-v188-ui.xcresult`，截图由 `xcrun xcresulttool export attachments` 导出后按语言与序号规范化名称。
- 这些是 P3 审核证据，不是 App Store Connect 已上传素材；旧 `docs/screenshots/app-store/` 保持历史版本。
