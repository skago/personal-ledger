# 社区记账

[English](README.en.md) · [开发指南](docs/DEVELOPMENT.md) · [参与贡献](CONTRIBUTING.md)

一款把账本保存在 iPhone 上的记账工具。无需注册即可记录收支、管理分类和标签、搜索交易、查看趋势。界面支持简体中文、繁体中文和英文。

| 明细 | 记一笔 | 图表 | 我的 |
| :---: | :---: | :---: | :---: |
| [![明细](docs/screenshots/01-details.png)](docs/screenshots/01-details.png) | [![记一笔](docs/screenshots/02-quick-entry.png)](docs/screenshots/02-quick-entry.png) | [![图表](docs/screenshots/03-charts.png)](docs/screenshots/03-charts.png) | [![我的](docs/screenshots/04-account.png)](docs/screenshots/04-account.png) |

iPhone 17e 模拟器 · iOS 26.5 · 虚构账本。点击图片可查看原图。

## 第一次运行

1. 建议用 Xcode 27.2（更早版本未验证）打开 [PersonalLedger.xcodeproj](PersonalLedger.xcodeproj)，等待 Swift Package Manager 解析两项公开依赖。
2. 选择 **PersonalLedger** 和一台 iOS 17 或更新版本的 iPhone 模拟器。按 ⌘R 启动。直接使用现有工程即可，无需先安装 XcodeGen。
3. 用虚构数据记一笔早餐支出，再到明细里搜索备注，查看图表中同一期间的支出。按 ⌘U 可在测试模拟器上运行测试。

想安装到自己的 iPhone？请先按[改用自己的标识和签名](docs/DEVELOPMENT.md#identity)配置，避免覆盖其他安装。

## 账本与备份

- 需要分析表格时用 CSV。换机前请手动导出完整 JSON，另存到应用外。`.plbackup` 由自动备份生成。
- **完整恢复会替换当前账本。** 只想加入部分交易时，先查看选择性合并预览。卸载前确认在应用外能找到备份。
- JSON 和 `.plbackup` 均未加密。请妥善保管，不要把真实账本附在公开反馈中。

## 反馈与再开发

[提交问题](https://github.com/skago/personal-ledger/issues)时请提供复现步骤和虚构样例。源代码采用 [MIT 许可](LICENSE)，允许修改和再分发，请保留版权和许可声明。依赖及发布说明见[贡献指南](CONTRIBUTING.md)。
