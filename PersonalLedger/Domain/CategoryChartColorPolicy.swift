import Foundation

/// Assigns visually distinct colors for the category charts.
///
/// A category's own color stays the preferred source of truth. When several
/// categories in the current chart share one stored color, the first (charts
/// are already sorted by amount) keeps it and the rest receive unused entries
/// from a categorical palette. This is display-only, deterministic for the
/// same ordered input, and needs no database column or migration.
enum CategoryChartColorPolicy {
    struct Preference: Equatable {
        let id: String
        let color: String
    }

    /// Categorical colors used only to resolve collisions. Kept as hex strings
    /// so the policy has no dependency on UI frameworks and can be unit-tested.
    static let fallbackPalette: [String] = [
        "#4E79A7", "#F28E2B", "#E15759", "#76B7B2", "#59A14F",
        "#EDC948", "#B07AA1", "#FF9DA7", "#9C755F", "#BAB0AC",
        "#86BCB6", "#F1CE63", "#D37295", "#A0CBE8", "#FFBE7D",
        "#8CD17D", "#B6992D", "#499894", "#79706E", "#D4A6C8"
    ]

    static func assignments(for preferences: [Preference]) -> [String: String] {
        let preferredKeys = Set(preferences.map { normalized($0.color) }.filter { !$0.isEmpty })
        var used = Set<String>()
        var result: [String: String] = [:]
        var paletteIndex = 0
        var generatedIndex = 0

        for preference in preferences {
            let preferred = normalized(preference.color)
            if !preferred.isEmpty && !used.contains(preferred) {
                result[preference.id] = preference.color
                used.insert(preferred)
                continue
            }

            var chosen: String?
            while paletteIndex < fallbackPalette.count {
                let candidate = fallbackPalette[paletteIndex]
                paletteIndex += 1
                let key = normalized(candidate)
                if !used.contains(key) && !preferredKeys.contains(key) {
                    chosen = candidate
                    used.insert(key)
                    break
                }
            }

            while chosen == nil && generatedIndex < 360 {
                let candidate = generatedHex(generatedIndex)
                generatedIndex += 1
                let key = normalized(candidate)
                if !used.contains(key) && !preferredKeys.contains(key) {
                    chosen = candidate
                    used.insert(key)
                    break
                }
            }

            result[preference.id] = chosen ?? fallbackPalette[paletteIndex % fallbackPalette.count]
        }
        return result
    }

    private static func normalized(_ hex: String) -> String {
        hex.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Golden-angle hues keep generating distinct candidates after the curated
    /// palette is exhausted (for users with very large category trees).
    private static func generatedHex(_ sequence: Int) -> String {
        let hue = (Double(sequence) * 0.618033988749895).truncatingRemainder(dividingBy: 1)
        let c = 0.78 * 0.55
        let sector = hue * 6
        let x = c * (1 - abs(sector.truncatingRemainder(dividingBy: 2) - 1))
        let (red, green, blue): (Double, Double, Double)
        switch sector {
        case 0..<1: (red, green, blue) = (c, x, 0)
        case 1..<2: (red, green, blue) = (x, c, 0)
        case 2..<3: (red, green, blue) = (0, c, x)
        case 3..<4: (red, green, blue) = (0, x, c)
        case 4..<5: (red, green, blue) = (x, 0, c)
        default: (red, green, blue) = (c, 0, x)
        }
        let m = 0.78 - c
        return String(format: "#%02X%02X%02X",
                      Int(((red + m) * 255).rounded()),
                      Int(((green + m) * 255).rounded()),
                      Int(((blue + m) * 255).rounded()))
    }
}
