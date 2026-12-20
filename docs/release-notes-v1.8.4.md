# 账页 / Ledger 1.8.4 (Build 17)

**状态：发布准备版本。App Store / TestFlight 尚未上架。** 这个 GitHub Release 只记录源码、文档与验证状态，不附带可安装的 iOS 包。

## 简体中文

这是首次 App Store 提交前的隐私与文档版本，不新增产品功能，数据库 schema 仍为 v7。

- **补齐隐私清单**：`PrivacyInfo.xcprivacy` 现在声明 `NSPrivacyAccessedAPICategoryUserDefaults` / `CA92.1`，覆盖 App 自己的 UserDefaults 偏好、时间范围、自动备份状态与书签、应用锁开关。逐类审计确认 App 自身代码没有使用文件时间戳、磁盘空间、系统启动时间或 active keyboard API；没有新增追踪或数据收集。新增 `PrivacyManifestTests`。
- **公开隐私与支持页面**：新增[简体中文隐私政策](https://skago.github.io/personal-ledger/privacy/zh-Hans/)、[English Privacy Policy](https://skago.github.io/personal-ledger/privacy/)、[支持](https://skago.github.io/personal-ledger/support/zh-Hans/)与 [Support](https://skago.github.io/personal-ledger/support/)。
- **App Store 材料**：中英文商店元数据、App 审核备注、隐私标签建议、内购设置表、截图计划与 required-reason 审计在 `docs/app-store/`。
- **修正「关于账页」**：去掉当前没有入口的 CSV 导出措辞，改为完整 JSON 备份与 JSON / .plbackup 恢复。
- **README**：统一为「账页 / Ledger」，更新当前 V1.8.4 截图、图表 / 备份 / 隐私说明与已知边界。
- **验证**：模拟器完整回归 **109 个单元测试 + 46 个 UI 测试**通过。新增最小 GitHub Actions 单元测试 CI；2026-12-20 的托管运行（Xcode 26.6、iOS 26.2 模拟器）109 项通过。

仍未验证：1.8.4 的真机覆盖升级 / 全新安装 / Face ID / 自动备份 / StoreKit Sandbox 购买，以及 App Store 审核和工信部 App / ICP 备案。版本号的改动仅因为隐私清单改变了二进制；`v1.8.3` 的提交与 tag 保持不变。

发布前必读：[v1.8.4 发布清单](https://github.com/skago/personal-ledger/blob/main/docs/release-checklist-v1.8.4.zh-CN.md) · [更新日志](https://github.com/skago/personal-ledger/blob/main/CHANGELOG.zh-CN.md) · [源码](https://github.com/skago/personal-ledger)

## English

This is the pre-submission privacy and documentation release. It adds no product features; database schema remains v7.

- **Privacy manifest**: `PrivacyInfo.xcprivacy` now declares `NSPrivacyAccessedAPICategoryUserDefaults` / `CA92.1` for the app's own UserDefaults preferences, time-range selection, automatic-backup state/bookmarks and App Lock flags. A category-by-category audit found no app use of file-timestamp, disk-space, system-boot-time or active-keyboard APIs. No tracking or collection was added. Added `PrivacyManifestTests`.
- **Public pages**: [Privacy Policy](https://skago.github.io/personal-ledger/privacy/), [隐私政策](https://skago.github.io/personal-ledger/privacy/zh-Hans/), [Support](https://skago.github.io/personal-ledger/support/) and [支持](https://skago.github.io/personal-ledger/support/zh-Hans/).
- **App Store pack**: bilingual metadata, Review notes, privacy-label recommendation, IAP setup sheet, screenshot plan and required-reason audit under `docs/app-store/`.
- **About copy fix**: removed CSV-export wording for a path that has no UI; it now describes full JSON backup and JSON / .plbackup restore.
- **README**: renamed to 账页 / Ledger, refreshed to current V1.8.4 screenshots and corrected chart, backup and privacy statements.
- **Verification**: simulator full regression **109 unit + 46 UI tests** passed. Added a minimal GitHub Actions unit-test CI workflow; the hosted run on 2026-12-20 (Xcode 26.6, iOS 26.2 simulator) passed 109 tests.

Still unverified: real-device 1.8.4 upgrade / fresh install / Face ID / automatic backup / StoreKit Sandbox purchases, App Store review and the mainland China MIIT App / ICP filing. The version bump is only because the privacy manifest changes the binary; the `v1.8.3` commit and tag were left untouched.

Read before release: [v1.8.4 release checklist](https://github.com/skago/personal-ledger/blob/main/docs/release-checklist-v1.8.4.md) · [Changelog](https://github.com/skago/personal-ledger/blob/main/CHANGELOG.md) · [Source](https://github.com/skago/personal-ledger)
