# 账页 / Ledger 1.8.5 发布清单

> **历史文件：这是 v1.8.5（Pro 划分尚未批准）的发布清单，已被 v1.8.6 P1 取代。** 其中的 Pro 门禁、商品创建与验收描述不再代表当前行为；以 [产品章程](product/PRODUCT.md)、[工程差异审计](product/ENGINEERING-AUDIT.md) 与 [发布审计](product/RELEASE.md) 为准。

> [English](release-checklist-v1.8.5.md) · 截至 2026-12-20 · Bundle ID `com.personalledger.ios` · iOS 17+ · iPhone only · schema v7

图例：**已完成** = 本仓库里已经有可复查的改动 / 结果；**需要你操作** = 需要 Apple 账号、真实设备、验证码、付费、备案或正式提交，本次没有替你执行；**阻塞风险** = 未完成前不应上架或不应开启对应地区。

## A. 本次仓库工作（已完成并验证）

- [x] `PrivacyInfo.xcprivacy` 补齐 `NSPrivacyAccessedAPICategoryUserDefaults` / `CA92.1`；逐类审计 App 自身代码没有使用文件时间戳、磁盘空间、启动时间或 active keyboard API。没有新增追踪或收集。新增 `PrivacyManifestTests`。详见 [required-reason 审计](app-store/privacy-manifest-audit.zh-CN.md)。
- [x] 中英文公开[隐私政策](privacy/zh-Hans/index.md)和[支持](support/zh-Hans/index.md)页面；页面说明本地存储、用户主动备份、StoreKit 账页 Pro 购买、Face ID / 密码、导出 / 恢复 / 删除、真实联系渠道。
- [x] 商业模式改为**免费下载 + 一个非消耗型账页 Pro 一次买断**（`com.personalledger.ios.pro`，不是订阅）：免费版保留记一笔、明细、搜索、趋势、分类统计、手动多币种、完整 JSON 备份 / 完整替换恢复、应用锁、语言与外观。Pro 解锁自动备份、范围备份与选择性合并、自定义分类图标、顶部指标自定义。`ProStore` 以 StoreKit 当前权益 + `Transaction.updates` 为准，有恢复购买；旧四档打赏商品从未创建，代码与本地 StoreKit 配置已移除。
- [x] [App Store 元数据](app-store/metadata.zh-Hans.md)（中英文）、[App 审核备注](app-store/app-review-notes.zh-Hans.md)、[隐私标签建议](app-store/privacy-label.zh-CN.md)、[App 截图计划](app-store/screenshot-plan.zh-CN.md)、[内购设置表](app-store/in-app-purchases.zh-CN.md)。
- [x] 更新 README 为「账页 / Ledger」，删除过时的“更多菜单进入分类统计”等描述，补当前截图、真实边界、App Store / TestFlight 下载位置（明确尚未上架）和文档入口。
- [x] 修正「关于账页」中过时的 CSV 导出说明：现在表述为完整 JSON 备份与 JSON / .plbackup 恢复；中英文与 fallback 同步更新。
- [x] 版本号 **1.8.5 (Build 18)**，schema v7；CHANGELOG 中英文更新。`v1.8.3` / `v1.8.4` 的 commit/tag 保持不变。
- [x] GitHub Actions 单元测试 CI（XcodeGen + iOS 26.2 模拟器 + `PersonalLedgerTests`）已配置；本轮 1.8.5 的 hosted 结果见文末交付记录。工作流固定 `-testLanguage zh-Hans -testRegion CN` 并优先 iOS 26.2（英语默认 locale 与 iOS 26.5 模拟器的 xcodebuild StoreKit 配置回退曾导致测试失败）。
- [x] GitHub Pages 已启用并构建成功（`docs/_config.yml`、`docs/_layouts/default.html`、`docs/privacy/`、`docs/support/`、`docs/index.md`）：2026-12-20 首页、英文 / 中文隐私政策、英文 / 中文支持页五个 URL 均返回 200；站内链接检查通过。可以填写到 App Store Connect。
- [x] main 已推送到 origin；`v1.8.3` / `v1.8.4` 历史 tag 与新的 `v1.8.5` tag 已推送；[GitHub Release v1.8.5](https://github.com/skago/personal-ledger/releases/tag/v1.8.5) 已创建；仓库 description / homepage / topics 已更新。Social preview 无公开 API，仍需你手动上传（见 B7）。

### 本地验证记录

| 检查 | 结果 |
| --- | --- |
| 单元测试（iPhone 17，iOS 26.2） | **110 passed / 0 failed**（含 `ProStoreTests`、`PrivacyManifestTests` 与自动备份权益门禁测试） |
| UI 测试（iPhone 17 Pro，iOS 26.5，完整套件） | **47 passed / 0 failed**（含新增免费门禁用例；见末尾交付记录） |
| 构建产物 `PersonalLedger.app/PrivacyInfo.xcprivacy` | 含 UserDefaults / CA92.1，`NSPrivacyTracking=false`，`NSPrivacyCollectedDataTypes=[]` |
| StoreKit 配置 | 只有 `com.personalledger.ios.pro`，NonConsumable；`ProStoreTests` 5 项通过（购买解锁、恢复权益、失败、取消、价格） |
| 构建产物版本 | `CFBundleShortVersionString 1.8.5`，`CFBundleVersion 18` |
| 清单语法 | `plutil -lint` 通过 |
| 真机 v1.8.5 | **未验证**；上次提供的证据是 v1.8.3 (16) 在 iPhone 15 Pro 覆盖安装、启动、首页截图、版本 / 账本 / 崩溃日志复核；最近没有完整真机 UI 自动化 |
| 真实 App Store Connect / StoreKit Sandbox | **未验证**；本地 StoreKit Testing 单元测试不等同于真实 Sandbox |
| 已配对真机只读复核（2026-12-20） | 设备仍安装 **1.8.3 (16)**；`devicectl copy` 的 `ledger.sqlite` 通过 `PRAGMA integrity_check`，9,059 笔交易 / 163 个分类 / 迁移 v1–v7，SHA-256 `39c753bc…728319`；核对后删除了本地临时只读副本。这只确认升级前基线，不是 1.8.5 真机验收。 |

**1.8.5 的模拟器验证**：2026-12-20 的完整 UI 运行 **47 / 47 通过**（0 failure，42 功能 + 5 性能；含新增免费门禁测试）；单元测试 **110 / 110 通过**。新增的 `ProStoreTests`（StoreKit Testing）5 项通过；非消耗型商品 `com.personalledger.ios.pro`。此前 1.8.4 曾出现一次日期标题的时序波动（45/46，单独重跑和再次全量均通过），记录保留在历史 revision；本轮 1.8.5 没有复现。日志：`.build/verify-v185-unit.log`、`.build/verify-v185-ui.log`。

## B. 需要你本人操作（按顺序）

### B1. Apple Developer / App Store Connect 账户（需要你操作）

- [ ] 登录 App Store Connect，确认协议、税务、收款（Paid Applications agreement、tax、banking）有效。账页 Pro 是内购；这些没完成时 Sandbox 也不可靠。
- [ ] 在 Certificates, Identifiers & Profiles 确认 `com.personalledger.ios` 的 App ID 属于你的团队；本 App 不使用 App Group / Push / iCloud 等 capability，不需要给通用构建新增 entitlement。**不要把 Team ID、证书、描述文件或设备 UDID 写进仓库。**
- [ ] 创建 App 记录：App Store Connect → Apps → + → New App；iOS；主要语言简体中文；名称、Bundle ID、SKU、用户权限。
- [ ] 填 App 信息：主要分类财务（Finance），次要分类效率（Productivity，可选）；内容版权按实际选；年龄分级问卷按实际填（预期 4+，以问卷结果为准）；隐私政策 URL 和营销 URL 使用下面 C 的 Pages 地址。

### B2. 一个非消耗型「账页 Pro」（需要你操作）

- [ ] 在 App Store Connect 建**一个 Non-Consumable** 商品，商品 ID **必须**是 `com.personalledger.ios.pro`。
- [ ] 本地化、参考名称与价格按 [内购设置表](app-store/in-app-purchases.zh-CN.md)。本地 28.00 只是 StoreKit Testing 价格，不是正式定价。
- [ ] 为计划销售的所有店面启用这个 Pro 商品：**中国大陆、美国、加拿大、英国 / 欧盟各店面、香港、台湾、日本**及 App 可用的其他地区（以你的最终销售范围为准）。
- [ ] 将该商品加入 1.8.5 的 App 内购买项目提交区，确认状态可用于 Sandbox 测试。
- [ ] 在 Users and Access → Sandbox 创建专用 Sandbox 测试员。不要用真实个人 Apple Account 凭据做测试或把它写进仓库。

### B3. 真实设备 + StoreKit Sandbox（需要你操作；P0 阻塞）

1. **覆盖升级（不要卸载）**：先退出 App，用现有方式只读复制 `Library/Application Support/PersonalLedger/`；对照已有记录的 **9059 笔 / 163 个分类 / SHA-256 `39c753bc…728319`**（这是此前 v1.8.3 的读数，你自己再核对），记下升级前基准。用你的开发团队签名 Release 构建，再 `xcrun devicectl device install app --device <你本机的设备>` 覆盖安装；打开确认版本 1.8.5 (18)，不新增、不改写账单，再次复制并比较数据库哈希与笔数。

```bash
# 仅在本机 shell 使用，勿把 DEVICE 写进仓库；路径以你导出的构建为准
DEVICE=<你的设备 UDID 或名称>
xcrun devicectl device copy from --device "$DEVICE" \
  --domain-type appDataContainer --domain-identifier com.personalledger.ios \
  --source "Library/Application Support/PersonalLedger" \
  --destination ./ledger-readonly-before
shasum -a 256 ./ledger-readonly-before/ledger.sqlite
# 覆盖安装：xcrun devicectl device install app --device "$DEVICE" /path/to/PersonalLedger.app
```

2. **全新安装**：用备用 iPhone，或在确认已有可恢复备份且你明确同意后清空测试设备；**不要在存有真实账本的主力机上卸载 App**。验证空账本、首次记一笔、搜索、图表、语言切换。
3. **中英文切换**：我的 → 语言，切换 English / 简体中文，检查各主要页面的静态文案、日期和数字格式；用户数据与预置分类名不自动翻译是当前已知行为。
4. **免费状态与 Pro 门禁**：未购买 Pro 时，确认记一笔、明细、搜索、趋势、分类统计、手动多币种、完整 JSON 导出 / 完整替换恢复、应用锁、语言与外观可用；自动备份、范围备份 / 选择性合并、自定义分类图标、顶部指标自定义会进入「账页 Pro」页而不是直接开放。
5. **购买 Pro 与恢复**：在 Sandbox 完成一次非消耗型购买，确认门禁解除，退出重启仍为 Pro；重装后用「恢复购买」恢复；没有购买时点恢复应显示找不到可恢复购买。
6. **自动备份到文件 / iCloud Drive**：先在测试数据上购买 Pro，再启用自动备份，选择本机目录和 iCloud Drive 文件夹各测一次；确认文件是 `.plbackup`、能在“数据管理”被选回、恢复路径正确。不要把它描述为云同步；验证 provider 可用性，并注意备份是明文。
7. **Face ID / Touch ID / 设备密码**：在真机开启应用锁，退出后台再进入，验证验证提示、宽限时长、App 切换器遮罩与取消后的行为。没有生物识别时可回退设备密码，不要用模拟器结果替代。
8. **StoreKit Sandbox（续）**：对唯一商品 `com.personalledger.ios.pro` 验证购买成功、取消、失败分支与“商品未配置 / 不可用”空态；验证免费核心不被锁。具体矩阵见 [内购设置表](app-store/in-app-purchases.zh-CN.md)。记录设备 OS、App 构建、店面、测试账号类型（不是账号）和截图 / 日志；**真实 Sandbox 未跑完就不勾这项**。
9. **真机 UI 自动化（如可）**：保持设备解锁，开发者设置中启用 UI 自动化；此前遇到过 XCTest runner 握手 code 74 / 自动锁屏。失败就记录，不要用模拟器结果代替真机结果。
10. **证据记录**：把结果追加到一个新的验收报告（不要写 Apple 账号、验证码、Team ID、证书或设备 UDID）。账本哈希不变、无新增崩溃日志、版本号正确，三项都要记。

### B4. 签名、上传和 TestFlight（需要你操作）

- [ ] Xcode 选中自己的 Team；确认 Bundle ID `com.personalledger.ios`、Marketing Version 1.8.5、Build 18；`ITSAppUsesNonExemptEncryption=false` 已存在（但出口合规问卷仍按实际回答）。
- [ ] Product → Archive；Organizer → Validate App → Distribute App → App Store Connect → Upload。或使用你惯用的签名上传流程。上传后用邮件 / App Store Connect 确认没有隐私清单 warning。
- [ ] 等 Processing 完成，在 TestFlight 填写测试信息、合规、测试组；内部测试先跑，外部测试按 TestFlight 审核流程。
- [ ] 把构建交给 TestFlight 前，不要改销售地区或提交 App Review；正式提交由你本人完成。

### B5. 商店页面与提交（需要你操作）

- [ ] 录入 [metadata.zh-Hans.md](app-store/metadata.zh-Hans.md) 和 [metadata.en-US.md](app-store/metadata.en-US.md) 的所有字段；检查字数与名称是否被占用（Ledger 若不可用/被拒，换用 “Ledger: Local-first ledger”）。
- [ ] 上传当前截图（1206×2622，iPhone 17 Pro 模拟器，隔离演示数据）。**不要使用 V1.3 的 `home-v1.3.png` / `feature-tour.gif` 做当前商店图。** 英文本地化截图建议补一套；没有时 App Store 可能回退主语言。
- [ ] App Privacy 按 [privacy-label.zh-CN.md](app-store/privacy-label.zh-CN.md) 的建议填「不收集数据」；提交前确认当前构建仍无分析 / 网络 / 新 SDK。
- [ ] App 审核信息填入 [审核备注](app-store/app-review-notes.zh-Hans.md) 的文案与真实联系人（联系方式不提交进仓库），演示账号不需要。
- [ ] 在版本页确认唯一的 **账页 Pro** 非消耗型 IAP 已加入提交；附加构建；按你的判断提交审核。**未经你授权，本次没有提交审核或修改销售地区。**
- [ ] 审核通过后决定手动 / 自动发布，并确认 App Store 页面、隐私政策 URL、支持 URL 和版本号。

### B6. 中国大陆：ICP 需求确认与 App 合规（需要你操作）

- [ ] 建议路径：**同一条 App 记录、同一个 binary**；目标地区包含中国大陆、美国、加拿大、英国 / 欧盟、香港、台湾、日本，按 App Store Connect 的可用性设置逐一勾选。
- [ ] **先确认这个 App 是否真的必须 ICP。** Apple 的字段说明是“部分 App”需有效 ICP；中国互联网协会的备案问答说单机不联网 App / 小程序无需核准。这个 App 本地优先、无开发者服务器，但含 StoreKit Pro 与可选的 iCloud Drive / 文件备份。可向 Apple 开发者支持 / App Store Connect Support 咨询豁免，或确认是否按单机处理；不要仅因“没有服务器”就假定免备案，也不要先说一定需要备案。
- [ ] 如被要求：登录工信部 ICP/IP 地址/域名信息备案管理系统 `https://beian.miit.gov.cn/`，按其中的 App 备案入口或你的网络接入服务商要求提交；准备真实主体证件、联系人、App 名称、Bundle ID / 签名信息、服务类别、域名 / 接入信息（如适用），以系统和接入商当期要求为准。GitHub Pages 不是国内接入。
- [ ] 备案通过后，在 App Store Connect → **App 信息 → App 和合规信息（App and Compliance Information）→ ICP 编号**填写编号；核对它与简体中文元数据的名称、主体一致。参考：<https://developer.apple.com/cn/help/app-store-connect/reference/app-information/app-and-compliance-information>。
- [ ] 没有有效 ICP 编号（且尚未获得豁免确认）之前，**不要**把中国大陆加入销售地区，也不要填写不真实编号。其他地区不受影响。
- [ ] 在 App Store Connect 的 **App 合规** 页完成 2026 年新增的中国大陆声明：本 App 的 AI 生成 / 合成内容选「否」，安全评估选「否」（当前没有相关功能）。检查是否还需验证主体信息。
- [ ] 如选择欧盟等地区，按 App Store Connect 实际要求回答 DSA trader 等问卷；不要默认所有地区都合规。

### B7. 审核通过后再做推广与度量（需要你操作）

- [ ] 用真实 `<APP_STORE_LINK>` 替换所有草稿中的占位符；确认五个 Pages URL 200。
- [ ] 按[推广素材包](marketing/README.zh-CN.md)的顺序；不要在审核前大规模发帖。先 TestFlight，再公开。
- [ ] App 有下载至少 24 小时后，在 App Store Connect → Analytics → Acquisition → Campaigns 建各渠道 `ct`；`pt`、`ct` 不要伪造。看 impressions → product page views → first-time downloads / conversion，以及留存与崩溃；小样本不当结论。详见 [campaign 链接](marketing/campaign-links.zh-CN.md)。
- [ ] GitHub → 仓库 Settings → Social preview → 上传 `docs/marketing/social-preview.png`（1280×640，仓库 API 不提供该设置；本次桌面会话锁定，未用网页 UI 操作）。它是可选项，不影响审核。

## C. 仍然阻塞上架的风险

| 级别 | 风险 / 未完成项 | 处理 |
| --- | --- | --- |
| P0 | 真实设备 1.8.5 覆盖升级、全新安装、中英文、免费门禁、Pro 购买 / 恢复、自动备份、Face ID 未验收 | 按 B3 执行并留证；没有通过就不提交 |
| P0 | 真实 App Store Connect / StoreKit Sandbox 的 Pro 购买成功 / 取消 / 失败 / 未配置、恢复购买和免费门禁未验证；IAP 可能还没创建 | 按 B2、B3 执行；不要把本地 StoreKit Testing 当成 Sandbox |
| P0 | App Store 记录、审核联系人、上传构建、TestFlight 都需你操作 | 按 B1/B4/B5 顺序 |
| P0 | 中国大陆的 ICP 需求 / 豁免未确认，App 合规声明未完成 | 先确认 Apple 要求；无编号且未获豁免确认前不加中国大陆；2026 合规声明如实填 |
| P1 | 英文 App 名称 `Ledger` 可能与现有名称 / 商标冲突或被要求改名 | 先试 App Store Connect 唯一性校验；用备选 `Ledger: Local-first ledger`，不伪造可用性 |
| P1 | 真机 UI 自动化曾遇 XCTest code 74 / 自动锁屏 | 保持解锁，必要时只做手动流程；不能用模拟器冒充 |
| P1 | Privacy Policy / Support 是 GitHub Pages，如 Pages 未启用则 URL 404 | 启用 Pages 并逐 URL 验证 200 后才填 App Store Connect |
| P2 | 英文本地化商店截图尚未单独准备 | 可选但建议；没上传可能回退主语言，不是阻塞，但不能声称英文截图已完成 |
| P2 | 自动备份 provider 兼容性与 App Store 页面版本 / 截图随更新变化 | 真机分别测 iCloud Drive 与文件；上线后每次发版重截 |

## D. 交付记录（每次发布前更新）

- 版本 / 构建：**1.8.5 (18)**；`v1.8.5` tag 已推送，GitHub Release 已创建；保留 `v1.8.4` / `v1.8.3` 在原提交。
- 2026-12-20 托管 CI：**110 个单元测试通过**：<https://github.com/skago/personal-ledger/actions/runs/50591263475>。
- 提交与推送：见 `git log --decorate -3`、`git show-ref --tags`；本次没有 force push / 改历史 tag。
- 本地单元测试日志：`.build/verify-v185-unit.log`；UI 最终全量：`.build/verify-v185-ui.log`（结果在最终交付消息中补记）。
- 未完成的外部项：以 B 部分的未勾选状态为准。**不要把这一份“可执行清单”理解为已经提交审核。**

## E. 不要把什么写进仓库

Team ID、证书 / 描述文件、Apple Account、验证码、设备 UDID、真实账本内容、收据、真实 Sandbox 账号密码。测试只使用隔离演示数据；不要卸载主 App 或清空真实账本。
