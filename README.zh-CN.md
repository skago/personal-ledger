# Personal Ledger

**Simple. Private. Yours.** 一款本地优先的 iPhone 个人记账工具：无账号、无广告、无追踪、不上传数据。

[English](README.md) · [文档索引](docs/README.zh-CN.md) · [架构说明](ARCHITECTURE.zh-CN.md) · [UX 规格 V1.3](docs/ux-interaction-spec-v1.3.zh-CN.md) · [更新日志](CHANGELOG.zh-CN.md) · [贡献指南](CONTRIBUTING.zh-CN.md) · [安全策略](SECURITY.zh-CN.md) · [MIT 许可证](LICENSE)

<p align="center">
  <img src="docs/screenshots/feature-tour.gif" width="340" alt="Personal Ledger 功能演示动图：明细、五档时间跨度、快捷菜单、图表、分类选择、记账键盘、多币种、搜索、指标与中英切换">
</p>

*约 16 秒主要功能演示 · [静态首页截图](docs/screenshots/home-v1.3.png)*

## 功能

- **单页记一笔**：收支类型、四列分类网格、Decimal 表达式计算键盘、日期滚轮、标签/商户/备注。
- **明细**：混合流水，年/季/月/周/自定义五档时间跨度与快捷菜单，按日/周/月/季/年分组。
- **图表**：收支双折线趋势，点选联动汇总/明细/分类；明细排序、分类图例、条形/饼图。
- **搜索**：关键词、类型、分类、标签、金额上下限，筛选状态跨详情保留，分页加载。
- **多币种**：ISO 4217 交易货币、币种小数位、手动汇率快照、常用汇率预填、未换算单独展示、安全基准货币切换（schema v7）。
- **数据**：JSON 完整备份/恢复，自定义分类图标，常用分类与商户，全部在本地完成。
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

1.3.0 在 iOS 模拟器的完整回归：**83 个单元测试 + 33 个 UI 测试**全部通过。UI 测试通过 `-uiTesting` 启动参数使用独立临时数据库，不碰真实账本。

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

核心数据保存在 App 沙盒内的本地 `ledger.sqlite`（schema v7）；JSON 备份包含账本、设置、图标与汇率历史。无账号、无服务器、无广告/分析 SDK。唯一可选的外部服务是 StoreKit，只有用户打开打赏页时才会查询。

完整分层、数据流、数据库不变量、常见修改配方与已知技术债见 **[ARCHITECTURE.zh-CN.md](ARCHITECTURE.zh-CN.md)**；产品交互规则见 [UX 规格 V1.3](docs/ux-interaction-spec-v1.3.zh-CN.md)。

## 隐私与安全

- 不要求账号、不含广告/追踪 SDK、无业务网络请求。
- 账本只在本机；依赖 iOS 沙盒与设备数据保护，App 未额外实现数据库加密。JSON 备份/导出是明文，请妥善保管。
- 安全问题请按 [SECURITY.zh-CN.md](SECURITY.zh-CN.md) 使用 GitHub 私有漏洞报告，不要公开贴出账本内容或设备标识。

## 当前边界

- 当前版本 **1.3.0 (Build 5)**，schema v7。
- 汇率为**手动维护**，不自动联网取汇率；`Domain/CurrencyModels.swift` 里只预留了未来 provider 接口。
- 旧 CSV/XLSX 导入与 CSV 导出代码及测试为兼容保留，当前没有用户入口。
- 尚无云同步、账号系统或 App Store/TestFlight 上架；真实 App Store/Sandbox 购买与真机 UI 自动化尚未完整验证。

## 贡献与许可证

欢迎 Issue 和 PR，请先读 [CONTRIBUTING.zh-CN.md](CONTRIBUTING.zh-CN.md)。改动尽量聚焦；提交前跑对应测试，数据库/备份改动必须保持旧数据可升级。

**许可证：** [MIT](LICENSE) © 2026 skago。可自由使用、修改、再分发（含商业用途），保留版权与许可证声明即可。