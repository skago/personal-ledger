# App Store 提交材料包 — 账页 / Ledger 1.8.4 (Build 17)

> [English](README.md) · **简体中文** · 整理于 2026-12-20

本目录是**首次** App Store 提交用的可复制材料。这些内容还没有录入 App Store Connect、上传或提交审核；App 也尚未在 App Store 或 TestFlight 上架。

## 文件

| 文件 | 用途 |
| --- | --- |
| [metadata.zh-Hans.md](metadata.zh-Hans.md) · [metadata.en-US.md](metadata.en-US.md) | 中英文 App 名称、副标题、促销文本、描述、关键词、更新说明、URL、分类与版权，并标注字数。 |
| [app-review-notes.zh-Hans.md](app-review-notes.zh-Hans.md) · [app-review-notes.en.md](app-review-notes.en.md) | 给 App Review 的测试路径与必要声明。 |
| [privacy-label.zh-CN.md](privacy-label.zh-CN.md) · [privacy-label.md](privacy-label.md) | App 隐私标签建议（“不收集数据”）与依据。 |
| [in-app-purchases.zh-CN.md](in-app-purchases.zh-CN.md) · [in-app-purchases.md](in-app-purchases.md) | 四档消耗型打赏的商品 ID、本地化、设置步骤与真机 Sandbox 验收矩阵。 |
| [screenshot-plan.zh-CN.md](screenshot-plan.zh-CN.md) · [screenshot-plan.md](screenshot-plan.md) | 当前截图要求、镜头清单、标题与截取规则。 |
| [privacy-manifest-audit.zh-CN.md](privacy-manifest-audit.zh-CN.md) · [privacy-manifest-audit.md](privacy-manifest-audit.md) | 隐私清单变更对应的 required-reason API 审计。 |

公开隐私政策与支持页面已上线：[隐私政策](https://skago.github.io/personal-ledger/privacy/) 和 [支持](https://skago.github.io/personal-ledger/support/)，以及 `/zh-Hans/` 版本；2026-12-20 四个 URL 都返回 HTTP 200。本地源文件在 [`docs/privacy/`](../privacy/) 与 [`docs/support/`](../support/)。

## App Store Connect 要填的 URL

| 字段 | English (U.S.) | 简体中文 |
| --- | --- | --- |
| 隐私政策 URL | `https://skago.github.io/personal-ledger/privacy/` | `https://skago.github.io/personal-ledger/privacy/zh-Hans/` |
| 支持 URL | `https://skago.github.io/personal-ledger/support/` | `https://skago.github.io/personal-ledger/support/zh-Hans/` |
| 营销 URL（可选） | `https://skago.github.io/personal-ledger/` | `https://skago.github.io/personal-ledger/` |

GitHub Pages 已上线，2026-12-20 四个地址都返回 200。录入前再确认一次；如果 404，就先不要提交。

## 由 App Store Connect 决定的字段

- **App Store ID**：建立 App 记录后才有。推广 campaign link 必须使用真实的数字 ID，不能猜。
- **Bundle ID**：`com.personalledger.ios`，必须与上传的构建一致。
- **SKU**：建立记录时自行选择内部、非个人的 SKU（例如 `ledger-ios-184`），不会显示给用户。
- **主要语言**：简体中文。
- **App 名称可用性**：英文 “Ledger” 是通用词，商店已有若干相近名称。如果 App Store Connect 拒绝 “Ledger”（或审核依 2.3.7 提出异议），改用 “Ledger: Local-first ledger”。主屏幕名称仍是 Ledger。2026-12-20 用公开 iTunes Search API 检查美国和中国商店未发现完全同名结果，但只有 App Store Connect 的逐语言唯一性校验为准。
- **审核联系人**：开发者须在 App Store Connect 填写真实姓名、电话和邮箱；仓库里没有保存这些信息。
- **内购商品**：四个消耗型商品，ID 必须完全为 `coffee.small`、`coffee.medium`、`coffee.large`、`coffee.support`（见发布清单）。

## 建议顺序

1. 完成[发布清单](../release-checklist-v1.8.4.zh-CN.md)里的待办与真机/StoreKit 验证，确认没有 P0 缺口。
2. 建立 App Store Connect 记录和四个消耗型商品，上传签名的 1.8.4 (17) 构建。
3. 录入本目录的元数据，上传截图，将构建添加到 TestFlight 测试组。
4. TestFlight 后再带审核备注提交审核。未经用户决定，不修改销售地区、不正式提交。
5. 审核通过并发布后，才使用[推广素材包](../marketing/README.zh-CN.md)开始外部分享。
