# P3 全量测试结果

> **P3.6 后记**：该表是 P3 当时基线（177 / 56）。P3.6 收尾后最终为 **186 单元 / 60 UI**，详见 [P3.6-UX-REVIEW-FIX.md](P3.6-UX-REVIEW-FIX.md) 第 5 节；本文件的 P3 baseline 数字保留作历史。

> 结果日期：2026-12-21（本地模拟器）。版本 `1.8.8 (21)`，schema v7。仅本地；无真机、无真实 StoreKit 交易、无推送。

## 1. 最终结果

| 测试目标 | 通过 / 失败 | 命令 / 日志 |
| --- | ---: | --- |
| `PersonalLedgerTests` 单元测试 | **177 / 177 通过，0 失败** | `.build/verify-v188-unit.log` |
| `PersonalLedgerUITests` UI 测试 | **56 / 56 通过，0 失败** | `.build/verify-v188-ui.log`、`.build/verify-v188-ui.xcresult` |
| 合计 | **233 / 233 通过，0 失败** | — |

单元测试：iPhone 17 模拟器 / iOS 26.2（设备 id `F37E1A1B-746E-4C29-8F47-0BFA069514E3`），`-testLanguage zh-Hans -testRegion CN`。全量 unit 用时约 31 秒。

UI 测试：iPhone 17 Pro / iOS 26.5（设备 id `DF67A5A8-CF8D-4470-952F-F14C33D08C61`），`-only-testing:PersonalLedgerUITests`，`-testLanguage zh-Hans -testRegion CN`。全量 UI 用时约 31.9 分钟（其中 4 个截图 flow 392.6 秒、5 个性能 UI 149.2 秒、47 个功能 UI 1373.6 秒）。最终结果 `** TEST SUCCEEDED **`、`Executed 56 tests, with 0 failures`。

这两份全量结果是在 P2.6 的服务层冲突默认值修正 / 新回归测试加入后重新运行的最终代码。此前在同一最终视觉 / 文案代码上的 full UI 也 56/56 通过；为避免旧结果与新提交不一致，最终提交对应的两份日志已重新生成。

## 2. 完成于 P3 的回归 / 新测试

- **单元测试 177** = P2.5 baseline 160 + P2.6 `P26CSVStructureTests` 6 + P3 `P3LocalizationTests` 7 + `P3SupportTests` 4。
  - `P3LocalizationTests`：Hant 语言解析 / 系统语言、String Catalog 三语 fallback、所有 1,513 条（P3 baseline）键 en/hant 等价、`%arg` 动态模板（含「共 18 笔」「4 个子分类」）、分类稳定 ID / 改名 / 同名用户分类、语言切换不改数据、搜索本地化别名、地区十例、CSV 规范名、跨语言备份往返。
  - `P3SupportTests`：14 个离线主题（P4.1.3 新增第 14 个：月度回顾怎样统计）、无虚构邮箱、URL 为 HTTPS 并按语言生成、反馈模板只含用户填写字段与非唯一环境信息、反馈种类 / 可复现性三语翻译。
- **UI 测试 56** = 原 44 功能 + 5 性能 + P2.6 逐笔选择 1 + P3 新功能 2 + 三语 / 无障碍截图 4。
  - P2.6 `testDuplicateReviewUsesPerRowDecisionsAndResetsAfterMappingChange`（默认 9 → 冲突开启 10 → 关闭两条疑似 8；返回映射后重置；导入 8；原冲突仍可搜索）。
  - `testTraditionalChineseLanguageSwitchChangesPresetDisplayOnly`（手动切换 `zh-Hant`，分类管理显示「餐飲 / 早餐」，再切回 `zh-Hans`）。
  - `testHelpFeedbackAndAboutExposeRealSupportPathsWithoutDeadEmail`（隐私 / 开源 / 许可入口；12 主题里的关键项；反馈填写 → preview → 无邮箱按钮 / 无假地址 → 复制 toast）。
  - `P3TrilingualScreenshotTests`：zh-Hans / zh-Hant / en 的 16 页截图 flow、大字号 flow。深色大字号独立运行也通过。
- P2.5 关于冲突默认导入的 2 处断言改成显式 `rowDecisions`；未移除安全断言。P2.5 与 P2.6 报告互相链接。

## 3. 修复前后 / 补充证据

- `.build/p26-repro-before.log`：P2.6 首批 5 个 CSV 结构测试中 3 个失败、10 个断言失败；两份原例真的写入错误金额账单和错误批次。
- `.build/p26-after1.log`：结构修复后该 5 项全过。
- `.build/verify-v187-p25-unit.log`：P2.5 的 160 unit，保留为上一轮证据。
- `.build/verify-v187-p25-ui.log`：P2.5 的 49 UI，保留为上一轮证据。
- `.build/p3-unit-7.log`、`.build/p3-ui-newtests3.log`：P3 单元 / 交互定向验证已通过，最终全量结果见上。
- `.build/verify-v188-ui.log`：最终全量 UI；含三语截图与大字号（浅色）；`.build/p3-a11y-dark3.log`：最终代码的深色 + AccessibilityXL 独立 run。
- `.build/verify-v188-ui-16e.log`、`.build/verify-v188-ui-16e.xcresult` 与 `.build/verify-v188-ui-max.log`、`.build/verify-v188-ui-max.xcresult`：iPhone 16e（小）/ iPhone 17 Pro Max（大）同一简体截图 flow，均通过（`TEST SUCCEEDED`）。
- `.build/p3-translate.log`、`.build/p3-translate2.log` 与 `.build/p3-machine-translations.json`：初版译文 / 断点续翻译记录；最终写入的是 `Localizable.xcstrings` 中可复现的 1,513 条译文，运行时不访问网络。

> 上述 `.build/*` 是本地未提交日志 / 结果，供独立审核；不由 Git 推送。

## 4. 证据边界

- 所有测试均为隔离模拟器 / 临时 SQLite，不使用真实账本。
- 没有验证真实 App Store 沙盒购买、真实邮件账户、真机 VoiceOver 或真机多尺寸；这些仍在发布前人工验收清单。
- 5 个性能 UI 测试和原性能单测随全量通过；本轮没有把性能数字当作新的性能结论，也未修改 P2.5 保存的 50k 行性能基线。
- 截图 / UI 测试的文案断言在 `zh-Hans` 环境；英文 / Hant 的验证通过系统语言启动截图 flow、本地化/区域 unit、手动切换 UI test，不通过把所有中文断言逐字改成三语重复断言。
