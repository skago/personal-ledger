# 当前 App 截图 — 账页 / Ledger 1.8.6

> [English](README.md) · 截取于 2026-12-20

这些是 **iPhone 17 Pro 模拟器、iOS 26.5、1206 × 2622** 的原始截图，使用 App 的隔离 `-uiTesting -seedDemo` 数据。里面没有真实账本或个人数据。它们是当前 V1.8.6 界面，用于替换商店与 README 中的 V1.3 旧图。

完整 UI 回归把模拟器状态栏设为 9:41，所有图片的状态栏一致。PNG 截图没有 alpha。它们是未经修饰的真实界面；App Store 文案计划见 [`docs/app-store/screenshot-plan.zh-CN.md`](../../app-store/screenshot-plan.zh-CN.md)。

## 文件

| 文件 | 画面 | XCTest 附件名 |
| --- | --- | --- |
| `01-ledger-home.png` | 明细首页 / 本月汇总 | `02-home` |
| `02-one-page-entry.png` | 已填分类与金额的「记一笔」 | `06b-quick-entry-filled` |
| `03-category-pie.png` | 分类统计 — 可旋转饼图 | `24b-category-pie-selected` |
| `04-category-bars.png` | 分类统计 — 条形排行 | `24c-category-bar-ranking` |
| `05-analytics-trend.png` | 统计分析 — 收支趋势 | `03-analytics` |
| `06-data-management.png` | 数据管理 — 备份 / 导出入口 | `13-data-management` |
| `07-search.png` | 搜索结果与筛选（可选上传） | `11-search-keyword` |
| `08-auto-backup.png` | 自动备份设置（可选上传；演示 / 测试数据） | `19-auto-backup` |
| `09-app-lock.png` | 应用锁设置（可选上传） | `20-app-lock-settings` |
| `10-about.png` | 关于账页 — 全部现有功能免费、Pro 计划未开放 | `15-about` |

## 重新生成

1. 启动 iPhone 17 Pro 模拟器，可按需 `simctl status_bar <udid> override --time 9:41 …`。
2. 运行完整的 `PersonalLedgerUITests` 套件（它使用隔离的 `-uiTesting` 数据库）。
3. 从 `.xcresult` 导出截图：

   ```bash
   xcrun xcresulttool export attachments \
     --path .build/verify-v186-ui.xcresult \
     --output-path .build/verify-v186-ui-attachments
   ```

4. 在 `manifest.json` 里找表中的 `suggestedHumanReadableName`，把对应图片复制到本目录并用新名字保存。用 `sips -g pixelWidth -g pixelHeight -g hasAlpha` 检查尺寸和无 alpha。

上一级目录里的 V1.3 素材（`home-v1.3.png`、`feature-tour.gif`）是历史资源，不能当作当前 App Store 截图上传。
