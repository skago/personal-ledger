# 参与贡献 · Contributing

[中文首页](README.md) · [English home](README.en.md) · [开发指南 / Development](docs/DEVELOPMENT.md)

## 反馈 · Issues

在 [Issues](https://github.com/skago/personal-ledger/issues) 写明系统版本、界面语言、重现步骤、预期和实际结果。涉及金额、备注或导入文件时请使用虚构样例。不要上传真实账本、签名材料或含个人信息的截图。

Include the OS version, language, steps, expected result and actual result. Use fictional records. Keep personal information, signing files and real backups out of reports.

## 修改 · Changes

一次提交集中解决一个问题。界面改动请检查三种语言和大字号。涉及数据写入时，在 [单元测试](PersonalLedgerTests) 中补充成功与失败路径。提交时列出实测环境、通过项目及未验证部分。

Keep changes focused. Check UI changes in all three languages and at large text sizes. Test successful and failed writes. Describe what you ran and what remains untested.

## 社区发布 · Source releases

1. 从干净克隆打开工程，使用测试模拟器运行测试。用虚构账本走通记账、搜索、导出和恢复。
2. 核对发布文件、许可、链接和截图。只使用当前版本的真实模拟器截图。排除个人数据、设备配置和构建缓存。
3. 维护者从验证过的提交创建版本标签，发布源码和更新说明，注明兼容性、升级步骤和已知问题。

Start from a clean clone. Test entry, search, export and restore on a disposable simulator. Review files, notices, links and screenshots for accuracy and privacy. Tag the verified commit and publish source notes covering compatibility, migration steps and known issues.

## 许可 · Licenses

保留项目和依赖的许可及版权声明。Keep the project and dependency notices when redistributing.

- [Community Ledger](LICENSE) · MIT
- [GRDB.swift 7.12.1](licenses/GRDB.txt) · MIT
- [ZIPFoundation 0.9.21](licenses/ZIPFoundation.txt) · MIT
