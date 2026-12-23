# 账页 / Ledger

> **P0–P3 已关闭，当前为 1.8.8：所有现有功能免费；Pro 暂未开放购买。** P4.0 / P4.0.1 已通过独立审核；负责人已正式批准 P4.1。**P4.1.1 已通过独立审核；P4.1.2 月度回顾正式界面（两个入口、相关账单、金额隐藏）已实现并等待独立审核。P4.1.3 质量 / 三语 / 隐私 / 完整回归收口已完成（2026-12-22），等待独立审核。** 详情：[P4.1.3 质量报告](docs/product/P4.1.3-QUALITY-REPORT.md) · [测试报告](docs/product/P4.1.3-TEST-REPORT.md) · [截图索引](docs/product/P4.1.3-SCREENSHOT-INDEX.md) · [P7 发布准备](docs/product/P7-RELEASE-READINESS.md) · [P4.1.2 UI 实现](docs/product/P4.1.2-UI-IMPLEMENTATION.md) · [P4.1.2 测试报告](docs/product/P4.1.2-TEST-REPORT.md) · [P4.1.1 数据引擎](docs/product/P4.1.1-DATA-ENGINE.md) · [P4.1 实施计划](docs/product/P4.1-IMPLEMENTATION-PLAN.md) · [P2 数据安全报告](docs/product/P2-DATA-SAFETY.md) · [P3 本地化与支持报告](docs/product/P3-LOCALIZATION-SUPPORT.md) · [可交互原型](docs/prototypes/p4-financial-review/index.html)。

**本地优先的 iPhone 个人记账 App。没有账号、没有广告、没有追踪。**
**A local-first personal ledger for iPhone. No account, no ads, no tracking.**

[English](README.md) · [隐私政策](docs/privacy/zh-Hans/index.md) · [支持](docs/support/zh-Hans/index.md) · [App Store 提交材料](docs/app-store/README.zh-CN.md) · [发布准备](docs/product/P7-RELEASE-READINESS.md) · [更新日志](CHANGELOG.zh-CN.md) · [文档索引](docs/README.zh-CN.md) · [架构](ARCHITECTURE.zh-CN.md) · [贡献指南](CONTRIBUTING.zh-CN.md) · [安全策略](SECURITY.zh-CN.md) · [MIT](LICENSE)

> **发布状态（2026-12-22）：尚未上架。** 当前是 **1.8.8 (Build 21)** 发布候选，数据库 schema v7。还没有公开的 App Store 或 TestFlight 版本，所以下面没有可点击的下载链接。P4.1.3 本地模拟器验收通过；P7 仍为 **NO-GO for submission**，须先完成 [P7-OWNER-ACTIONS.md](docs/product/P7-OWNER-ACTIONS.md) 的负责人行动。仓库名、Xcode 工程名和目标名仍是 `Personal Ledger`；用户看到的 App 名是「账页 / Ledger」。

<p align="center">
  <a href="docs/screenshots/app-store/"><img src="docs/screenshots/app-store/01-ledger-home.png" width="250" alt="账页 1.8.6 明细首页"></a>
  <a href="docs/screenshots/app-store/"><img src="docs/screenshots/app-store/02-one-page-entry.png" width="250" alt="账页 1.8.6 单页记一笔"></a>
  <a href="docs/screenshots/app-store/"><img src="docs/screenshots/app-store/03-category-pie.png" width="250" alt="账页 1.8.6 分类统计饼图"></a>
</p>
<p align="center"><sub>当前界面 · iPhone 17 Pro 模拟器 · 隔离的演示数据 · <a href="docs/screenshots/v1.8.8/">P3 三语截图</a> · <a href="docs/screenshots/p2-data-safety/">P2 数据安全界面</a></sub></p>

## 为什么是本地优先

账本默认只在这台设备上。没有账号、没有广告、没有分析或追踪 SDK、没有开发者服务器、没有 CloudKit，也没有业务网络请求。只有你主动导出，或开启写入所选文件夹的备份，数据才会离开 App 沙盒。

自动备份是**快照**，不是云同步：JSON 完整备份和压缩的 `.plbackup` 都可用于恢复；你选择 iCloud Drive 或其他云盘文件夹时，同步和存储由 iOS 和你自己的云盘账号处理。开发者服务器不会收到你的账本。

应用锁（Face ID / Touch ID / 设备密码）是 iOS 验证的界面门禁，**不是数据库加密**。JSON 与 `.plbackup` 备份是明文（压缩不等于加密）；App 依赖 iOS 的 App 沙盒与设备数据保护。完整说明见[隐私政策](docs/privacy/zh-Hans/index.md)和[安全策略](SECURITY.zh-CN.md)。

## 功能

- **单页记一笔**：收支类型、金额与加减表达式键盘、分类选择面板与常用 / 最近分类快捷入口、日期滚轮、标签、商户和备注。打开「记一笔」先输入金额，不强制先选分类。
- **明细**：混合流水，年 / 季 / 月 / 周 / 自定义时间范围；按日 / 周 / 月 / 季 / 年分组。
- **图表**：收支双折线趋势，点选联动汇总与明细。右上角常驻**饼图按钮**直接打开分类统计（不是“更多”菜单）。分类统计始终显示图表，可切换条形图 / 饼图：饼图是可按住拖动的环形图，六点钟指针选中分类，圆心始终显示总计，下方显示选中分类的占比、金额与明细入口；条形图是按金额排序的彩色进度条榜单，点分类行直接进入对应明细。
- **分类图表颜色**：每个分类优先使用自己的配置色；同色冲突时按当前图表的金额顺序使用未占用的 fallback 色，不表示收入 / 支出。
- **搜索**：关键词、收支类型、分类、标签和金额上下限；筛选状态跨详情保留，分页加载。
- **多币种**：ISO 4217 交易货币、币种小数位、手动汇率快照、已存汇率预填、未换算金额单独展示、基准货币切换（schema v7）。**交易货币输入默认隐藏**，要在「我的 → 货币与汇率 → 记一笔时显示交易货币」里开启；开启前新账只用基准货币。
- **数据与备份（免费）**：完整 JSON 导出 / 完整替换恢复；自定义范围备份与选择性合并（同 ID 默认跳过，可选覆盖）；`.plbackup` 压缩快照恢复。分类、标签、常用配置、设置、汇率和分类图标都包含在完整备份里。范围合并要求同基准货币且只支持 schema v7 备份，按交易 ID 判重。
- **安全副本与回滚（1.8.7）**：恢复或导入前先生成一份新安全副本；「数据管理 → 安全副本」可查看大小、可读账单数、日期范围和详情，并支持导出、用所选副本恢复、二次确认删除。损坏文件逐条隔离；历史副本从不自动删除。安全副本只在 App 沙盒，不能当独立备份。
- **CSV 导出 / 导入（1.8.7，免费）**：导出保留原始 / 基准金额、币种、历史汇率快照和未换算状态；导入提供字段映射、显式默认币种确认、带行号的错误、预览计数、确定 / 疑似重复控制、保留记录 ID、导入前安全副本和单个原子事务。CSV 是可读迁移格式，不是完整应用备份。
- **应用内备份提醒（1.8.7）**：只在数据管理内的非阻断卡片，默认 30 天（7 / 30 / 90 / 关闭），可稍后 7 天提醒，直接导出完整备份。本机快照、CSV、范围备份、安全副本不算；不申请通知权限、不推送。
- **自动备份（免费）**：可选地把压缩快照写到本机、iCloud Drive 或系统「文件」选择器中的其他文件夹；可保留最近 5 / 10 / 20 份；支持合并触发与手动「立即备份」。这是快照，不是多设备合并同步。
- **应用锁**：打开 App 时使用 Face ID、Touch ID 或设备密码验证；离开后台后可立即 / 1 分钟 / 5 分钟重新验证；App 切换器中遮挡账本内容。不是 App 专用 PIN，也不加密数据库。
- **语言**：界面文字可在简体中文 / English 间即时切换，日期和数字跟随 locale。用户数据（包括预置分类名）不会自动翻译。
- **我的**：顶部指标可自定义 1–4 个；分类、标签、常用商户和相册分类图标可自定义；可恢复显示默认值而不删除业务数据。
- **全部现有功能免费；Pro 一次买断为未来新增功能保留**：记账、明细、搜索、收支趋势、分类统计、手动多币种、完整 JSON 备份 / 恢复、范围备份与选择性合并、自动备份、自定义分类图标、顶部指标、应用锁、语言与外观全部免费。Pro 是一次买断、不是订阅；当前没有已批准并完成验收的 Pro 专属权益，因此**暂未开放购买**，首发不展示可购买商品。

## 下载与上架状态

| 渠道 | 当前状态 |
| --- | --- |
| App Store | **尚未上架**，没有可用的商店链接。上架后这里只放真实链接。 |
| TestFlight | **尚未开放**，没有公开邀请链接。 |
| GitHub Releases | 记录版本说明和 tag；不提供可安装的 iOS 包。请用 Xcode 自行构建。 |
| 源码 | [github.com/skago/personal-ledger](https://github.com/skago/personal-ledger) |

当前版本：**1.8.8 (Build 21)**。1.8.8 在 1.8.7 免费基线上包含 P3 三语 / 支持工作与 P3.6 无障碍 / 文案修复；所有现有功能仍免费，Pro 仍留待未来获批的权益，暂不开放购买。P4.0 / P4.0.1 不新增 Swift 功能、门禁或 schema 变更。详细变化见[更新日志](CHANGELOG.zh-CN.md)与 [P4.0 / P4.0.1 决策记录](docs/product/P4.0-DECISIONS.md)。

> 真机与商店状态：本轮之前，v1.8.3 (Build 16) 曾在真实 iPhone 15 Pro 上覆盖安装、启动并复核版本 / 账本 / 崩溃日志。2026-12-20 本次只读复核时设备仍为 v1.8.3 (16)，只读复制的 `ledger.sqlite` 仍为 9,059 笔交易 / 163 个分类，SHA-256 `39c753bc…728319`；没有写入真实账本，临时副本核对后已删除。**1.8.8 真机验收尚未做**，最近的真机验收没有完整跑 UI 自动化；真实 App Store Connect / StoreKit Sandbox 交易**尚未验证**。模拟器回归基线见下文。

## 运行

要求：macOS、**Xcode 27.2**、iOS 17+ 模拟器；[XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.49.1。SwiftPM 依赖为 GRDB 7.12.1、ZIPFoundation 0.9.21（用于旧 XLSX 读取，当前没有用户入口）。

```bash
git clone https://github.com/skago/personal-ledger.git
cd personal-ledger
xcodegen generate
open PersonalLedger.xcodeproj
```

`project.yml` 是源文件清单与构建设置的唯一来源；增加 / 删除文件后重新运行 `xcodegen generate`。真机运行请在 Xcode 选择你自己的 Development Team；仓库中的 `DEVELOPMENT_TEAM` 故意留空。若 `com.personalledger.ios` 已被占用，请改 `PRODUCT_BUNDLE_IDENTIFIER`。不要把个人 Team、描述文件或设备标识提交进仓库。

```bash
# 仅构建模拟器
xcodebuild build -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath .build/DerivedData CODE_SIGNING_ALLOWED=NO
```

## 测试

2026-12-23 审核修复后的模拟器基准：**263 个单元测试 + 88 个 UI 测试方法**全部通过（主回归与焦点 / 矩阵 / 设备批次合并统计；见 [P4.1.3 测试报告](docs/product/P4.1.3-TEST-REPORT.md) 与 [审核修复报告](docs/product/P4.1.3-REVIEW-FIX.md)）。UI 测试用 `-uiTesting` 的独立临时数据库与测试偏好，不碰真实账本；自动备份和应用锁偏好使用独立 suite。P4.0 / P4.0.1 仅文档 + HTML 原型，未重跑这些测试。当前测试基线、真机待办与已知差异见[开发 / 测试公共规范](docs/development-testing-conventions.zh-CN.md)和[发布准备](docs/product/P7-RELEASE-READINESS.md)。`PrivacyManifestTests` 会检查 App bundle 内的隐私清单。

```bash
# 单元测试（iPhone 17，iOS 26.2）
xcodebuild test -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.2' \
  -derivedDataPath .build/DerivedData -only-testing:PersonalLedgerTests \
  CODE_SIGNING_ALLOWED=NO

# UI 测试（iPhone 17 Pro，iOS 26.5）
xcodebuild test -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -derivedDataPath .build/DerivedData -only-testing:PersonalLedgerUITests \
  CODE_SIGNING_ALLOWED=NO
```

模拟器全量 UI 测试长期使用 iPhone 17 Pro（iOS 26.5），单元测试使用 iPhone 17（iOS 26.2）。`.github/workflows/ci.yml` 在 push / PR 时运行 `xcodegen generate` 和单元测试；此前 v1.8.5 的托管运行（Xcode 26.6，iOS 26.2 模拟器，`-testLanguage zh-Hans -testRegion CN`）110 项通过：<https://github.com/skago/personal-ledger/actions/runs/50591263475>。v1.8.6 仅本地验证、未推送，因此没有新的 hosted run。真机 UI 测试还需要 iPhone「设置 → 开发者 → 启用 UI 自动化」并保持解锁；此前多次遇到 XCTest runner 握手 code 74 / 自动锁屏，因此不能把模拟器结果当成真机 UI 已验证。

## 技术结构

单向依赖：

```text
Features / Components  →  AppModel / AppRouter  →  Data / Services  →  Domain  →  SQLite (GRDB)
```

核心数据保存在 App 沙盒内的本地 `ledger.sqlite`（schema v7）；完整备份包含账本、设置、图标与汇率历史。应用没有账号、开发者服务器、CloudKit、广告 / 分析 SDK 或业务网络请求。StoreKit 只用于可选的 Pro 权益检查（当前暂无可售权益，页面不加载商品）。自动备份启用的文件写入只发生在你选择的目录。

完整分层、数据流、数据库不变量、常见修改配方与已知技术债见 **[ARCHITECTURE.zh-CN.md](ARCHITECTURE.zh-CN.md)**；截至 V1.3 的完整交互规格见 [UX 规格 V1.3](docs/ux-interaction-spec-v1.3.zh-CN.md)；V1.4 新增功能见 [自动备份与应用锁](docs/auto-backup-and-app-lock.zh-CN.md)；选择性备份与恢复见 [自定义备份与合并恢复](docs/custom-backup-and-merge-restore.zh-CN.md)。

## 隐私与安全

- 无账号、无广告 / 追踪 SDK、无开发者服务器、无 CloudKit、无业务网络请求。数据默认只在本机。
- 备份只有在用户主动操作时才写出；JSON / `.plbackup` 仍是明文数据（压缩不是加密）。iCloud Drive 或第三方文件夹由其服务商与你的账号保护。
- 应用锁是 iOS 设备验证的界面门禁，**不会加密 `ledger.sqlite`**。安全模型与漏洞报告方式见 [SECURITY.zh-CN.md](SECURITY.zh-CN.md)；不要在公开 Issue 里贴真实账本内容或设备标识。
- required-reason API 的逐类审计见 [required-reason 审计](docs/app-store/privacy-manifest-audit.zh-CN.md)。当前隐私标签建议是「不收集数据」，但最终答案以你在 App Store Connect 填写并核对的结果为准。

## 已知边界

- iOS 17+，iPhone only（`TARGETED_DEVICE_FAMILY = 1`），无 iPad / Mac 版；schema v7。
- **汇率为手动维护**，不会自动联网取汇率；`Domain/CurrencyModels.swift` 只预留了未来 provider 接口。
- **没有云同步或账号系统**。自动备份是快照，不是多设备合并；文件夹备份依赖系统“文件”选择器，各家 provider 的兼容性需要在真机确认。
- 旧 CSV / XLSX 导入与 CSV 导出代码及测试为兼容保留，**当前没有用户入口**；现在的手动导出是 JSON 完整备份与自定义范围备份。
- 选择性合并要求备份与当前账本的基准货币一致，只支持 schema v7 备份；更旧的备份请用完整替换升级。按交易 ID 判重，不按金额 / 日期猜重复。
- 界面语言可即时切换；用户数据（包括预置分类名）不会自动翻译。
- **尚无 App Store / TestFlight 上架**；真实 App Store / Sandbox 购买与最近的真机 UI 自动化尚未完整验证。App Review 还需要用户本人完成账号、商品、备案与提交动作。
- 数据安全：不要卸载主 App，也不要用测试清空真实账本。UI 测试只使用自己的 `-uiTesting` 隔离数据库。

## 文档

- [隐私政策（简体中文）](docs/privacy/zh-Hans/index.md) · [Privacy Policy](docs/privacy/index.md) · [支持（简体中文）](docs/support/zh-Hans/index.md) · [Support](docs/support/index.md)
- [App Store 提交材料](docs/app-store/README.zh-CN.md) · [产品发布审计](docs/product/RELEASE.md) · [推广素材](docs/marketing/README.zh-CN.md)
- [文档索引](docs/README.zh-CN.md) · [架构说明](ARCHITECTURE.zh-CN.md) · [更新日志](CHANGELOG.zh-CN.md) · [开发 / 测试规范](docs/development-testing-conventions.zh-CN.md)

公开站已上线（GitHub Pages，2026-12-20 四个 URL 返回 200）：<https://skago.github.io/personal-ledger/>；隐私政策 <https://skago.github.io/personal-ledger/privacy/zh-Hans/>；支持 <https://skago.github.io/personal-ledger/support/zh-Hans/>。

## 贡献与许可证

欢迎 Issue 和 PR，请先读 [CONTRIBUTING.zh-CN.md](CONTRIBUTING.zh-CN.md)。改动尽量聚焦；提交前跑对应测试，数据库 / 备份改动必须保持旧数据可升级。

**许可证：** [MIT](LICENSE) © 2026 skago。可自由使用、修改、再分发（含商业用途），保留版权与许可证声明即可。
