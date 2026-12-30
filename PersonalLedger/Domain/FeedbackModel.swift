import Foundation
import UIKit
import Darwin

enum FeedbackKind: String, CaseIterable, Identifiable, Equatable {
    case problem
    case suggestion
    case other

    var id: String { rawValue }
    var titleKey: String {
        switch self {
        case .problem: "使用问题"
        case .suggestion: "功能建议"
        case .other: "其他反馈"
        }
    }
}

enum FeedbackReproducibility: String, CaseIterable, Identifiable, Equatable {
    case unspecified
    case yes
    case no

    var id: String { rawValue }
    var titleKey: String {
        switch self {
        case .unspecified: "未说明"
        case .yes: "能复现"
        case .no: "不能复现"
        }
    }
}

/// The small set of non-identifying environment facts allowed in the feedback
/// template. There is deliberately no ledger, backup, log, screenshot, account
/// or device-identifier field here. The user still previews and edits the
/// complete text before anything is copied or sent.
struct FeedbackEnvironment: Equatable, Sendable {
    let appVersion: String
    let iosVersion: String
    let deviceModel: String
    let interfaceLanguage: String
    let region: String

    static func current(locale: Locale) -> FeedbackEnvironment {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        let hardware = simulatorModelIdentifier()?.nilIfBlank ?? hardwareModelIdentifier()
        return FeedbackEnvironment(
            appVersion: "\(short) (\(build))",
            iosVersion: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)",
            deviceModel: hardware,
            interfaceLanguage: languageName(locale),
            region: Locale.current.region?.identifier ?? "—"
        )
    }

    private static func languageName(_ locale: Locale) -> String {
        let identifier = locale.identifier.lowercased()
        if identifier.hasPrefix("zh-hant") || identifier.contains("hant") {
            return L10n.localized("繁體中文")
        }
        if identifier.hasPrefix("zh") { return L10n.localized("简体中文") }
        return "English"
    }

    private static func simulatorModelIdentifier() -> String? {
        #if targetEnvironment(simulator)
        return ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"]
        #else
        return nil
        #endif
    }

    /// Model identifier only (for example iPhone18,3), not a serial number,
    /// advertising identifier or any per-device identifier.
    private static func hardwareModelIdentifier() -> String {
        var info = utsname()
        guard uname(&info) == 0 else { return UIDevice.current.model }
        return withUnsafePointer(to: &info.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
    }
}

struct FeedbackDraft: Equatable {
    var kind: FeedbackKind
    var summary: String
    var details: String
    var steps: String
    var expected: String
    var actual: String
    var reproducibility: FeedbackReproducibility
    var environment: FeedbackEnvironment

    init(kind: FeedbackKind = .problem, environment: FeedbackEnvironment,
         summary: String = "", details: String = "", steps: String = "",
         expected: String = "", actual: String = "",
         reproducibility: FeedbackReproducibility = .unspecified) {
        self.kind = kind
        self.environment = environment
        self.summary = summary
        self.details = details
        self.steps = steps
        self.expected = expected
        self.actual = actual
        self.reproducibility = reproducibility
    }

    var canPreview: Bool {
        !summary.trimmed.isEmpty && !details.trimmed.isEmpty
    }

    /// Preview/editable text. It includes only what the user typed plus the
    /// version/iOS/model/language/region facts shown on the previous screen.
    var renderedText: String {
        var lines: [String] = []
        lines.append("\(L10n.localized("反馈类型")): \(L10n.localized(kind.titleKey))")
        lines.append("\(L10n.localized("一句话概括")): \(summary.trimmed)")
        lines.append("\(L10n.localized("详细说明")): \(details.trimmed.isEmpty ? "—" : details.trimmed)")
        if kind == .problem {
            lines.append("")
            lines.append("\(L10n.localized("复现步骤")): \(steps.trimmed.isEmpty ? "—" : steps.trimmed)")
            lines.append("\(L10n.localized("预期结果")): \(expected.trimmed.isEmpty ? "—" : expected.trimmed)")
            lines.append("\(L10n.localized("实际结果")): \(actual.trimmed.isEmpty ? "—" : actual.trimmed)")
            lines.append("\(L10n.localized("能否复现")): \(L10n.localized(reproducibility.titleKey))")
        }
        lines.append("")
        lines.append(L10n.localized("环境信息（不含设备唯一标识）"))
        lines.append("\(L10n.localized("App 版本")): \(environment.appVersion)")
        lines.append("\(L10n.localized("iOS 版本")): \(environment.iosVersion)")
        lines.append("\(L10n.localized("设备型号")): \(environment.deviceModel)")
        lines.append("\(L10n.localized("界面语言")): \(environment.interfaceLanguage)")
        lines.append("\(L10n.localized("地区")): \(environment.region)")
        return lines.joined(separator: "\n")
    }
}
