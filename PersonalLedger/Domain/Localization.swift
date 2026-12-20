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

    private static var cachedEnglishBundle: Bundle?
    private static var englishTable: [String: String]?
    private static var traditionalTable: [String: String]?

    private static var isTraditionalChinese: Bool {
        let identifier = locale.identifier.lowercased()
        return identifier.hasPrefix("zh-hant") || identifier.contains("hant")
    }

    private static var englishBundle: Bundle? {
        if let cachedEnglishBundle { return cachedEnglishBundle }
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
            if let exact = traditionalLookup[key] { return exact }
            if let matched = templateLocalized(key, lookup: traditionalLookup) { return matched }
            return key
        }
        let identifier = locale.identifier.lowercased()
        if identifier.hasPrefix("zh") { return key }
        if let exact = englishLookup[key] { return exact }
        if let exact = englishBundle?.localizedString(forKey: key, value: key, table: nil),
           exact != key { return exact }
        // Dynamic runtime strings (errors/toasts with numbers or category names)
        // cannot key-match a String Catalog template literally. Rebuild the
        // template key from the same catalog first, then fill its %arg slots.
        if let matched = templateLocalized(key, lookup: englishLookup) { return matched }
        return key
    }

    private static var englishLookup: [String: String] {
        if let englishTable { return englishTable }
        guard let url = Bundle.main.url(forResource: "LocalizationFallback", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let table = try? JSONDecoder().decode([String: String].self, from: data) else {
            englishTable = [:]
            return [:]
        }
        englishTable = table
        return table
    }

    private static var traditionalLookup: [String: String] {
        if let traditionalTable { return traditionalTable }
        guard let url = Bundle.main.url(forResource: "LocalizationFallback.zh-Hant", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let table = try? JSONDecoder().decode([String: String].self, from: data) else {
            traditionalTable = [:]
            return [:]
        }
        traditionalTable = table
        return table
    }

    private static func templateLocalized(_ value: String, lookup: [String: String]) -> String? {
        let candidates = lookup.filter { $0.key.contains("%arg") }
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
        for (key, translation) in candidates {
            let pieces = key.components(separatedBy: "%arg")
            // Empty interior pieces mean two placeholders are adjacent and the
            // split is ambiguous; leading/trailing placeholders are fine.
            if pieces.dropFirst().dropLast().contains(where: { $0.isEmpty }) { continue }
            let literal = pieces.joined()
            guard !literal.isEmpty else { continue }
            var remainder = Substring(value)
            if let first = pieces.first, !first.isEmpty {
                guard remainder.hasPrefix(first) else { continue }
                remainder = remainder.dropFirst(first.count)
            }
            var captures: [String] = []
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
            let translatedPieces = translation.components(separatedBy: "%arg")
            var output = ""
            for (index, piece) in translatedPieces.enumerated() {
                output += piece
                if index < captures.count { output += captures[index] }
            }
            return output
        }
        return nil
    }
}
