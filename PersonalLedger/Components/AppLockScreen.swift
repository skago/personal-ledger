import SwiftUI

struct AppLockScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var didAutoPromptForThisLock = false

    var body: some View {
        ZStack {
            Color.ledgerCanvas.ignoresSafeArea()
            VStack(spacing: 18) {
                CommunityMark(size: 76)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color.ledgerGold)
                            .frame(width: 28, height: 28)
                            .background(Color.ledgerCard, in: Circle())
                            .overlay(Circle().stroke(Color.ledgerHeroBorder, lineWidth: 0.75))
                            .offset(x: 6, y: 6)
                    }
                Text("社区记账已锁定")
                    .font(.title2.bold())
                Text("使用面容 ID / 触控 ID，或 iPhone 密码解锁。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if app.appLock.isAuthenticating {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("正在验证")
                } else {
                    Button {
                        Task { await app.appLock.authenticateForUnlock() }
                    } label: {
                        Label("解锁", systemImage: "faceid")
                            .font(.headline)
                            .frame(minWidth: 180)
                            .frame(minHeight: 48)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("appLock.unlock")
                }
                if let message = app.appLock.lastErrorMessage {
                    Text(L10n.localized(message))
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("appLock.error")
                }
            }
            .padding(28)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("appLock.screen")
        .task(id: scenePhase) {
            // Only ask the system while the scene is actually active. If the
            // lock was installed during background transition, wait for the
            // active phase instead of burning the one automatic prompt.
            guard scenePhase == .active, app.appLock.isLocked,
                  !app.appLock.isAuthenticating, !didAutoPromptForThisLock else { return }
            didAutoPromptForThisLock = true
            await app.appLock.authenticateForUnlock()
        }
    }
}

/// Covers the app during inactive/background snapshots without deciding lock
/// state. This prevents App Switcher thumbnails from exposing ledger amounts.
struct PrivacyShieldView: View {
    var body: some View {
        ZStack {
            Color.ledgerCanvas.ignoresSafeArea()
            VStack(spacing: 12) {
                CommunityMark(size: 72)
                Text("社区记账")
                    .font(.headline)
            }
        }
        .accessibilityHidden(true)
    }
}
