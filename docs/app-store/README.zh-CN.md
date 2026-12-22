# App Store 提交材料包 — 账页 / Ledger 1.8.8 (Build 21)

> **P0/P1 已按负责人 2026-12-20 决定实施（1.8.8）：现有功能全部免费；Pro 暂未开放购买。** 详见[产品章程](../product/PRODUCT.md)与[工程差异审计](../product/ENGINEERING-AUDIT.md)。

> [English](README.md) · **简体中文** · 整理于 2026-12-22

本目录是**首次** App Store 提交用的可复制材料。这些内容还没有录入 App Store Connect、上传或提交审核；App 也尚未在 App Store 或 TestFlight 上架。

## 文件

| 文件 | 用途 |
| --- | --- |
| [metadata.zh-Hans.md](metadata.zh-Hans.md) · [metadata.zh-Hant.md](metadata.zh-Hant.md) · [metadata.en-US.md](metadata.en-US.md) | 三种语言的 App 名称、副标题、促销文本、描述、关键词、更新说明、URL、分类与版权。 |
| [app-review-notes.zh-Hans.md](app-review-notes.zh-Hans.md) · [app-review-notes.en.md](app-review-notes.en.md) | 给 App Review 的测试路径与必要声明。 |
| [privacy-label.zh-CN.md](privacy-label.zh-CN.md) · [privacy-label.md](privacy-label.md) | App 隐私标签建议（“不收集数据”）与依据。 |
| [in-app-purchases.zh-CN.md](in-app-purchases.zh-CN.md) · [in-app-purchases.md](in-app-purchases.md) | 保留的 Pro StoreKit 基础设施、候选与未来验收矩阵。**当前不售卖 Pro，勿创建 / 提交商品**。 |
| [screenshot-plan.zh-CN.md](screenshot-plan.zh-CN.md) · [screenshot-plan.md](screenshot-plan.md) | 当前截图要求、镜头清单、标题与截取规则。 |
| [privacy-manifest-audit.zh-CN.md](privacy-manifest-audit.zh-CN.md) · [privacy-manifest-audit.md](privacy-manifest-audit.md) | 隐私清单变更对应的 required-reason API 审计。 |

公开隐私政策与支持页面的**当前线上状态不能作为提交证据**：2026-12-22 实测 `/privacy/`、`/support/` 与 `/zh-Hans/` 返回 200 但仍为 **1.8.5 (Build 18)**；`/zh-Hant/` 隐私与支持均 **404**。本地源文件已在 [`docs/privacy/`](../privacy/) 与 [`docs/support/`](../support/) 更新到 1.8.8 (21)，但尚未 push / 重新部署。详见 [P7 发布准备](../product/P7-RELEASE-READINESS.md)。

## App Store Connect 要填的 URL

| 字段 | English (U.S.) | 简体中文 |
| --- | --- | --- |
| 隐私政策 URL | `https://skago.github.io/personal-ledger/privacy/` | `https://skago.github.io/personal-ledger/privacy/zh-Hans/` |
| 支持 URL | `https://skago.github.io/personal-ledger/support/` | `https://skago.github.io/personal-ledger/support/zh-Hans/` |
| 营销 URL（可选） | `https://skago.github.io/personal-ledger/` | `https://skago.github.io/personal-ledger/` |

2026-12-22 实测：三个英文 / 简体地址 200（旧 1.8.5 内容），两个 zh-Hant 地址 404。**先完成 #P7-01 再录入 URL。**

## 由 App Store Connect 决定的字段

- **App Store ID**：建立 App 记录后才有。推广 campaign link 必须使用真实的数字 ID，不能猜。
- **Bundle ID**：`com.personalledger.ios`，必须与上传的构建一致。
- **SKU**：建立记录时自行选择内部、非个人的 SKU（例如 `ledger-ios-185`），不会显示给用户。
- **主要语言**：简体中文。
- **App 名称可用性**：英文 “Ledger” 是通用词，商店已有若干相近名称。如果 App Store Connect 拒绝 “Ledger”（或审核依 2.3.7 提出异议），改用 “Ledger: Local-first ledger”。主屏幕名称仍是 Ledger。2026-12-20 用公开 iTunes Search API 检查美国和中国商店未发现完全同名结果，但只有 App Store Connect 的逐语言唯一性校验为准。
- **审核联系人**：开发者须在 App Store Connect 填写真实姓名、电话和邮箱；仓库里没有保存这些信息。
- **内购商品**：当前不售卖 Pro，尚无已批准并验收的 Pro 权益；保留计划的商品 ID `com.personalledger.ios.pro`。**本轮不要在 App Store Connect 创建 / 提交 IAP**（D-02/D-03）。

## 建议顺序

1. 先看 [P7 发布准备](../product/P7-RELEASE-READINESS.md) 与 [P7 负责人行动](../product/P7-OWNER-ACTIONS.md)：本地验证完成，但公开上架仍是 NO-GO。
2. 建立 App Store Connect 记录；**不要创建 Pro 商品**。上传签名的 1.8.8 (21) 构建。
3. 按已批准的产品决定更新本目录文案、截图、隐私与审核备注；旧 1.8.5 材料不能直接提交。
4. TestFlight / P6 质量验收后，由负责人决定是否以及何时提交审核。
5. 审核通过并发布后，才使用[推广素材包](../marketing/README.zh-CN.md)开始外部分享。
