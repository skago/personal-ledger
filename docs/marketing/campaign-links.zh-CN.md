# App Store campaign link — 不加追踪 SDK 也能看渠道

> [English](campaign-links.md) · 整理于 2026-12-20 · App Store Connect 界面会变，以当时标签为准

## 是什么

App Store Connect 的 **campaign link** 就是一个普通的 App Store 商品页 URL，加上 Apple 生成的 `pt`（provider token）、`ct`（campaign token）和 `mt=8`（iPhone）。用户点击后 24 小时内首次下载，Apple 会计入该 campaign；如果用户在短时间内点了多个 campaign link，只有最后点击的那个获得归因。App 里不加 SDK、IDFA 或额外追踪代码。

示例格式（不要编造真实值）：

```text
https://apps.apple.com/app/id<APP_STORE_ID>?pt=<PROVIDER_TOKEN>&ct=<CAMPAIGN_TOKEN>&mt=8
```

`pt` 标识开发者账号，可以复用；`ct` 标识一个 campaign。App Store 会把用户重定向到他自己的店面；路径里加 `/us/` 不会把链接限制在美国。

## Apple 的限制

- App 有分析 / 下载数据之前，**不能**生成 campaign link。Campaign 页的加号要等 App 有数据后才出现（Apple 说上线并产生下载至少 24 小时后再看）；上架前的 TestFlight 阶段用不了。
- campaign 上线后至少 24 小时才会出现；所选日期范围内**低于 5** 的指标不会显示在仪表盘里。
- 在 Analytics → Acquisition → **Campaigns** 创建链接；在 Analytics → **Metrics** 里添加 **Campaign** 筛选对比。Sources（App Store Search、App Store Browse、web referrer 等）是整体获取视图。
- Apple 帮助：<https://developer.apple.com/help/app-store-connect-analytics/acquisition/campaign-links>

## 建议的 token

上架后按渠道创建。`ct` 最多 30 个字母数字 / 空格及部分标点；下面这些短、可区分。

| 渠道 / 位置 | `ct` | 说明 |
| --- | --- | --- |
| GitHub README / 文档 | `github_readme` | 有商店页面后才放；之前只链接仓库。 |
| GitHub Release notes | `github_release` | release notes 里用同一商店链接。 |
| V2EX | `v2ex` | 放在帖子和回复里，不要拿来做其他帖子的签名。 |
| 少数派 | `sspai` | 放文章里；说明开发者关系。 |
| 知乎 | `zhihu` | 放回答 / 文章里。 |
| 小红书 | `xiaohongshu` | 很多位置不允许可点链接；只有平台允许时用对应入口。没点击就不要编造归因。 |
| Product Hunt | `producthunt` | 放 website 字段 / 首条评论。 |
| Show HN | `showhn` | 放首条评论；提交 URL 可以是 GitHub 仓库或落地页。 |
| r/iosapps | `reddit_iosapps` | 遵守社区规则后放正文。 |
| 网站 / 落地页 CTA | `website` | 网站以后链到真实 App Store 页面时。 |
| 二维码 / 线下卡片 | `offline_test` | 只有真的做了线下投放才用；没有点击就没有归因。 |

不要拿 UTM 参数替代 Apple 的 `pt` / `ct`——App Store Connect 只认 Apple 参数。不要把 Apple 账户、邮箱、设备标识塞进 campaign token。

## 怎么创建

1. App 上线并产生下载至少 24 小时后，打开 **Analytics → Acquisition → Campaigns**，点 **+**。
2. 填 campaign 名称 / token（例如 `v2ex`），复制生成的链接；在本地表格记录 `渠道 -> ct -> 链接 -> 发布日`。
3. `pt` 和 `mt=8` 保持一致，只改 `ct`。一个 `ct` 不要同时给两个不相关的位置。
4. 在本地替换 `<APP_STORE_ID>`、`<PROVIDER_TOKEN>`、`<CAMPAIGN_TOKEN>`。**商店页面存在前，不要把 Provider token 或真实 App Store ID 提交到公开仓库。** 上架后 App Store URL 本身是公开的；token 不是秘密，但仓库草稿故意保留占位符。

## 看哪些数

| 问题 | App Store Connect 位置 | 指标 |
| --- | --- | --- |
| 帖子有没有带来关注？ | Analytics → Acquisition → Campaigns（按 campaign）/ Metrics + Campaign 筛选 | Impressions、product page views |
| 关注有没有变成安装？ | 同上 | First-time downloads、conversion rate（商品页浏览到下载） |
| 安装后有没有留下来？ | Retention / App usage | 第 1 / 7 / 28 天留存、sessions per active device（以当时可用为准） |
| 有没有人购买账页 Pro？ | Sales / Analytics 的 monetization | 账页 Pro 的 proceeds/sales——次要指标，不是目的 |
| 有没有崩溃 / 质量问题？ | Crashes / app usage | 崩溃率、使用指标 |

也看总体上 Acquisition → Sources：App Store Search、App Store Browse 与 web referrer 可能比一个小社区帖更重要。不要把每个下载都归功于帖子；对比时间段并记下发布日期。Campaign 数据有延迟，小数值会被隐藏，小差异当成噪声。账页 Pro 是一次买断的可选便捷功能，不应作为上线成功的标准。

## App Store Connect 之外记录什么

- GitHub 仓库 Traffic（views / clones / referrers）、新 Issue 和用户实际问的问题。这不是下载数。
- 不要给 GitHub Pages 加分析或追踪像素。除 GitHub 自带的仓库统计外，我们不做读者测量。
- 手动记录：日期、渠道、帖子 URL、campaign 链接、诚实总结、问题、实际结果。截图删掉个人细节。

## 信息测试循环

1. 先发一条诚实的帖子，等几天。
2. 读评论里用户真正关心的是什么：隐私、录入速度、图表、备份，还是“能同步吗”。
3. 下一个渠道只改一个东西（标题或第一张图），不改事实。
4. 不要批量注册小号、买赞或换评。可能导致 App 和开发者账号被移除，也污染你要看的数据。

## 参考

- [Campaign links — App Store Connect Analytics Help](https://developer.apple.com/help/app-store-connect-analytics/acquisition/campaign-links)
- [Acquisition — App Store Connect Analytics Help](https://developer.apple.com/help/app-store-connect-analytics/acquisition/acquisition)
- [App analytics filters and dimensions — Campaign 定义与门槛](https://developer.apple.com/help/app-store-connect/reference/reporting/app-analytics-filters-and-dimensions)
