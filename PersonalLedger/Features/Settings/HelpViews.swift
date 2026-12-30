import SwiftUI

struct HelpCenterView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    @State private var pendingPublicURL: URL?

    private var publicAlertPresented: Binding<Bool> {
        Binding(get: { pendingPublicURL != nil }, set: { if !$0 { pendingPublicURL = nil } })
    }


    var body: some View {
        List {
            helpSection("常见问题", topics: HelpContent.faq)
            helpSection("备份与恢复", topics: HelpContent.backup)
            helpSection("导入与导出", topics: HelpContent.importExport)

            Section {
                NavigationLink {
                    FeedbackComposerView(initialKind: .problem)
                } label: {
                    helpActionRow("我遇到了问题", icon: "lifepreserver.fill", tint: .ledgerTerracotta, softTint: .ledgerTerracottaSoft)
                }
                .accessibilityIdentifier("help.feedback.problem")
                NavigationLink {
                    FeedbackComposerView(initialKind: .suggestion)
                } label: {
                    helpActionRow("提出功能建议", icon: "lightbulb.fill", tint: .ledgerGold, softTint: .ledgerGoldSoft)
                }
                .accessibilityIdentifier("help.feedback.suggestion")
                Button {
                    pendingPublicURL = SupportConfiguration.current.issuesURL
                } label: {
                    helpActionRow("GitHub Issues（公开反馈）", icon: "exclamationmark.bubble.fill", tint: .ledgerSlate, softTint: .ledgerSlateSoft)
                }
                Button {
                    pendingPublicURL = SupportConfiguration.current.discussionsURL
                } label: {
                    helpActionRow("GitHub Discussions（公开讨论）", icon: "bubble.left.and.bubble.right.fill", tint: .ledgerSlate, softTint: .ledgerSlateSoft)
                }
                Button {
                    pendingPublicURL = SupportConfiguration.current.securityAdvisoryURL
                } label: {
                    helpActionRow("私下报告安全问题", icon: "lock.fill", tint: .ledgerInk, softTint: .ledgerInkSoft)
                }
            } header: {
                Text("反馈与支持")
            } footer: {
                Text("帮助可离线查看。GitHub 是公开网页，请勿提交真实账单或个人信息。")
            }
            .listRowBackground(Color.ledgerCard)

            Section("在线资源") {
                Link(destination: SupportConfiguration.current.supportPageURL(for: app.locale)) {
                    helpActionRow("支持页面", icon: "questionmark.circle", tint: .ledgerSage, softTint: .ledgerSageSoft)
                }
                Link(destination: SupportConfiguration.current.repositoryURL) {
                    helpActionRow("开源项目（GitHub）", icon: "chevron.left.forwardslash.chevron.right", tint: .ledgerSlate, softTint: .ledgerSlateSoft)
                }
            }
            .listRowBackground(Color.ledgerCard)
        }
        .ledgerGroupedList()
        .navigationTitle("帮助与反馈")
        .navigationBarTitleDisplayMode(.inline)
        .alert("公开前请保护隐私", isPresented: publicAlertPresented) {
            Button("继续打开") {
                if let url = pendingPublicURL { openURL(url) }
                pendingPublicURL = nil
            }
            Button("取消", role: .cancel) { pendingPublicURL = nil }
        } message: {
            Text("你即将打开公开网页。请先移除真实账单、金额、商户、分类、备注、截图、账号或设备信息；不要发布任何支持邮箱或私人数据。")
        }
    }

    private func helpActionRow(_ title: String, icon: String, tint: Color, softTint: Color) -> some View {
        HStack(spacing: 12) {
            LedgerIconBadge(systemImage: icon, tint: tint, softTint: softTint,
                            size: 30, iconSize: 14, cornerRadius: 8)
            Text(LocalizedStringKey(title))
                .foregroundStyle(.primary)
        }
    }

    @ViewBuilder
    private func helpSection(_ title: String, topics: [HelpTopic],
                             tint: Color = .ledgerSage,
                             softTint: Color = .ledgerSageSoft) -> some View {
        Section(L10n.localized(title)) {
            ForEach(topics) { topic in
                NavigationLink {
                    HelpArticleView(topic: topic)
                } label: {
                    HStack(spacing: 12) {
                        LedgerIconBadge(systemImage: topic.icon, tint: tint, softTint: softTint,
                                        size: 30, iconSize: 14, cornerRadius: 8)
                        Text(L10n.localized(topic.title))
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier("help.topic.\(topic.id)")
            }
        }
        .listRowBackground(Color.ledgerCard)
    }
}

struct HelpArticleView: View {
    let topic: HelpTopic

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                LedgerIconBadge(systemImage: topic.icon, tint: .ledgerSage, softTint: .ledgerSageSoft,
                                size: 48, iconSize: 22, cornerRadius: 13)
                Text(L10n.localized(topic.title))
                    .font(.title2.bold())
                    .fixedSize(horizontal: false, vertical: true)
                Text(L10n.localized(topic.body))
                    .font(.body)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                Text("帮助内容保存在 App 内，可离线查看。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .ledgerEditorialCard(cornerRadius: 16, padding: 18)
            .padding(16)
        }
        .background(Color.ledgerCanvas)
        .navigationTitle(L10n.localized(topic.title))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("help.article.\(topic.id)")
    }
}
