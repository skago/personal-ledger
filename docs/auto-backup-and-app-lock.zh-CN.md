# 自动备份与应用锁（v1.4.0）

> [English](auto-backup-and-app-lock.md) · **简体中文**

本文说明 1.4.0 新增两个功能的行为规则与技术边界。数据库 schema 仍为 v7。

## 自动备份

### 目的地

| 目的地 | 文件位置 | 说明 |
| --- | --- | --- |
| 本机 | App `Documents/AutoBackups/` | 可在“文件 → 我的 iPhone → Personal Ledger”查看；删除 App 时一起删除。 |
| 选择的文件夹 | `<所选文件夹>/PersonalLedger Backups/` | 用系统“文件”选择器选任意文件夹：iCloud Drive、Google Drive、OneDrive 等。 |

App 不需要任何云盘登录，也没有 CloudKit 容器或开发者服务器。它通过设备本地的 security-scoped bookmark 写入所选文件夹（书签不进入导出的账本备份）。同步由系统与云盘提供方处理。书签失效或 provider 拒绝访问时，App 显示错误，用户重新选择文件夹。

### 文件格式与恢复

- 自动备份扩展名 `.plbackup`：四个字节的 `PLB1` 头 + `BackupService.encode` JSON 的 zlib 压缩。
- 手动导出仍为可读 JSON。压缩**不是加密**。
- 数据管理恢复选择器同时接受 `.json` 与 `.plbackup`。两者解码为同一个经过验证的备份 DTO，再走原有原子 `BackupService.restore` 路径。
- 自动备份的 DTO 仍是完整 `LedgerBackup`（账本、设置、图标、汇率与汇率历史），不改变 schema。

### 触发与保留

- 数据变更合并：30 秒空闲去抖，一组连续修改只写一份快照，不是每笔交易一份文件。
- App 进入后台时冲刷待处理的合并任务。
- 回到前台时，如果从未成功、上次失败或上次成功超过 24 小时会重试。
- 注册的 `BGAppRefreshTask`（identifier `com.personalledger.ios.autobackup.refresh`）只是机会性请求；由 iOS 决定是否/何时运行，不承诺精确时间。
- 启用后提供手动“立即备份”按钮。
- 保留最近 5、10 或 20 份（默认 10）。清理只考虑名称以 `PersonalLedger-Auto-` 开头的文件，不删除文件夹里的其他文件。
- 这是快照备份，**不是云同步**；恢复仍会覆盖当前账本，并需要用户确认。

### 实际特性

- 备份工作在 detached utility task 中执行，主 actor 只接收状态更新。
- 文件通过 `NSFileCoordinator` 原子写入；写失败保留上次成功状态并记录错误，供下次重试。
- 页面显示上次成功时间、大小、是否正在备份和最新错误。
- 10,000 笔账本的 Debug 模拟器探测：`makeBackup + encode` 83–95ms，JSON 3.52MB，压缩后的 `.plbackup` 约 141KB。修改备份 DTO 后要重测。
- 自动备份设置、书签和状态都是设备本地数据（`UserDefaults` key `ledger.autoBackup.preferences`），故意不放进 `LedgerBackup`。

## 应用锁

- 启用时调用 `LocalAuthentication` 的 `.deviceOwnerAuthentication` 做设备验证：面容 ID 或触控 ID，失败回退 iPhone 密码。关闭应用锁同样需要验证。
- 没有 App 专用密码，App 不存任何生物识别数据。持久化状态只有开关与宽限时长（`ledger.appLock.enabled`、`ledger.appLock.graceSeconds`）。
- 启用后冷启动、或离开后台超过所选宽限期时显示锁屏。宽限选项为立即、1 分钟后、5 分钟后，默认立即。
- 自动面容/触控提示只在场景处于 active 时触发，每次锁定一次。取消后保留明确的“解锁”按钮，不会循环弹窗。
- 锁定期间主 TabView 被禁用并对辅助功能隐藏；`scenePhase != .active` 时 `PrivacyShieldView` 遮住 App，避免 App 切换器缩略图泄露金额。
- 应用锁是界面门禁，**不会加密** `ledger.sqlite`；越狱设备或被提取的备份不在其保护范围内。备份仍是明文压缩 JSON。详见 [SECURITY](../SECURITY.zh-CN.md)。

## 验证

1.4.0 当前：93 个单元测试 + 36 个 iOS 模拟器 UI 测试。单元测试覆盖压缩往返、本机/文件夹目的地、只清理本 App 文件的保留策略、去抖合并、启用/关闭验证、宽限期与锁定持久化。UI 测试覆盖自动备份设置页、应用锁设置页，以及“进入后台 → 锁屏 → 解锁”流程。
