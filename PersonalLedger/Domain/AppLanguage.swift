import Foundation
import SwiftUI

/// The app-language preference is independent of currency/region. The stored
/// values are stable identifiers, never the current display name.
enum AppLanguage: String, CaseIterable, Identifiable, Hashable {
    case system
    case simplifiedChinese = "zh-Hans"
    case english = "en"

    var id: String { rawValue }

    var titleKey: LocalizedStringKey {
        switch self {
        case .system: "跟随系统"
        case .simplifiedChinese: "简体中文"
        case .english: "English"
        }
    }

    static func normalize(_ raw: String?) -> AppLanguage {
        guard let raw, let value = AppLanguage(rawValue: raw) else { return .system }
        return value
    }

    /// Resolve the locale that drives SwiftUI's localized text. Unsupported
    /// system languages fall back to English so the app stays globally usable;
    /// Chinese systems get Simplified Chinese.
    static func resolvedLocale(stored: String?) -> Locale {
        switch normalize(stored) {
        case .simplifiedChinese:
            return Locale(identifier: "zh-Hans")
        case .english:
            return Locale(identifier: "en")
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            return preferred.hasPrefix("zh") ? Locale(identifier: "zh-Hans") : Locale(identifier: "en")
        }
    }
}
