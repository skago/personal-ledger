import SwiftUI
import MessageUI
import UIKit

struct FeedbackComposerView: View {
    private enum FocusField: Hashable { case summary, details, steps, expected, actual }
    @Environment(AppModel.self) private var app
    @State private var draft: FeedbackDraft
    @FocusState private var focusedField: FocusField?

    init(initialKind: FeedbackKind) {
        _draft = State(initialValue: FeedbackDraft(
            kind: initialKind,
            environment: FeedbackEnvironment.current(locale: L10n.locale)
        ))
    }

    var body: some View {
        Form {
            Section("反馈类型") {
                Picker("反馈类型", selection: $draft.kind) {
                    ForEach(FeedbackKind.allCases) { kind in
                        Text(L10n.localized(kind.titleKey)).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("feedback.kind")
            }

            Section("问题内容") {
                TextField("一句话概括（必填）", text: $draft.summary, axis: .vertical)
                    .lineLimit(1...3)
                    .focused($focusedField, equals: .summary)
                    .accessibilityIdentifier("feedback.summary")
                TextField("详细说明（必填）", text: $draft.details, axis: .vertical)
                    .lineLimit(4...10)
                    .focused($focusedField, equals: .details)
                    .accessibilityIdentifier("feedback.details")
            }

            if draft.kind == .problem {
                Section("补充信息（可选）") {
                    TextField("复现步骤", text: $draft.steps, axis: .vertical)
                        .lineLimit(2...6)
                        .focused($focusedField, equals: .steps)
                        .accessibilityIdentifier("feedback.steps")
                    TextField("预期结果", text: $draft.expected, axis: .vertical)
                        .lineLimit(1...3)
                        .focused($focusedField, equals: .expected)
                        .accessibilityIdentifier("feedback.expected")
                    TextField("实际结果", text: $draft.actual, axis: .vertical)
                        .lineLimit(1...3)
                        .focused($focusedField, equals: .actual)
                        .accessibilityIdentifier("feedback.actual")
                    Picker("能否复现", selection: $draft.reproducibility) {
                        ForEach(FeedbackReproducibility.allCases) { value in
                            Text(L10n.localized(value.titleKey)).tag(value)
                        }
                    }
                    .accessibilityIdentifier("feedback.reproducibility")
                }
            }

            Section {
                NavigationLink {
                    FeedbackPreviewView(draft: draft)
                } label: {
                    Label("预览并继续", systemImage: "doc.text.magnifyingglass")
                        .frame(minHeight: 40)
                }
                .disabled(!draft.canPreview)
                .accessibilityIdentifier("feedback.preview")
                Text("先在这里填写并预览。只有你主动复制或发送后，内容才会离开这台设备；不会自动附上账本、金额、备份、日志或截图。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("反馈")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { focusedField = nil }
                    .accessibilityIdentifier("feedback.keyboardDone")
            }
        }
    }
}

struct FeedbackPreviewView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    @State private var text: String
    @State private var showMailComposer = false
    @State private var showMailUnavailable = false
    @State private var pendingPublicURL: URL?

    let configuration: SupportConfiguration
    let subject: String

    init(draft: FeedbackDraft, configuration: SupportConfiguration = .current) {
        self.configuration = configuration
        let shortSummary = draft.summary.trimmed
        self.subject = "\(L10n.localized(draft.kind.titleKey))：\(shortSummary.isEmpty ? L10n.localized("账页反馈") : shortSummary)"
        _text = State(initialValue: draft.renderedText)
    }

    private var configuredEmail: String? { configuration.configuredSupportEmail }

    private var publicAlertPresented: Binding<Bool> {
        Binding(get: { pendingPublicURL != nil }, set: { if !$0 { pendingPublicURL = nil } })
    }

    var body: some View {
        Form {
            Section {
                TextEditor(text: $text)
                    .frame(minHeight: 300)
                    .accessibilityIdentifier("feedback.previewText")
            } header: {
                Text("可编辑的反馈预览")
            } footer: {
                Text("这是将要复制或发送的完整内容。你可以继续修改；不会自动加入账单、备份、日志、截图、账号或设备唯一标识。")
            }

            Section {
                Button {
                    copyFeedback()
                } label: {
                    Label("复制反馈内容", systemImage: "doc.on.doc")
                }
                .accessibilityIdentifier("feedback.copy")

                if let email = configuredEmail {
                    Button {
                        openMail(to: email)
                    } label: {
                        Label("用邮件发送反馈", systemImage: "envelope")
                    }
                    .accessibilityIdentifier("feedback.email")
                    Button {
                        UIPasteboard.general.string = email
                        app.showToast("已复制支持邮箱", style: .success)
                    } label: {
                        Label("复制支持邮箱", systemImage: "at")
                    }
                    .accessibilityIdentifier("feedback.copyEmail")
                } else {
                    Text("支持邮箱尚未配置，因此不显示邮箱地址或邮件发送按钮。请复制反馈内容，或通过 GitHub Issues 反馈。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("feedback.emailNotConfigured")
                }

                Button {
                    pendingPublicURL = configuration.issuesURL
                } label: {
                    Label("在 GitHub Issues 反馈", systemImage: "exclamationmark.bubble")
                }
                Button {
                    pendingPublicURL = configuration.discussionsURL
                } label: {
                    Label("在 GitHub Discussions 讨论", systemImage: "bubble.left.and.bubble.right")
                }
            } header: {
                Text("发送与复制")
            } footer: {
                Text("复制会写入系统剪贴板；邮件只会在你点按后打开系统编辑器。若设备没有配置邮件账户，可复制支持邮箱与反馈内容后手动发送。")
            }
        }
        .navigationTitle("预览反馈")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showMailComposer) {
            if let email = configuredEmail {
                MailComposeView(recipient: email, subject: subject, body: text) {
                    showMailComposer = false
                }
            }
        }
        .alert("无法打开邮件编辑器", isPresented: $showMailUnavailable) {
            if let email = configuredEmail {
                Button("复制支持邮箱") {
                    UIPasteboard.general.string = email
                    app.showToast("已复制支持邮箱", style: .success)
                }
            }
            Button("复制反馈内容") { copyFeedback() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("此设备未配置邮件账户。你可以复制支持邮箱和反馈内容后手动发送，或改用 GitHub 反馈。")
        }
        .alert("公开前请保护隐私", isPresented: publicAlertPresented) {
            Button("继续打开") {
                if let url = pendingPublicURL { openURL(url) }
                pendingPublicURL = nil
            }
            Button("取消", role: .cancel) { pendingPublicURL = nil }
        } message: {
            Text("你即将打开公开网页。请先移除真实账单、金额、商户、备注、截图、账号或设备信息；不要发布任何私人数据。")
        }
    }

    private func copyFeedback() {
        UIPasteboard.general.string = text
        app.showToast("已复制反馈内容", style: .success)
    }

    private func openMail(to email: String) {
        if MFMailComposeViewController.canSendMail() {
            showMailComposer = true
        } else {
            showMailUnavailable = true
        }
    }
}

/// The supported mailbox is intentionally nil until the owner supplies a real
/// address. When it is set, this uses the system composer with the previewed
/// text only; it never attaches a file or ledger data behind the user's back.
struct MailComposeView: UIViewControllerRepresentable {
    let recipient: String
    let subject: String
    let body: String
    let onFinish: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let controller = MFMailComposeViewController()
        controller.mailComposeDelegate = context.coordinator
        controller.setToRecipients([recipient])
        controller.setSubject(subject)
        controller.setMessageBody(body, isHTML: false)
        return controller
    }

    func updateUIViewController(_ controller: MFMailComposeViewController, context: Context) {}

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        private let onFinish: () -> Void
        init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }

        func mailComposeController(_ controller: MFMailComposeViewController,
                                   didFinishWith result: MFMailComposeResult,
                                   error: Error?) {
            controller.dismiss(animated: true) { [onFinish] in onFinish() }
        }
    }
}
