# P4.0.1 原型数据检查

零依赖，纯 Node。脚本在产品代码旁边的 `model.js` 上运行，不是另一套只在测试里成立的假模型。

```bash
# 从仓库根目录运行
node docs/prototypes/p4-financial-review/checks/model-checks.cjs

# 本轮实际输出（2026-12-21）
# MODEL CHECKS: 269 passed, 0 failed
# Baseline matrix: 156 (39 periods × 4 scenarios) + 39 unconvertedOnly = 195
```

## 覆盖什么

- **156 组期间矩阵**：2024–2026 的 36 个自然月 + 3 个自然年 = 39 个期间，对 `complete` / `unconverted` / `sparse` / `empty` 四个场景逐一验证；另加 39 组 `unconvertedOnly` 新场景，共 195 组。每组检查：
  - 净额 = 收入 − 支出；
  - `includedRecordCount = expenseCount + incomeCount`；
  - `allRecordCount = includedRecordCount + unconvertedCount`；
  - 分类金额合计 = 支出合计；月度桶合计 = 年 / 月合计；
  - 完整 / 未结束比较资格、`primaryInsight` 状态与类别变化百分比分母规则；
  - 空 / 仅未换算 / 单笔状态的不可用原因。
- **数据契约**：2026-11（收入 2,050,000 / 支出 840,000 / 账面结余 1,210,000 / 51 笔支出 / 20 天）、2026-10（817,000 / 49 笔）、2025（9,208,000 分支出 / 550 笔 / 254 天）、2024、2026-12 MTD、2026 YTD、sparse 2026-12-08 ¥68.00、unconverted 两笔 USD $25.00 不计入、unconvertedOnly。
- **主洞察方向**：整体增长 / 整体下降、抵消、总额相同但结构变化、新分类 / 本期无记录、上期为 0、单分类大于总变化、并列、精确零差 / 结构变化、1 分差额、历史不足、不完整、未换算不影响主值。
- **持续变化**：2026-11 交通 4 个完整月 / 3 次变化；缺月不补 0；零值 / 零计数 / 等值 / 少月 / 上升 / 非单调；未结束月不生成。
- **分类层级与相关账单**：所有自然月的每个 root category 金额 / 笔数 = 其账单合计；root 过滤包含多个二级分类；本期 / 上期、持续变化 4 个月与报告分类变化一致；未换算不影响账单列表；按 ID 而不是显示名过滤。
- **隐私 / 分享模型**：`report` / `reportHidden` / `share` 的字段矩阵；默认分享全 false；金额-only 无分类名；分类-only 无金额 / 百分比；品牌独立且单独不是内容；`buildSharePayload()` 的 forbidden keys（merchant / note / tag / transactionId / databaseId / userId 等）不出现。

## 不是什么

- 本脚本只做 **数据 / 模型层** 检查，不代替浏览器交互、视觉、无障碍或 Swift 实现测试。浏览器 QA 结果与局限见 [P4.0.1 审核修复与验证](../../../product/P4.0.1-REVIEW-FIX.md) 第 7 节与 [原型 README](../README.md)。
- 没有找到 P4.0 之前的 156 组可执行脚本 / 语料；本脚本的 156 是从 39 个期间 × 4 个旧场景重新建立的同等规模矩阵。不要把它写成“原脚本已通过”。
- `sparse` 是专门用于展示单笔边界的 fixture，使用固定锚点 2026-12（`M.getDefaultSelection('sparse')`）；普通产品默认仍是最近完整月 2026-11 / 完整年 2025。
- 修改模型数据后必须重跑：`269 passed, 0 failed` 是 2026-12-22 P4.1.2-A 更新后的本机结果（195 + 74；新增 2 条月末完整日边界检查）。任何失败都应先修模型 / 约束，不应通过删断言来通过。

## 文件

- `model-checks.cjs`：本脚本；运行在 `../model.js` 上。
- `dom-regression.cjs`：可选浏览器 DOM 回归（需本机 `playwright-core`，不写入仓库依赖）。覆盖 P4.0.1 遗留的 `unconvertedOnly` 重复 `.unconverted-block` / 重复 `#unconvertedTitle` 缺陷、旧阈值 / 技术规则标签与三语；16 条断言。
- 浏览器 QA 的 100 条交互断言 / 102 组溢出扫描 / 42 次 axe 仍为本机临时 Playwright 脚本，不写入仓库依赖；P4.1.1 已重跑并记录在 [P4.1.1 测试报告](../../../product/P4.1.1-TEST-REPORT.md)。
