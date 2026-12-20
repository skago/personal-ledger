# 为 账页 / Ledger 做贡献

> [English](CONTRIBUTING.md) · **简体中文**

感谢你的关注。欢迎提交 Issue 和 Pull Request。项目由维护者在业余时间维护，因此**范围聚焦、说明清楚**的改动最容易评审。

## 开始之前

- 先读 [ARCHITECTURE.zh-CN.md](ARCHITECTURE.zh-CN.md)，了解分层、数据不变量和常见修改配方。
- 修改界面行为、金额/日期展示或钻取导航前，先读 [开发与测试公共规范](docs/development-testing-conventions.zh-CN.md)。
- 小 bug 修复与文档改进可以直接提 PR。较大的功能或数据模型变更请先开 Issue 讨论范围与迁移影响。
- 提交贡献即表示你同意其按项目的 [MIT 许可证](LICENSE) 提供。无需签署 CLA。

## 开发

要求：macOS、Xcode 27.2（1.8.6 构建所用版本）、iOS 17+ 模拟器，以及 [XcodeGen](https://github.com/yonaskolb/XcodeGen)（仓库内工程由 2.49.1 生成）。

```bash
xcodegen generate
open PersonalLedger.xcodeproj
```

`project.yml` 是 target 与源文件的唯一事实来源。不要手改生成的 `PersonalLedger.xcodeproj`；改完 `project.yml` 后重新生成。提交文件中的 `DEVELOPMENT_TEAM` 保持为空。在 Xcode 中选择你自己的 Team，或在命令行传 `DEVELOPMENT_TEAM=<YOUR_TEAM>`。不要提交个人签名身份、描述文件或设备 UDID。

## 测试

```bash
# 单元测试（v1.8.6 共 115 项；包含 StoreKit Testing 与万行性能基线）
xcodebuild test -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath .build/DerivedData -only-testing:PersonalLedgerTests \
  CODE_SIGNING_ALLOWED=NO

# UI 测试（v1.8.6 共 48 项；通过 -uiTesting 使用隔离数据目录）
xcodebuild test -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath .build/DerivedData -only-testing:PersonalLedgerUITests \
  CODE_SIGNING_ALLOWED=NO
```

发布前请跑完整模拟器测试集。UI 测试依赖现有的 accessibility identifier；不要在不更新测试的情况下改名。StoreKit 成功购买测试使用本地 `LedgerPro.storekit` 配置。

## 修改规则

- **金额使用整数最小单位；禁止二进制浮点。** `amount_minor` 始终是原币金额，`base_amount_minor` 是换算后的基准金额。绝不能把 `unconverted` 交易悄悄按 1:1 计入合计。读侧汇总一律走 `statisticalBaseMinor`。
- **schema 变更只追加。** 在 `Data/Migrations.swift` 新增 `vN_…` 迁移，更新 `currentSchemaVersion`、`LedgerBackup` 的 schema 预期与测试里的 schema 断言；补旧 schema 升级测试与 JSON 备份 round-trip。不要修改已有迁移。
- **保持备份兼容。** 旧账本与旧备份必须仍能恢复。字段变更时同步修改 `Services/BackupService.swift` 与其测试。
- **本地化：** 每个新可见字符串都要在 `Resources/Localizable.xcstrings` 中填英文，并同步 `Resources/LocalizationFallback.json` 以支持动态/模板字符串。业务数据不翻译。
- **UI 流程：** 沿用现有的返回/导航约定；页面状态放在 SwiftUI 中，用 `AppModel.dataDidChange` 作为刷新总线。不要只是为了形式而再引入一层架构。
- **隐私/网络：** 不要新增分析、追踪或网络请求。App 是 local-first；StoreKit Pro 权益检查是唯一可选的 Apple 服务（当前未开放购买）。

## Pull Request

- 保持改动聚焦；说明改了什么、怎么测试的，以及任何迁移/兼容性影响。UI 改动附截图或短视频更好。
- 带上测试更新。若某项测试没跑（例如真机 UI 自动化权限问题），请明确说明。
- 不要提交构建产物（`dist/`、`build/`、`.build/`）、个人 Team ID 或用户数据截图。
- API 命名与文件拆分遵循 `ARCHITECTURE.zh-CN.md`；优先做小范围、机械性的重构，且与功能改动分开测试。
