import Foundation
import Observation
import LocalAuthentication

protocol DeviceAuthenticating {
    func canAuthenticate() -> Bool
    /// Uses `.deviceOwnerAuthentication`, i.e. Face ID / Touch ID with the
    /// device passcode as the system fallback. Biometric data never leaves
    /// the Secure Enclave and is never stored by the app.
    func authenticate(reason: String) async throws -> Bool
}

struct LocalDeviceAuthenticator: DeviceAuthenticating {
    func canAuthenticate() -> Bool {
        var error: NSError?
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    func authenticate(reason: String) async throws -> Bool {
        let context = LAContext()
        return try await context.evaluatePolicy(.deviceOwnerAuthentication,
                                                 localizedReason: reason)
    }
}

enum AppLockPreferencesStore {
    static let enabledKey = "ledger.appLock.enabled"
    static let graceKey = "ledger.appLock.graceSeconds"
    static let graceOptions = [0, 60, 300]

    static func loadEnabled(from defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: enabledKey)
    }

    static func loadGraceSeconds(from defaults: UserDefaults = .standard) -> Int {
        let value = defaults.integer(forKey: graceKey)
        return graceOptions.contains(value) ? value : 0
    }

    static func reset(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: enabledKey)
        defaults.removeObject(forKey: graceKey)
    }
}

/// L1 application lock. It gates the UI with the device's own authentication;
/// it is NOT database encryption. Lock state and choice of grace period are
/// device-local and never go into `LedgerBackup`.
@MainActor
@Observable
final class AppLockController {
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let authenticator: DeviceAuthenticating
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var lastBackgroundAt: Date?

    private(set) var isEnabled: Bool
    private(set) var isLocked: Bool
    private(set) var isAuthenticating = false
    private(set) var lastErrorMessage: String?
    private(set) var graceSeconds: Int

    init(defaults: UserDefaults = .standard,
         authenticator: DeviceAuthenticating = LocalDeviceAuthenticator(),
         now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.authenticator = authenticator
        self.now = now
        let enabled = AppLockPreferencesStore.loadEnabled(from: defaults)
        self.isEnabled = enabled
        self.isLocked = enabled
        self.graceSeconds = AppLockPreferencesStore.loadGraceSeconds(from: defaults)
    }

    /// Shows a quiet error for user cancellation and a useful message for the
    /// remaining failures. The LA prompt itself is always displayed by iOS.
    private func recordFailure(_ error: Error) {
        let nsError = error as NSError
        if nsError.domain == LAError.errorDomain {
            switch LAError.Code(rawValue: nsError.code) {
            case .userCancel, .systemCancel, .appCancel:
                return
            case .biometryLockout:
                lastErrorMessage = L10n.localized("生物识别已锁定，请使用设备密码验证。")
                return
            case .biometryNotEnrolled, .biometryNotAvailable, .passcodeNotSet:
                lastErrorMessage = L10n.localized("无法使用系统验证，请先在 iPhone 上设置密码或生物识别。")
                return
            default:
                break
            }
        }
        lastErrorMessage = L10n.localized("系统验证未通过，请重试。")
    }

    @discardableResult
    func enable() async -> Bool {
        guard !isEnabled, !isAuthenticating else { return isEnabled }
        guard authenticator.canAuthenticate() else {
            lastErrorMessage = L10n.localized("请先在 iPhone 上设置密码，再启用系统验证。")
            return false
        }
        isAuthenticating = true
        defer { isAuthenticating = false }
        do {
            let ok = try await authenticator.authenticate(reason: L10n.localized("验证以开启应用锁"))
            guard ok else { return false }
            isEnabled = true
            isLocked = false
            lastErrorMessage = nil
            lastBackgroundAt = nil
            defaults.set(true, forKey: AppLockPreferencesStore.enabledKey)
            return true
        } catch {
            recordFailure(error)
            return false
        }
    }

    @discardableResult
    func disable() async -> Bool {
        guard isEnabled, !isAuthenticating else { return !isEnabled }
        isAuthenticating = true
        defer { isAuthenticating = false }
        do {
            let ok = try await authenticator.authenticate(reason: L10n.localized("验证以关闭应用锁"))
            guard ok else { return false }
            isEnabled = false
            isLocked = false
            lastErrorMessage = nil
            lastBackgroundAt = nil
            defaults.set(false, forKey: AppLockPreferencesStore.enabledKey)
            return true
        } catch {
            recordFailure(error)
            return false
        }
    }

    @discardableResult
    func authenticateForUnlock() async -> Bool {
        guard isEnabled, isLocked, !isAuthenticating else { return !isLocked }
        guard authenticator.canAuthenticate() else {
            lastErrorMessage = L10n.localized("无法使用系统验证，请先在 iPhone 上设置密码。")
            return false
        }
        isAuthenticating = true
        lastErrorMessage = nil
        defer { isAuthenticating = false }
        do {
            let ok = try await authenticator.authenticate(reason: L10n.localized("解锁 Personal Ledger"))
            guard ok else { return false }
            isLocked = false
            lastBackgroundAt = nil
            lastErrorMessage = nil
            return true
        } catch {
            recordFailure(error)
            return false
        }
    }

    func setGraceSeconds(_ seconds: Int) {
        guard AppLockPreferencesStore.graceOptions.contains(seconds),
              graceSeconds != seconds else { return }
        graceSeconds = seconds
        defaults.set(seconds, forKey: AppLockPreferencesStore.graceKey)
    }

    /// Record the moment the app went to background. With an immediate grace
    /// period it locks right away; otherwise the elapsed time is checked when
    /// the scene becomes active again.
    func appDidEnterBackground() {
        guard isEnabled, !isAuthenticating else { return }
        let enteredAt = now()
        lastBackgroundAt = enteredAt
        if graceSeconds == 0 { isLocked = true }
    }

    func appDidBecomeActive() {
        guard isEnabled, !isLocked, !isAuthenticating else { return }
        guard let lastBackgroundAt else { return }
        if now().timeIntervalSince(lastBackgroundAt) >= Double(graceSeconds) {
            isLocked = true
        }
        self.lastBackgroundAt = nil
    }
}
