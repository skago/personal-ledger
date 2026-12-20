# 上线与社区推广素材包 — 账页 / Ledger

> **P0/P1 已按负责人 2026-12-20 决定实施（1.8.6）：现有功能全部免费；Pro 暂未开放购买。** 详见[产品章程](../product/PRODUCT.md)与[工程差异审计](../product/ENGINEERING-AUDIT.md)。

> [English](README.md) · 仅为草稿 · 整理于 2026-12-20

**现在不要开始公开推广。** App 还没有公开的 TestFlight 或 App Store 页面。这里的草稿都用 `<APP_STORE_LINK>` 占位，发布前必须替换并核对。合适的开始时间是 **TestFlight 外测一轮、App Store 审核通过之后**，不是构建出来就立刻宣传。

## 一句话叙事

> **账页 / Ledger 是一个本地优先的 iPhone 个人账本：无账号、无广告、无追踪。**
>
> **A local-first personal ledger for iPhone. No account, no ads, no tracking.**

证据来自 App 的实际行为：单页记一笔、可拖动的分类饼图 / 可点按的条形排行榜、搜索、手动多币种、完整 JSON 与范围备份、可选的“写入你选择的文件夹”的快照备份，以及本机应用锁。边界也要讲：汇率手动维护、没有云同步、没有账号、没有服务器、备份是明文、应用锁不是数据库加密。

## 文件

| 文件 | 用途 |
| --- | --- |
| [demo-30s.zh-CN.md](demo-30s.zh-CN.md) · [demo-30s.md](demo-30s.md) | 带时间码与字幕的 30 秒录屏脚本。 |
| [china-community.zh-CN.md](china-community.zh-CN.md) | V2EX、少数派、小红书、知乎草稿。 |
| [english-community.md](english-community.md) | Product Hunt、Show HN、r/iosapps 草稿。 |
| [campaign-links.zh-CN.md](campaign-links.zh-CN.md) · [campaign-links.md](campaign-links.md) | 分渠道 App Store Connect campaign link 与指标说明。 |
| [social-preview.png](social-preview.png) | 1280×640 社交预览草稿，供手动上传（GitHub 没有公开 API 可设）。 |
| [../screenshots/app-store/](../screenshots/app-store/) | 1206×2622 的商店 / 帖子截图。 |

## 每条内容都遵守

- 说明自己是开发者。“我做的” / “利益相关：本人是开发者” 不要藏着。
- 只链接真实存在的商店页或真实 TestFlight。两者都还没有时，链接 GitHub 源码或落地页并说明尚未上架。绝不放占位链接。
- 说“本地优先”，不说“云同步”；说“可选备份到所选文件夹”，不说“自动云备份”；提“应用锁”时说明“不是数据库加密”；说“手动汇率”，不说“自动汇率”。
- 没拿到的 App Store 审核结果、真机通过、Sandbox 购买通过、中国备案号，不写。
- 不换评、不买评、不刷赞、不用假账号、不堆竞品名，不说“求点赞 / upvote”。
- 只用 App 自己的截图和 App 图标，不引入第三方字体、图标、图库照片或其他 App 的界面。不要露出真实账本、真实备注、通知、邮箱、账号或设备标识；用隔离演示数据。
- 一个渠道一个诚实的版本。按场景改写开头，而不是同一段广告复制到所有地方。认真回复问题，尤其是边界问题。
- 不写无法兑现的价格或可售范围；价格因店面而异。现有功能全部免费；账页 Pro 保留一次买断模式，但当前没有获批并验收的 Pro 权益，暂未开放购买。

## 审核通过后的建议顺序

1. 用真实商店链接替换 `<APP_STORE_LINK>`，核对隐私 / 支持 URL 都是 200，确认商店页面显示的是当前版本。
2. 发 GitHub Release，更新仓库落地页。私下请已有测试者给真实反馈，不要请他们打五星。
3. 先从和“隐私 / 本地优先”真正相关的社区开始（例如 V2EX 分享创造或 r/iosapps）。发帖当天重新看社区规则。
4. 其他渠道隔几天再发。Product Hunt 和 Show HN 要等到有可试用的入口、而且你能在线回答一阵问题时再发。
5. 至少 24 小时后再看获取数据（Apple 会把日期范围内低于 5 的 campaign 指标隐藏）。下一次调整信息角度，不要改事实。

## 发帖前检查

- [ ] App Store 或 TestFlight 链接在真机上能打开，并显示版本 **1.8.6**（或实际线上版本）。
- [ ] 当前截图与构建一致；没有把 V1.3 GIF 当作当前界面。
- [ ] 说法与[商店元数据](../app-store/README.zh-CN.md)、[隐私政策](../privacy/zh-Hans/index.md)和[已知边界](../../README.zh-CN.md#已知边界)一致。
- [ ] 截图里没有真实账本或个人标识。
- [ ] 帖子说明了“我是开发者”，只有一个真实相关链接；没有虚假紧迫感或捏造奖项。
- [ ] 当天该社区允许这种自荐；使用正确的 flair / 标签；不要把同一段文字跨多个社区刷屏。
- [ ] 接下来几小时有人能回复评论。
