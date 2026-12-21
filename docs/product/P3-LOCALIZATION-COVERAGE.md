# P3 本地化覆盖与残留

> 对应版本 `1.8.8 (21)` / schema v7。此文件区分「已覆盖的界面字符串」「不会自动翻译的用户数据」「机器辅助但尚待母语者审读的文案」。**P3.6 更新**：catalog 为 1,533 个源键；entries 中新增了文案审计、英文 count-neutral 改写、分类编辑器提示与备份提醒帮助主题；演示数据的本地化取舍见 [P3.6](P3.6-UX-REVIEW-FIX.md)。

## 1. String Catalog 覆盖

| 指标 | 数量 |
| --- | ---: |
| `Localizable.xcstrings` 源键（sourceLanguage `zh-Hans`） | 1,533 |
| 有 English `stringUnit` 的键 | 1,533（100%） |
| 有 `zh-Hant` `stringUnit` 的键 | 1,533（100%） |
| 中文源键 | 1,517 |
| 非中文技术 / 符号键 | 16 |
| 含 `%arg` 的动态模板键 | 233 |
| 上一版 `1.8.7` 的键 | 1,079（en 1,079） |
| P3 新增 SwiftUI 键 | 51 |
| 从潜在运行时字符串补齐的中文键 | 383（P3 baseline） |

覆盖不是只数 SwiftUI 字面量：P3 baseline `xcstringstool extract --SwiftUI` 找到 51 个新增键，再从源代码潜在运行时字符串补上 383 个。P3.6 又新增 20 个源键（新的 CSV / 帮助 / 分类编辑器 / 备份提醒文案）并替换若干技术术语源键；对最终版本重新抽取后，SwiftUI 抽取的 490 个键都存在于 catalog。最终 `en` 与 `zh-Hant` 各有 1,533 条，无空值。English fallback 与 Hant fallback 的 JSON 均有 1,533 条（英文 fallback 此前 1,079 条）。

## 2. 动态字符串和模板匹配

- 233 个带 `%arg` 的键全部有 `en` 与 `zh-Hant`；对每个值比较源键与译文中的 `%arg` 数量，0 个不一致。P3.6 的 `P36LocalizationAuditTests` 逐条扫描 1,533 个 fallback 值，并用实际填充数值断言新 CSV 文案的参数顺序；没有 `%argth` / `%argst`。
- `L10n` 按当前语言选择 exact → fallback → template 路径，支持首 / 尾占位符；相邻占位符歧义时不强行推断。
- 运行时模板先按字面上下文长度、再按键长度排序：修复了通用 `%arg %arg` 匹配「共 18 笔」「4 个子分类」时随机泄漏源中文的问题（永久回归断言在 `P3LocalizationTests`）。
- 63 处旧 `Text("...\(...)")` 插值改为 `Text(L10n.localized(...))`；另修复直接传入 `String` 的导航标题、`Label`、导入指标 / 字段名、图表图例、分类计数、版本号和动态错误消息显示。
- 覆盖的 service-level 示例：CSV 引号 / 列数 / 金额解析错误，XLSX 错误，导入字段映射错误，导入确认计数，备份 / 恢复 / 安全副本错误，分类 / 标签 / 设置错误与动态 toast。

## 3. 数值与格式

- `Locale` 由语言 + 地区组成；US / GB / DE / FR / JP / CN / TW / HK / AU / CA 的 10 个地区用例通过（`en-US` vs `en-DE` 货币格式不同，`en-US` vs `en-GB` 日顺序不同）。
- `DateDisplay` 的非中文格式用 `setLocalizedDateFormatFromTemplate`，不再固定英文日 / 月顺序；Hant 星期名用 `週一`…`週日`，不再用简体星期表。
- 人民币 / 美元 / 日元 / 韩元 / 科威特第纳尔等币种的小数位仍由 `CurrencyCatalog.fractionDigits` 从 Foundation 得，不硬编码；CSV 数值保持点号小数点与 ISO 日期，不本地化。
- **未改**：统计周起始仍固定周一（引擎的既有统计口径）；本轮只做显示/地区格式，不自动切换星期首日。

## 4. 不会自动翻译的「残留」（有意保留）

| 类别 | 例子 / 处理 | 状态 |
| --- | --- | --- |
| 用户输入 / 用户数据 | 商户、备注、用户分类名、用户标签、自定义名称 | 保持原文；不是 UI 文案 |
| 用户改名的预置分类 | ID 命中但名称已不同于种子初值 | 按原文显示，不当系统分类 |
| 同名但不同 ID 的分类 | 用户新建名为「餐饮」的 UUID | 不翻译，按 ID 判断 |
| 种子演示数据 | 真实用户数据永不自动翻译；DEBUG `-seedDemo` 演示商户 / 备注 / tag / merchant preset 在独立库按语言写入 | P3.6 已本地化 English / Hant 演示数据；常规用户账本不经过该表 |
| CSV 导入文件内容 | 真实导入文件的表头是用户 / 第三方数据，不自动翻译；DEBUG 演示 fixture 的 Hant / English 表头用同义词自动映射 | P3.6 Hant / English 表头同名同义词已测；CSV 导出仍稳定使用规范中文列名 |
| 许可证正文 | 账页 / GRDB / ZIPFoundation MIT 正文 | 故意保留原始英文 |
| 品牌 / 技术名称 | Ledger、GitHub、GRDB.swift、ZIPFoundation、Pro、English | 不翻译 |
| 无文字符号 / 格式串 | `%arg`、`¥`、`0.00`、`#%arg` 等 | 可能三语相同 |

`en` 有 14 个值等于源键，均为符号 / 数字 / English 等非普通句子；`zh-Hant` 有 158 个值等于源键（多数简繁同形，如「收入」「支出」「日期」或技术字符串）。这些不是未翻译的页面句子。归类与核查仍建议母语审读。

## 5. 已知剩余与建议

1. **母语者全量审读待做**：约 1,533 条中的长尾服务错误 / 帮助正文仍以机器辅助 + 术语表为主；P3.6 已修正 `%argth`、`Feedback`、dynamic count 与主要技术词，高流量界面 / 帮助标题 / 正文已人工检查，但不能把条目覆盖 100% 等同语言质量验收 100%。
2. **新增 zh-Hant 公开页面尚未推送**：本地已加入 `docs/privacy/zh-Hant/` 与 `docs/support/zh-Hant/`，未推送前线上 Hant URL 可能 404；本轮不能宣称线上 200，应在推送后的发布检查复核。
3. **真实支持邮箱缺失**：`SupportConfiguration.current.supportEmail == nil`；因此 App 不显示邮箱按钮，不宣称实际邮件路径已验证。D-10 为发布前阻断。
4. **用户数据不是翻译对象**：真实商户 / 备注 / 标签永远不自动翻译；P3.6 只对 DEBUG 且空账本的 `-seedDemo` 按系统语言写隔离演示数据，见 [P3.6](P3.6-UX-REVIEW-FIX.md)。
5. **最大 AccessibilityXL 的紧凑控件**：P3.6 已把 EntryFlow / EntryEditor 的收支、常用分类、4 列分类网格和键盘 / 底部操作做了 AXL 适配并做真实交互；其他页面的长尾设计复核仍在，不声称完整 WCAG / VoiceOver 验收。
6. **旧 App Store 截图 / 元数据**：`docs/screenshots/app-store/` 仍是早期版本素材；本轮新增证据在 `docs/screenshots/v1.8.8/`，未上传或替换 App Store Connect 素材。
