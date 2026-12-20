import SwiftUI

private let ledgerMITLicenseText = """
MIT License

Copyright (c) 2026 skago

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
"""

private let grdbMITLicenseText = """
Copyright (C) 2015-2025 Gwendal Roué

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
"""

private let zipFoundationMITLicenseText = """
MIT License

Copyright (c) 2017-2026 Thomas Zoechling (https://www.peakstep.com)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
"""

private struct LicenseItem: Identifiable {
    let id: String
    let name: String
    let version: String
    let licenseName: String
    let text: String
    let sourceURL: URL
}

private let ledgerLicense = LicenseItem(
    id: "ledger", name: "账页 / Ledger", version: "", licenseName: "MIT License",
    text: ledgerMITLicenseText, sourceURL: SupportConfiguration.current.repositoryURL
)

private let bundledLicenses: [LicenseItem] = [
    LicenseItem(id: "grdb", name: "GRDB.swift", version: "7.12.1", licenseName: "MIT License",
                text: grdbMITLicenseText,
                sourceURL: URL(string: "https://github.com/groue/GRDB.swift")!),
    LicenseItem(id: "zipfoundation", name: "ZIPFoundation", version: "0.9.21", licenseName: "MIT License",
                text: zipFoundationMITLicenseText,
                sourceURL: URL(string: "https://github.com/weichsel/ZIPFoundation")!)
]

struct OpenSourceLicensesView: View {
    var body: some View {
        List {
            Section {
                licenseRow(ledgerLicense)
            } header: {
                Text("账页")
            } footer: {
                Text("许可证正文保留原始英文，以避免翻译造成法律歧义。")
            }

            Section("第三方开源组件") {
                ForEach(bundledLicenses) { item in
                    licenseRow(item)
                }
            }

            Section("其他") {
                Text("SwiftUI、GRDB、ZIPFoundation 以外的系统框架由 iOS 提供，受 Apple 的软件许可条款约束。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("开源许可")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func licenseRow(_ item: LicenseItem) -> some View {
        NavigationLink {
            LicenseDetailView(item: item)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.body)
                Text(item.version.isEmpty ? item.licenseName : "\(item.version) · \(item.licenseName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("license.row.\(item.id)")
    }
}

private struct LicenseDetailView: View {
    let item: LicenseItem
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(item.name).font(.title3.bold())
                Text(item.licenseName).font(.subheadline).foregroundStyle(.secondary)
                Text(item.text)
                    .font(.system(.footnote, design: .monospaced))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Button("查看项目源码") { openURL(item.sourceURL) }
                    .accessibilityIdentifier("license.source")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .navigationTitle("许可证正文")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("license.detail.\(item.id)")
    }
}
