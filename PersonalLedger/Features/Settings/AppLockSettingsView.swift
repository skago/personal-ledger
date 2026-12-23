import SwiftUI

struct AppLockSettingsView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Form {
            Section {
                if app.appLock.isEnabled {
                    Label("已启用系统验证", systemImage: "checkmark.shield.fill")
                        .foregroundStyle(Color.accentColor)
                    Button("关闭应用锁") {
                        Task {
                            let ok = await app.appLock.disable()
                            if ok { app.showSuccessToast("已关闭应用锁", once: .disabledAppLock) }
                        }
                    }
                    .disabled(app.appLock.isAuthenticating)
                    .accessibilityIdentifier("appLock.disable")
                } else {
                    Text("打开 App 时使用系统的面容 ID / 触控 ID，或 iPhone 密码进行验证。")
                        .font(.subheadline)
                    Button("启用系统验证") {
                        Task {
                            let ok = await app.appLock.enable()
                            if ok { app.showSuccessToast("已启用应用锁", once: .enabledAppLock) }
                        }
                    }
                    .disabled(app.appLock.isAuthenticating)
                    .accessibilityIdentifier("appLock.enable")
                }
                if app.appLock.isAuthenticating {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("正在等待系统验证…")
                    }
                }
                if let message = app.appLock.lastErrorMessage {
                    Text(L10n.localized(message))
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .accessibilityIdentifier("appLock.settingsError")
                }
            } header: {
                Text("打开 App 时的系统验证")
            } footer: {
                Text("使用系统 LocalAuthentication：优先面容 ID 或触控 ID，失败或不可用时使用 iPhone 密码。App 不保存任何生物识别数据，也不存 App 专用密码。")
            }

            Section {
                ForEach(AppLockPreferencesStore.graceOptions, id: \.self) { seconds in
                    Button {
                        app.appLock.setGraceSeconds(seconds)
                    } label: {
                        HStack {
                            Text(graceLabel(seconds))
                                .foregroundStyle(.primary)
                            Spacer()
                            if app.appLock.graceSeconds == seconds {
                                Image(systemName: "checkmark")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(app.appLock.graceSeconds == seconds ? .isSelected : [])
                    .accessibilityIdentifier("appLock.grace.\(seconds)")
                }
            } header: {
                Text("离开 App 后多久重新验证")
            } footer: {
                Text("「立即」在 App 进入后台后就锁定。系统文件选择器、相册选择器等也会让 App 暂时非活跃，但不会立即锁定；只有进入后台且超过所选时间才需要再次验证。")
            }

            Section("安全说明") {
                Text("应用锁用于阻止别人直接打开 App 查看账本，不会对 SQLite 数据库文件加密。设备被越狱、解锁后被他人使用或系统备份被提取时，应用锁不能替代设备密码与数据保护。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("应用锁")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func graceLabel(_ seconds: Int) -> String {
        switch seconds {
        case 0: L10n.localized("立即")
        case 60: L10n.localized("1 分钟后")
        default: L10n.localized("5 分钟后")
        }
    }
}
