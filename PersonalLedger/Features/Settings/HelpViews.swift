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
                    Label("我遇到了问题", systemImage: "lifepreserver.fill")
                }
                .accessibilityIdentifier("help.feedback.problem")
                NavigationLink {
                    FeedbackComposerView(initialKind: .suggestion)
                } label: {
                    Label("提出功能建议", systemImage: "lightbulb.fill")
                }
                .accessibilityIdentifier("help.feedback.suggestion")
                Button {
                    pendingPublicURL = SupportConfiguration.current.issuesURL
                } label: {
                    Label("GitHub Issues（公开反馈）", systemImage: "exclamationmark.bubble.fill")
                }
                Button {
                    pendingPublicURL = SupportConfiguration.current.discussionsURL
                } label: {
                    Label("GitHub Discussions（公开讨论）", systemImage: "bubble.left.and.bubble.right.fill")
                }
                Button {
                    pendingPublicURL = SupportConfiguration.current.securityAdvisoryURL
                } label: {
                    Label("私下报告安全问题", systemImage: "lock.fill")
                }
            } header: {
                Text("反馈与支持")
            } footer: {
                Text("帮助内容可离线查看。GitHub 入口会打开公开网页，提交前请移除真实账单、金额、商户、账号或设备信息。支持邮箱尚未配置，因此这里不提供虚构的邮箱地址或无效按钮。")
            }

            Section("在线资源") {
                Link(destination: SupportConfiguration.current.supportPageURL(for: app.locale)) {
                    Label("支持页面", systemImage: "questionmark.circle")
                }
                Link(destination: SupportConfiguration.current.repositoryURL) {
                    Label("开源项目（GitHub）", systemImage: "chevron.left.forwardslash.chevron.right")
                }
            }
        }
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

    @ViewBuilder
    private func helpSection(_ title: String, topics: [HelpTopic]) -> some View {
        Section(L10n.localized(title)) {
            ForEach(topics) { topic in
                NavigationLink {
                    HelpArticleView(topic: topic)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: topic.icon)
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 24)
                            .accessibilityHidden(true)
                        Text(L10n.localized(topic.title))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier("help.topic.\(topic.id)")
            }
        }
    }
}

struct HelpArticleView: View {
    let topic: HelpTopic

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: topic.icon)
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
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
            .padding(20)
        }
        .background(Color(uiColor: .systemBackground))
        .navigationTitle(L10n.localized(topic.title))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("help.article.\(topic.id)")
    }
}
