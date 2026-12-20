import Foundation
import SwiftUI

/// The app-language preference is independent of currency/region. The stored
/// values are stable identifiers, never the current display name.
enum AppLanguage: String, CaseIterable, Identifiable, Hashable {
    case system
    case simplifiedChinese = "zh-Hans"
    case traditionalChinese = "zh-Hant"
    case english = "en"

    var id: String { rawValue }

    var titleKey: LocalizedStringKey {
        switch self {
        case .system: "跟随系统"
        case .simplifiedChinese: "简体中文"
        case .traditionalChinese: "繁體中文"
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
    static func resolvedLocale(stored: String?, regionIdentifier: String? = nil) -> Locale {
        let language: Locale
        switch normalize(stored) {
        case .simplifiedChinese:
            language = Locale(identifier: "zh-Hans")
        case .traditionalChinese:
            language = Locale(identifier: "zh-Hant")
        case .english:
            language = Locale(identifier: "en")
        case .system:
            // Follow the device's Chinese variety. Apple reports Taiwan,
            // Hong Kong and Macau Chinese with a Hant script (or a TW/HK/MO
            // region); those must not silently fall back to Simplified text.
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            if !preferred.hasPrefix("zh") {
                language = Locale(identifier: "en")
            } else if preferred.contains("hant") || preferred.contains("-tw")
                        || preferred.contains("-hk") || preferred.contains("-mo") {
                language = Locale(identifier: "zh-Hant")
            } else {
                language = Locale(identifier: "zh-Hans")
            }
        }
        // Language chooses the UI text/plural rules, while the device region
        // stays independent: date order, decimal separators and currency style
        // come from this composed locale, not from the language alone.
        guard let regionIdentifier,
              !regionIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return language
        }
        return Locale(identifier: "\(language.identifier)-\(regionIdentifier)")
    }
}
