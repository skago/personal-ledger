# Personal Ledger

**Simple. Private. Yours.** 一款本地优先的 iPhone 个人记账工具：无账号、无广告、无追踪；只有你主动开启文件夹备份后，数据才会离开本机。

[English](README.md) · [文档索引](docs/README.zh-CN.md) · [架构说明](ARCHITECTURE.zh-CN.md) · [UX 规格 V1.3](docs/ux-interaction-spec-v1.3.zh-CN.md) · [更新日志](CHANGELOG.zh-CN.md) · [贡献指南](CONTRIBUTING.zh-CN.md) · [安全策略](SECURITY.zh-CN.md) · [MIT 许可证](LICENSE)

<p align="center">
  <img src="docs/screenshots/feature-tour.gif" width="340" alt="Personal Ledger 功能演示动图：明细、五档时间跨度、快捷菜单、图表、分类、记账键盘、多币种、搜索、指标、自动备份、应用锁与中英切换">
</p>

*约 20 秒主要功能演示 · [静态首页截图](docs/screenshots/home-v1.3.png)*

## 功能

- **单页记一笔**：收支类型、金额与 Decimal 表达式计算键盘、分类选择面板与常用/最近快捷入口、日期滚轮、标签/商户/备注。
- **明细**：混合流水，年/季/月/周/自定义五档时间跨度；快捷跨度按宽度横排显示，放不下的收进“更多”菜单；按日/周/月/季/年分组。
- **图表**：收支双折线趋势，点选联动汇总/明细；明细排序。完整分类统计从右上角“更多”菜单进入独立二级页，保留类型/层级切换、图例、条形/饼图与分类明细。
- **搜索**：关键词、类型、分类、标签、金额上下限，筛选状态跨详情保留，分页加载。
- **多币种**：ISO 4217 交易货币、币种小数位、手动汇率快照、常用汇率预填、未换算单独展示、安全基准货币切换（schema v7）。
- **数据**：JSON 完整备份/恢复，自定义分类图标，常用分类与商户，全部在本地完成。
- **自动备份**：可选把压缩快照写入本机、iCloud Drive 或系统“文件”选择器中的其他云盘文件夹；保留最近 5/10/20 份，数据变更后合并触发，也可手动“立即备份”。恢复同时支持 JSON 与 `.plbackup`。
- **自定义导出与选择性恢复**：按日期范围、收支类型或所选分类导出范围备份（v2）。任意备份都可以选择范围后**合并**进当前账本（默认跳过同 ID，可选覆盖同 ID），完整备份也仍可完整替换。合并不会删除范围外数据，也不会修改应用设置。
- **应用锁**：打开 App 时使用面容 ID、触控 ID 或 iPhone 密码验证；离开后台后可选立即 / 1 分钟 / 5 分钟重新验证，并在 App 切换器中遮挡账本内容。这是 iOS 系统验证，不是 App 专用密码。
- **语言**：简体中文 / English 即时切换，日期和数字跟随 locale。
- **我的**：顶部指标可选 1–4 个，显示偏好恢复默认不会删除业务数据。
- **可选打赏**：StoreKit 四档消耗型打赏，不解锁任何功能。

## 运行

要求：macOS、**Xcode 27.2**、iOS 17+ 模拟器；[XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.49.1。SwiftPM 依赖为 GRDB 7.12.1、ZIPFoundation（用于旧 XLSX 读取）。

```bash
git clone https://github.com/skago/personal-ledger.git
cd personal-ledger
xcodegen generate
open PersonalLedger.xcodeproj
```

`project.yml` 是源文件清单与构建设置的唯一来源；增加/删除文件后重新运行 `xcodegen generate`。真机运行请在 Xcode 选择你自己的 Development Team；仓库中的 `DEVELOPMENT_TEAM` 故意留空。若 `com.personalledger.ios` 已被占用，请改 `PRODUCT_BUNDLE_IDENTIFIER`。不要把个人 Team、描述文件或设备标识提交进仓库。

```bash
# 仅构建模拟器
xcodebuild build -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath .build/DerivedData CODE_SIGNING_ALLOWED=NO
```

## 测试

当前 iOS 模拟器完整回归：**108 个单元测试 + 46 个 UI 测试**（41 个功能流程 + 5 个性能流程）全部通过。UI 测试通过 `-uiTesting` 启动参数使用独立临时数据库，不碰真实账本；自动备份与应用锁的偏好也使用独立测试 suite。实测基线与待办真机验证见 [V1.6 性能与用户体验优化报告](docs/performance-and-ux-report-v1.6.zh-CN.md)。

```bash
xcodebuild test -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath .build/DerivedData -only-testing:PersonalLedgerTests \
  CODE_SIGNING_ALLOWED=NO

xcodebuild test -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath .build/DerivedData -only-testing:PersonalLedgerUITests \
  CODE_SIGNING_ALLOWED=NO
```

真机 UI 测试还需要 iPhone「设置 → 开发者 → 启用 UI 自动化」并保持解锁；我们测试的那台设备因 XCTest runner 握手问题（code 74）未能执行真机 UI 测试，所以不能保证真机开箱即用。模拟器回归是本项目的基线。

## 技术结构

单向依赖：

```text
Features / Components  →  AppModel / AppRouter  →  Data / Services  →  Domain  →  SQLite (GRDB)
```

核心数据保存在 App 沙盒内的本地 `ledger.sqlite`（schema v7）；备份包含账本、设置、图标与汇率历史。无账号、无服务器、无 CloudKit、无广告/分析 SDK，App 没有业务网络请求。启用自动备份后，文件只写入本机或通过系统“文件”选择器选择的文件夹（iCloud Drive 或第三方云盘），同步由 iOS 与云盘提供方处理。StoreKit 只在用户打开打赏页时查询。

完整分层、数据流、数据库不变量、常见修改配方与已知技术债见 **[ARCHITECTURE.zh-CN.md](ARCHITECTURE.zh-CN.md)**；截至 V1.3 的完整交互规格见 [UX 规格 V1.3](docs/ux-interaction-spec-v1.3.zh-CN.md)；v1.4 新增功能见 [自动备份与应用锁](docs/auto-backup-and-app-lock.zh-CN.md)；本轮的选择性备份/恢复见 [自定义备份与合并恢复](docs/custom-backup-and-merge-restore.zh-CN.md)。

## 隐私与安全

- 不要求账号、不含广告/追踪 SDK、无开发者服务器、无 CloudKit、无业务网络请求。
- 账本默认只在本机，依赖 iOS 沙盒与设备数据保护；App 未额外实现数据库加密。JSON 导出与压缩的 `.plbackup` 仍是明文数据（压缩不等于加密）；iCloud Drive 或第三方文件夹由其服务商与你的账号保护。
- 应用锁是 iOS 设备验证的界面门禁，不会加密 `ledger.sqlite`。安全模型详见 [SECURITY.zh-CN.md](SECURITY.zh-CN.md)，报告漏洞请使用 GitHub 私有流程，不要公开贴出账本内容或设备标识。

## 当前边界

- 当前版本 **1.8.3 (Build 16)**，schema v7。V1.8.0 统一金额/日期展示、恢复分类统计钻取返回状态、增加长跨度趋势展开、标记默认/新增分类、把记一笔交易货币改为可选展示，并把顶部指标编辑分为已显示/未展示。V1.8.1 让图表页的日期快捷条与明细完全一致。V1.8.3 将分类图表改为按分类取色并对同色分类自动补齐调色板，不再只用收入/支出两色。V1.8.2 按用户录屏的随手记交互实现：饼图随拖动旋转、底部固定指针选中分类，圆心始终显示总计，下方显示分类占比和金额；条形图是带彩色进度条的排序列表，点击分类行直接进入明细。V1.7.0 精修“记账优先”的首页，V1.7.1 把记一笔改为单页工作台；V1.6.1 修复真实设备 Swift Charts 崩溃，详见 [V1.6.1 真机验收报告](docs/v1.6.1-device-acceptance-report.zh-CN.md) 与 [开发/测试公共规范](docs/development-testing-conventions.zh-CN.md)。
- 汇率为**手动维护**，不自动联网取汇率；`Domain/CurrencyModels.swift` 里只预留了未来 provider 接口。
- 旧 CSV/XLSX 导入与 CSV 导出代码及测试为兼容保留，当前没有用户入口。
- 没有云同步或账号系统；自动备份是快照，不是多设备合并。文件夹备份依赖系统“文件”选择器（iCloud Drive 或第三方云盘），各家 provider 的兼容性需要在真机确认。
- 选择性合并要求备份与当前账本的基准货币一致，只支持 schema v7 备份；更旧的备份请用完整替换升级。合并冲突只按交易 ID 判断，不会按金额/日期猜重复。
- 尚无 App Store/TestFlight 上架；真实 App Store/Sandbox 购买与真机 UI 自动化尚未完整验证。

## 贡献与许可证

欢迎 Issue 和 PR，请先读 [CONTRIBUTING.zh-CN.md](CONTRIBUTING.zh-CN.md)。改动尽量聚焦；提交前跑对应测试，数据库/备份改动必须保持旧数据可升级。

**许可证：** [MIT](LICENSE) © 2026 skago。可自由使用、修改、再分发（含商业用途），保留版权与许可证声明即可。
