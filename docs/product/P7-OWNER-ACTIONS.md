# P7 负责人行动清单（发布前）

> 2026-12-22 · 先处理 **P1**，再做 P2。每项都给出“做完怎么验”。
> 不要让没有回复的邮箱或伪造的地址出现在代码 / 商店里。

## 最短闭环（按顺序）

1. 把本轮本地提交 push 到 GitHub，并触发 / 等待 Pages 部署（#1）。
2. 在 Apple Developer 设置 Team / 签名并为存档准备分发证书（#2）。
3. 建 App Store Connect 记录、填协议 / 隐私 / 年龄分级 / 出口合规，上传构建（#3）。
4. 用真机 + TestFlight 验收，并做三语母语审读 / VoiceOver（#4）。
5. 给支持邮箱 / 审核联系人，完成 DSA / 大陆适用性决定后再选地区（#5、#6）。

---

## P7-01 · 让三语隐私 / 支持页变为当前版本

- **做什么**：push 本轮提交；在 GitHub 仓库 Settings → Pages 确认从 `/docs` 发布（项目站点 baseurl `/personal-ledger`）；等部署完成后逐条打开 6 个页面。
- **为什么**：2026-12-22 实测 `privacy[/support]` 与 zh-Hans 为 1.8.5 旧内容，`zh-Hant` 两个 URL 均 404。App 在繁体中文下会打开它们；App Review 会看隐私 / 支持链接。
- **操作入口**：GitHub → 仓库 `skago/personal-ledger` → Actions / Pages → 最新 deployment；本地 `docs/_config.yml`。
- **所需资料**：仓库 push 权限；GitHub Pages 设置。无需再写文案（已更新 `docs/privacy`、`docs/support` 三语为 1.8.8 / 2026-12-22）。
- **是否收费**：否（公开仓库 GitHub Pages）。
- **是否阻塞**：**P1，直接阻塞提交**。
- **完成后验证**：6 个 URL 都 200；页面标题为 1.8.8 (Build 21) 且日期为 2026-12-22；英文 / 简中 / 繁中互相跳转正确；把 URL 与截图附到审核记录。

## P7-02 · 配置 Apple Developer Team 与签名

- **做什么**：用有 App Store Connect 权限的 Apple Developer Program 账号，在 Xcode 目标 PersonalLedger 的 Signing & Capabilities 选择 Team（当前 `DEVELOPMENT_TEAM` 为空、Automatic）。确认 bundle `com.personalledger.ios` 可注册；让 Xcode 创建 / 更新签名证书与 App Store 分发描述文件。
- **为什么**：当前没有 Team / 证书 / 描述文件，不能生成可上传的签名 Archive；没有真实分发入口。
- **操作入口**：Apple Developer 账号 → Xcode → Settings → Accounts / 目标 Signing；`xcodebuild archive` 输出。
- **所需资料**：开发者账号（付费）；Team ID；bundle ID 所有权；分发证书 / 描述文件。
- **是否收费**：Apple Developer Program 年费（以当地价格为准）。
- **是否阻塞**：**P1，阻塞 TestFlight / 上传 / 正式审核**。
- **完成后验证**：`xcodebuild -showBuildSettings` 中 `DEVELOPMENT_TEAM` 为真实 Team；能生成 `Release` 的 `.xcarchive`，Organizer / Transporter 校验通过，再上传 ASC。**未上传不等于已验。**

## P7-03 · App Store Connect 记录与上传

- **做什么**：在 ASC 新建 App（bundle 同上），填写 App 信息、价格（免费）、核心功能说明 / 支持 URL / 隐私 URL、审核备注与联系人；完成 Agreements、Tax、Banking 中适用于免费 App 的项目；填写 **App Privacy**（工程建议：Data Not Collected，需负责人确认）、年龄分级（4+ 建议，按最新问卷）、出口合规（`ITSAppUsesNonExemptEncryption=false` 工程已设，仍需在 ASC 回答）；上传签名 Build；加 TestFlight 测试组。
- **为什么**：本轮从未登录 / 填写 ASC；没有 ASC 记录、协议、隐私问卷、上传构建和 TestFlight。
- **操作入口**：App Store Connect → My Apps → New App；Business / Agreements, Tax, and Banking；App Information / Pricing and Availability / App Privacy / Version page。
- **所需资料**：Apple ID 的 App Manager / Admin 权限、Team 权限；真实审核联系人名、电话、邮箱（只填 ASC，勿入仓库）；支持邮箱；商店文案已在 `docs/app-store/` 候选。
- **是否收费**：ASC 本身免费（Developer Program 另计）；免费 App 无 IAP。
- **是否阻塞**：**P1，阻塞上传与提交**。
- **完成后验证**：ASC 有记录；Build 显示已上传 / 可测试；TestFlight 收到构建；App Privacy、年龄分级显示已保存；审核信息完整；没有创建任何 Pro IAP 商品（当前不应创建）。

## P7-04 · 真机与 TestFlight 验收（不能用模拟器代替）

- **做什么**：在负责人真机安装 TestFlight / 签名构建，使用一份**隔离的测试账本**（不要用真实账本）；跑一次 3 语言 × 辅助功能大字号的记账、月度回顾、相关账单、帮助、备份恢复；完成 VoiceOver 朗读顺序 / 焦点恢复的人工验收；请 zh-Hant 与 en 母语者审读长尾文案、帮助正文和月度回顾模板。完成后再覆盖升级测试。
- **为什么**：本轮只有 iOS Simulator 证据；大字号触达距离、键盘、VoiceOver、Face ID / 真机性能、真实升级路径均未验证。
- **操作入口**：TestFlight / Xcode 真机运行；`docs/product/P4.1.3-TEST-REPORT.md` 中 3 语言 × 3 字号的模拟器矩阵可作清单。
- **所需资料**：真实设备（建议至少一台小屏 + 一台大屏）、TestFlight 构建、隔离测试账本、母语审读人；不要提交真实财务数据。
- **是否收费**：TestFlight 免费；设备 / 审读人工成本由负责人承担。
- **是否阻塞**：**P1，正式提交前的证据缺口**（模拟器测试不能宣称真机通过）。
- **完成后验证**：签字的真机验收表；VoiceOver 人工记录；母语审读清单；发现的问题立 issue 并复测。

## P7-05 · 支持邮箱 / 审核联系人（D-10）

- **做什么**：负责人提供一个由团队实际可收信、会查收的公开支持邮箱；批准是否把它写进 `SupportConfiguration.supportEmail`、App 内反馈和隐私 / 支持页。未批准前工程保持 `nil` 并隐藏死链接（现状正确）。另在 ASC 填真实审核联系人姓名、电话、邮箱，并设置可收信的审核联系渠道。
- **为什么**：D-10 尚未确认；无支持邮箱意味着用户只能走 GitHub。审核联系人信息不能写进仓库占位。
- **操作入口**：负责人回复；工程 `PersonalLedger/Domain/SupportConfiguration.swift`、对应三语文案；ASC → App Review Information / App Information。
- **所需资料**：真实邮箱地址；姓名 / 电话 / 邮箱（审核联系人只填 ASC，不入库）。
- **是否收费**：邮箱服务商可能收费；用现有 GitHub 渠道则不新增费用。
- **是否阻塞**：**P1，审核信息 / 用户支持不完整**（ASC 的 Support URL 仍须先解决 #P7-01）。
- **完成后验证**：从 App 三语内打开支持入口能联系到；发测试邮件收到回复；ASC 联系人栏目完整；仓库没有把真实审核联系人提交。

## P7-06 · 地区合规：EU DSA 与大陆 ICP

- **做什么**：在 ASC 完成 EU trader status；决定分发哪些地区。就大陆 ICP / 监管是否适用向 Apple / 接入方确认（App 有 StoreKit、iCloud Drive / 文件选择器备份，不能凭“单机不联网”自行判断免备案）。未确认前不要勾选中国大陆分发。
- **为什么**：没有 ICP / DSA 记录；错误勾地区会影响审核 / 上架。
- **操作入口**：ASC → Business → Compliance / DSA trader；App Store Connect 的 China mainland compliance 字段；Apple / 接入方书面答复。
- **所需资料**：公司 / 个人主体、地址、电话、邮箱、税号（如适用）、ICP 备案号（如适用）。
- **是否收费**：可能涉及主体 / 备案服务费用；DSA 提交本身免费。
- **是否阻塞**：**P2，相关地区上架前**（不阻塞其他地区工程）。
- **完成后验证**：ASC 保存了 trader / 合规答案；保存 Apple / 接入方答复；决定文书注明日期与范围。

## P7-07 · 品牌、商标与最终商店素材

- **做什么**：批准最终 App 名 / 图标 / 品牌；做商标检索；把 `docs/app-store/` 的候选元数据按最终品牌审读并上传截图（本轮 P4.1.3 新截图见 [P4.1.3-SCREENSHOT-INDEX.md](P4.1.3-SCREENSHOT-INDEX.md)）；删除候选稿里未批准的占位名称。**在批准前不要把未批准候选写入生产工程。**
- **为什么**：品牌更名未批准，候选名 / 商标未检；商店资料还没有上传。
- **操作入口**：负责人品牌决定；`docs/app-store/`；ASC → App Information / Previews and Screenshots。
- **所需资料**：最终名称、商标检索结果、最终图标、三语最终文案、已批准的截图。
- **是否收费**：商标检索 / 注册可能收费。
- **是否阻塞**：**P2，商店页面首发前**。
- **完成后验证**：最终品牌记录；三语元数据字符数合格并进入 ASC；截图已上传且没有 Pro / 不存在的功能宣称。

## P7-08 · 在 ASC 再确认隐私标签与当前构建一致

- **做什么**：上传后用最终 Release 构建逐项复核：没有账号 / 无开发者服务器 / 无跟踪 / 无采集；只声明本 App 的 UserDefaults CA92.1、FileTimestamp C617.1，第三方各自清单；完成 App Privacy 问卷并保存。
- **为什么**：隐私清单与“Data Not Collected”是工程建议，ASC 需负责人真正提交；若有新依赖 / 功能则要重审。
- **操作入口**：ASC → App Privacy；工程 `PersonalLedger/Resources/PrivacyInfo.xcprivacy`；[隐私清单审计](../app-store/privacy-manifest-audit.zh-CN.md)。
- **所需资料**：最终构建、`PrivacyManifestTests` 结果、任何新增 SDK 的隐私清单。
- **是否收费**：否。
- **是否阻塞**：**P1，提交前必须与构建一致**。
- **完成后验证**：ASC 的答案与审计文档一致；`PrivacyManifestTests` 绿；确认没有创建任何 IAP 商品。

---

## 不要忘记（本轮已验证的基线）

- 本地工程可直接跑模拟器；正式签名 / 上传是负责人账号行为，本轮未做且不得声称完成。
- `#P7-01` 的公开链接修复不能只 check HTTP 200：要确认版本 / 日期是 1.8.8，并三语互链正确。
- 不要为了“完整上架”擅自创建 Pro IAP、改价格、改 `DEVELOPMENT_TEAM`、加权限 / 网络 / 分析或删减已批准的功能。
