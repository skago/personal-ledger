# P3 三语验收矩阵

> 设备：iPhone 17 Pro · iOS 26.5 · 竖屏 · 浅色（除特别注明）。数据：隔离的 `-seedDemo` 演示数据 + DEBUG 导入夹具；未使用真实账本。
> 版本：`1.8.8 (21)` · schema v7。三种语言分别用系统语言与地区 `zh-Hans / zh_CN`、`zh-Hant / zh_TW`、`en / en_US` 启动。

## 1. 三种语言的 16 个页面

| # | 页面 / 状态 | 简体中文 | 繁體中文 | English |
| --- | --- | --- | --- | --- |
| 01 | 首页 / 明细（summary、筛选、日期分组） | [zh-Hans](../screenshots/v1.8.8/zh-Hans/01-home.png) | [zh-Hant](../screenshots/v1.8.8/zh-Hant/01-home.png) | [en](../screenshots/v1.8.8/en/01-home.png) |
| 02 | 记一笔（金额键盘、分类选择入口） | [02](../screenshots/v1.8.8/zh-Hans/02-entry.png) | [02](../screenshots/v1.8.8/zh-Hant/02-entry.png) | [02](../screenshots/v1.8.8/en/02-entry.png) |
| 03 | 分类选择器（预置一级分类） | [03](../screenshots/v1.8.8/zh-Hans/03-category-picker.png) | [03](../screenshots/v1.8.8/zh-Hant/03-category-picker.png) | [03](../screenshots/v1.8.8/en/03-category-picker.png) |
| 04 | 搜索（关键词 `午餐` / `Lunch`，含筛选栏） | [04](../screenshots/v1.8.8/zh-Hans/04-search.png) | [04](../screenshots/v1.8.8/zh-Hant/04-search.png) | [04](../screenshots/v1.8.8/en/04-search.png) |
| 05 | 趋势 / 统计分析 | [05](../screenshots/v1.8.8/zh-Hans/05-trends.png) | [05](../screenshots/v1.8.8/zh-Hant/05-trends.png) | [05](../screenshots/v1.8.8/en/05-trends.png) |
| 06 | 分类统计（饼图 + 层级 / 范围切换） | [06](../screenshots/v1.8.8/zh-Hans/06-category-stats.png) | [06](../screenshots/v1.8.8/zh-Hant/06-category-stats.png) | [06](../screenshots/v1.8.8/en/06-category-stats.png) |
| 07 | 我的 / Me | [07](../screenshots/v1.8.8/zh-Hans/07-me.png) | [07](../screenshots/v1.8.8/zh-Hant/07-me.png) | [07](../screenshots/v1.8.8/en/07-me.png) |
| 08 | 分类管理（预置分类的显示名） | [08](../screenshots/v1.8.8/zh-Hans/08-categories.png) | [08](../screenshots/v1.8.8/zh-Hant/08-categories.png) | [08](../screenshots/v1.8.8/en/08-categories.png) |
| 09 | 数据管理（概览、提醒、导入 / 导出） | [09](../screenshots/v1.8.8/zh-Hans/09-data-management.png) | [09](../screenshots/v1.8.8/zh-Hant/09-data-management.png) | [09](../screenshots/v1.8.8/en/09-data-management.png) |
| 10 | 安全副本列表 | [10](../screenshots/v1.8.8/zh-Hans/10-safety-copies.png) | [10](../screenshots/v1.8.8/zh-Hant/10-safety-copies.png) | [10](../screenshots/v1.8.8/en/10-safety-copies.png) |
| 11 | 安全副本详情 | [11](../screenshots/v1.8.8/zh-Hans/11-safety-copy-detail.png) | [11](../screenshots/v1.8.8/zh-Hant/11-safety-copy-detail.png) | [11](../screenshots/v1.8.8/en/11-safety-copy-detail.png) |
| 12 | 帮助与反馈（14 个离线主题（P4.1.3 新增第 14 个：月度回顾怎样统计）入口） | [12](../screenshots/v1.8.8/zh-Hans/12-help.png) | [12](../screenshots/v1.8.8/zh-Hant/12-help.png) | [12](../screenshots/v1.8.8/en/12-help.png) |
| 13 | 反馈表单（类型、内容、可选复现信息） | [13](../screenshots/v1.8.8/zh-Hans/13-feedback-form.png) | [13](../screenshots/v1.8.8/zh-Hant/13-feedback-form.png) | [13](../screenshots/v1.8.8/en/13-feedback-form.png) |
| 14 | 关于账页（版本 / 隐私 / 开源许可入口） | [14](../screenshots/v1.8.8/zh-Hans/14-about.png) | [14](../screenshots/v1.8.8/zh-Hant/14-about.png) | [14](../screenshots/v1.8.8/en/14-about.png) |
| 15 | CSV 导入字段映射 | [15](../screenshots/v1.8.8/zh-Hans/15-import-mapping.png) | [15](../screenshots/v1.8.8/zh-Hant/15-import-mapping.png) | [15](../screenshots/v1.8.8/en/15-import-mapping.png) |
| 16 | CSV 导入检查预览（重复 / 冲突逐笔选择） | [16](../screenshots/v1.8.8/zh-Hans/16-import-preview.png) | [16](../screenshots/v1.8.8/zh-Hant/16-import-preview.png) | [16](../screenshots/v1.8.8/en/16-import-preview.png) |

## 2. 功能 / 语言行为矩阵

| 验收点 | zh-Hans | zh-Hant | English | 证据 |
| --- | --- | --- | --- | --- |
| 系统语言跟随 | ✅ | ✅（Hant/TW/HK/MO 解析为 zh-Hant） | ✅ | `AppLanguage` 单元测试；系统语言启动的截图集 |
| 手动切换并立即重建界面 | ✅ | ✅ | ✅ | `testLanguageSettingSwitchesInterfaceImmediately`、`testTraditionalChineseLanguageSwitchChangesPresetDisplayOnly` |
| 预置分类按稳定 ID 显示 | ✅（原文） | ✅ | ✅ | 03 / 06 / 08 截图；`P3LocalizationTests` |
| 用户新建 / 改名 / 同名不同 ID 分类不被改写 | ✅ | ✅ | ✅ | `testPresetCategoryLocalizationIsStableIDBasedAndConservative`；存储名不改 |
| 日期 / 数值 / 货币格式随地区 | ✅（地区独立） | ✅ | ✅（US/GB/DE/…） | `testLanguageAndRegionComposeIndependentlyAcrossLocaleMatrix` |
| 搜索按本地化预置名命中 | ✅ | ✅ | ✅ | 04 截图（Lunch / 午餐）；`testKeywordSearchFindsLocalizedPresetCategoryWithoutChangingStoredName` |
| 分类关键词不会逃出日期 / 类型过滤 | ✅ | ✅ | ✅ | 全量 `TransactionSearchTests` |
| 帮助 14 个离线主题（P4.1.3 新增第 14 个：月度回顾怎样统计） | ✅ | ✅ | ✅ | 12 截图；`testHelpCatalogHasFourteenDistinctOfflineTopics` |
| 反馈无邮箱时显示回退、无死按钮 | ✅ | ✅ | ✅（同一实现） | `testHelpFeedbackAndAboutExposeRealSupportPathsWithoutDeadEmail` |
| 关于页隐私 / 开源 / 第三方许可入口 | ✅ | ✅ | ✅ | 14 截图；同一 UI 测试；`SupportConfiguration` URL 测试 |
| CSV 规范名跨语言稳定 | ✅ | ✅ | ✅ | 全量测试 `testLanguageSwitchDoesNotRewriteStoredCategoryNamesAndCSVKeepsCanonicalNames` |
| 旧备份跨语言往返 | ✅ | ✅ | ✅ | `testBackupMadeInOneLanguageRestoresCanonicalCategoryIdentityInAnotherLanguage` |
| 大字号 / 深色视觉检查 | ✅（P3.6 AXL / XXXL 真实交互，轻 / 深） | ✅（P3.6 AXL / XXXL 真实交互） | ✅（P3.6 AXL / XXXL 真实交互） | [P3.6 报告](P3.6-UX-REVIEW-FIX.md) · [截图索引](P3-SCREENSHOT-INDEX.md) |

## 3. 本轮视觉 / 可用性修正

- **英文分类磁贴溢出**：`Default` 徽标把英文名称挤成 `Entert…` / `Trans…`；修复为名称可换行、徽标单独一行、名称允许缩放到字号。对应 03 截图。
- **大字号关键数字**：`AccessibilityXL` 下首页三列 summary 的数字被截断；改为 accessibility 字号时纵向全宽。首页计数 / 记一笔按钮也改为上下排列，日期标题允许两行。对应 a11y 截图。
- **插值文案没用到译文**：旧 `Text("共 \(n) 笔")` 在英文下仍显示中文；改走显式 `L10n.localized`，修正了 `%arg` 模板优先级。对应修复后的 04 / 05 / 08 / 09 / 16 截图。
- **英文 CSV 映射表头（P3.6 更新）**：P3.6 的 DEBUG 演示 fixture 已按系统语言生成中文 / 繁體 / English 表头；English 与 Hant 均可自动映射，右侧是文件里的本地化列名，不冒充 UI 文案。真实用户 CSV 的原始列名仍按文件显示、不翻译。Screenshot 15 是 P3.6 重跑后的数据。

## 4. 尚未声称通过

- 真机、真实 VoiceOver 逐屏朗读、最大字号之外的辅助功能全量审计。
- 配置真实支持邮箱后的实际 `MFMailComposeViewController` 发送。
- 新增 zh-Hant 公开页面未推送前的线上 200 验证。
- 最大 AccessibilityXL 下若干横向分组控件的换行观感；未发现关键金额 / 分类名丢失，但仍建议设计复核。

