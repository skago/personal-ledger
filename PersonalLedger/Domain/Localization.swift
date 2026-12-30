import Foundation

/// Runtime bridge for domain model labels and date formatting. SwiftUI Text
/// literals use the locale environment and the String Catalog directly; this
/// helper covers computed `String` properties that cannot be LocalizedStringKey.
enum L10n {
    /// Updated by AppModel when the language preference changes. Defaults to
    /// Simplified Chinese so pure-domain unit tests keep deterministic text.
    /// A lock is required now that pure statistics reads run on GRDB's
    /// background queue: label formatting reads this while the main actor may
    /// switch language in AppModel.dataDidChange().
    private static let localeLock = NSLock()
    private static var storedLocale = Locale(identifier: "zh-Hans")

    static var locale: Locale {
        get {
            localeLock.lock()
            defer { localeLock.unlock() }
            return storedLocale
        }
        set {
            localeLock.lock()
            storedLocale = newValue
            localeLock.unlock()
        }
    }

    private struct CompiledTemplate {
        let pieces: [String]
        let translatedPieces: [String]
    }

    private struct LookupCache {
        let table: [String: String]
        let templates: [CompiledTemplate]
    }

    private static let cacheLock = NSLock()
    private static var cachedEnglishBundle: Bundle?
    private static var englishBundleResolved = false
    private static var englishCache: LookupCache?
    private static var traditionalCache: LookupCache?

    private static var isTraditionalChinese: Bool {
        let identifier = locale.identifier.lowercased()
        return identifier.hasPrefix("zh-hant") || identifier.contains("hant")
    }

    private static var englishBundle: Bundle? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if englishBundleResolved { return cachedEnglishBundle }
        englishBundleResolved = true
        guard let path = Bundle.main.path(forResource: "en", ofType: "lproj"),
              let bundle = Bundle(path: path) else { return nil }
        cachedEnglishBundle = bundle
        return bundle
    }

    /// Look up a complete UI phrase (no runtime interpolation) in the compiled
    /// String Catalog. Chinese is the development language, so the source key is
    /// already the display value for Chinese.
    static func localized(_ key: String) -> String {
        if isTraditionalChinese {
            let cache = traditionalLookupCache
            if let exact = cache.table[key] { return exact }
            if let matched = templateLocalized(key, templates: cache.templates) { return matched }
            return key
        }
        let identifier = locale.identifier.lowercased()
        if identifier.hasPrefix("zh") { return key }
        let cache = englishLookupCache
        if let exact = cache.table[key] { return exact }
        if let exact = englishBundle?.localizedString(forKey: key, value: key, table: nil),
           exact != key { return exact }
        // Dynamic runtime strings (errors/toasts with numbers or category names)
        // cannot key-match a String Catalog template literally. Rebuild the
        // template key from the same catalog first, then fill its %arg slots.
        if let matched = templateLocalized(key, templates: cache.templates) { return matched }
        return key
    }

    private static var englishLookupCache: LookupCache {
        cacheLock.lock()
        if let existing = englishCache {
            cacheLock.unlock()
            return existing
        }
        cacheLock.unlock()
        let built = loadLookupCache(resource: "LocalizationFallback")
        cacheLock.lock()
        if let existing = englishCache {
            cacheLock.unlock()
            return existing
        }
        englishCache = built
        cacheLock.unlock()
        return built
    }

    private static var traditionalLookupCache: LookupCache {
        cacheLock.lock()
        if let existing = traditionalCache {
            cacheLock.unlock()
            return existing
        }
        cacheLock.unlock()
        let built = loadLookupCache(resource: "LocalizationFallback.zh-Hant")
        cacheLock.lock()
        if let existing = traditionalCache {
            cacheLock.unlock()
            return existing
        }
        traditionalCache = built
        cacheLock.unlock()
        return built
    }

    private static func loadLookupCache(resource: String) -> LookupCache {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let table = try? JSONDecoder().decode([String: String].self, from: data) else {
            return LookupCache(table: [:], templates: [])
        }
        let sorted = table.filter { $0.key.contains("%arg") }
            .sorted { lhs, rhs in
                // Prefer the candidate with the most literal context. A generic
                // "%arg %arg" is long but can swallow "共 18 笔" or "4 个子分类"
                // and leak the source string if length alone decides the winner.
                let leftLiteral = lhs.key.replacingOccurrences(of: "%arg", with: "").count
                let rightLiteral = rhs.key.replacingOccurrences(of: "%arg", with: "").count
                if leftLiteral != rightLiteral { return leftLiteral > rightLiteral }
                if lhs.key.count != rhs.key.count { return lhs.key.count > rhs.key.count }
                return lhs.key < rhs.key
            }
        var templates: [CompiledTemplate] = []
        templates.reserveCapacity(sorted.count)
        for (key, translation) in sorted {
            let pieces = key.components(separatedBy: "%arg")
            // Empty interior pieces mean two placeholders are adjacent and the
            // split is ambiguous; leading/trailing placeholders are fine.
            if pieces.dropFirst().dropLast().contains(where: { $0.isEmpty }) { continue }
            guard !pieces.joined().isEmpty else { continue }
            templates.append(CompiledTemplate(
                pieces: pieces,
                translatedPieces: translation.components(separatedBy: "%arg")
            ))
        }
        return LookupCache(table: table, templates: templates)
    }

    private static func templateLocalized(_ value: String, templates: [CompiledTemplate]) -> String? {
        for template in templates {
            let pieces = template.pieces
            var remainder = Substring(value)
            if let first = pieces.first, !first.isEmpty {
                guard remainder.hasPrefix(first) else { continue }
                remainder = remainder.dropFirst(first.count)
            }
            var captures: [String] = []
            captures.reserveCapacity(max(0, pieces.count - 1))
            var matched = true
            for (index, piece) in pieces.dropFirst().enumerated() {
                let isLast = index == pieces.count - 2
                if isLast {
                    // A trailing placeholder (e.g. "保存语言失败：%arg") takes
                    // the rest of the value; an empty suffix is valid.
                    if piece.isEmpty {
                        captures.append(String(remainder))
                    } else {
                        guard remainder.hasSuffix(piece) else { matched = false; break }
                        captures.append(String(remainder.dropLast(piece.count)))
                    }
                    remainder = ""
                } else {
                    guard !piece.isEmpty, let range = remainder.range(of: piece) else { matched = false; break }
                    captures.append(String(remainder[..<range.lowerBound]))
                    remainder = remainder[range.upperBound...]
                }
            }
            guard matched else { continue }
            var output = ""
            for (index, piece) in template.translatedPieces.enumerated() {
                output += piece
                if index < captures.count { output += captures[index] }
            }
            return output
        }
        return nil
    }
}
