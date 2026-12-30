import SwiftUI
import UIKit

private enum HexColorCache {
    static let lock = NSLock()
    static var storage: [String: Color] = [:]
}

extension Color {
    init(hex: String) {
        HexColorCache.lock.lock()
        if let cached = HexColorCache.storage[hex] {
            HexColorCache.lock.unlock()
            self = cached
            return
        }
        HexColorCache.lock.unlock()

        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let red, green, blue: Double
        switch cleaned.count {
        case 3:
            red = Double((value >> 8) & 0xF) / 15
            green = Double((value >> 4) & 0xF) / 15
            blue = Double(value & 0xF) / 15
        case 6:
            red = Double((value >> 16) & 0xFF) / 255
            green = Double((value >> 8) & 0xFF) / 255
            blue = Double(value & 0xFF) / 255
        default:
            red = 0.4; green = 0.5; blue = 0.6
        }
        let color = Color(.sRGB, red: red, green: green, blue: blue, opacity: 1)
        HexColorCache.lock.lock()
        if HexColorCache.storage.count < 256 {
            HexColorCache.storage[hex] = color
        }
        HexColorCache.lock.unlock()
        self = color
    }

    static let ledgerIncome = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.39, green: 0.83, blue: 0.61, alpha: 1)
            : UIColor(red: 0.06, green: 0.48, blue: 0.31, alpha: 1)
    })
    static let ledgerExpense = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 1.0, green: 0.49, blue: 0.42, alpha: 1)
            : UIColor(red: 0.76, green: 0.24, blue: 0.19, alpha: 1)
    })
    static let ledgerIncomeSoft = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.16, green: 0.30, blue: 0.23, alpha: 1)
            : UIColor(red: 0.88, green: 0.95, blue: 0.91, alpha: 1)
    })
    static let ledgerExpenseSoft = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.34, green: 0.19, blue: 0.17, alpha: 1)
            : UIColor(red: 0.98, green: 0.91, blue: 0.89, alpha: 1)
    })

    /// Warm, low-glare surfaces used by the bookkeeping-first screens. They
    /// are system colors, not bundled fonts or third-party assets: the warm
    /// paper tone makes the ledger feel less like a settings screen while
    /// leaving income/expense red-green semantics untouched.
    static let ledgerCanvas = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.055, green: 0.071, blue: 0.063, alpha: 1)
            : UIColor(red: 0.969, green: 0.961, blue: 0.929, alpha: 1)
    })
    static let ledgerCard = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.102, green: 0.125, blue: 0.114, alpha: 1)
            : UIColor(red: 1, green: 1, blue: 1, alpha: 1)
    })
    static let ledgerFill = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.137, green: 0.169, blue: 0.153, alpha: 1)
            : UIColor(red: 0.949, green: 0.933, blue: 0.898, alpha: 1)
    })
    static let ledgerHeroSurface = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.133, green: 0.141, blue: 0.110, alpha: 1)
            : UIColor(red: 0.980, green: 0.941, blue: 0.835, alpha: 1)
    })
    static let ledgerHeroBorder = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.220, green: 0.251, blue: 0.212, alpha: 1)
            : UIColor(red: 0.902, green: 0.843, blue: 0.722, alpha: 1)
    })
    /// Subtle warm hairline border for standard cards sitting on `ledgerCanvas`.
    static let ledgerBorder = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.173, green: 0.208, blue: 0.188, alpha: 1)
            : UIColor(red: 0.906, green: 0.878, blue: 0.812, alpha: 1)
    })
    /// Warm amber-gold accent echoing the TallySeed icon's golden seed.
    static let ledgerGold = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.898, green: 0.706, blue: 0.329, alpha: 1)
            : UIColor(red: 0.710, green: 0.490, blue: 0.118, alpha: 1)
    })
    static let ledgerGoldSoft = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.220, green: 0.180, blue: 0.106, alpha: 1)
            : UIColor(red: 0.973, green: 0.925, blue: 0.820, alpha: 1)
    })
    /// Calm editorial badge tones replacing garish rainbow settings icons.
    static let ledgerSage = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.431, green: 0.769, blue: 0.659, alpha: 1)
            : UIColor(red: 0.125, green: 0.380, blue: 0.322, alpha: 1)
    })
    static let ledgerSageSoft = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.114, green: 0.196, blue: 0.169, alpha: 1)
            : UIColor(red: 0.894, green: 0.941, blue: 0.922, alpha: 1)
    })
    static let ledgerSlate = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.580, green: 0.702, blue: 0.796, alpha: 1)
            : UIColor(red: 0.286, green: 0.388, blue: 0.467, alpha: 1)
    })
    static let ledgerSlateSoft = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.129, green: 0.165, blue: 0.192, alpha: 1)
            : UIColor(red: 0.910, green: 0.933, blue: 0.949, alpha: 1)
    })
    static let ledgerTerracotta = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.918, green: 0.545, blue: 0.471, alpha: 1)
            : UIColor(red: 0.706, green: 0.306, blue: 0.235, alpha: 1)
    })
    static let ledgerTerracottaSoft = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.212, green: 0.133, blue: 0.118, alpha: 1)
            : UIColor(red: 0.969, green: 0.906, blue: 0.890, alpha: 1)
    })
    static let ledgerInk = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.776, green: 0.702, blue: 0.596, alpha: 1)
            : UIColor(red: 0.431, green: 0.365, blue: 0.278, alpha: 1)
    })
    static let ledgerInkSoft = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.176, green: 0.153, blue: 0.125, alpha: 1)
            : UIColor(red: 0.941, green: 0.918, blue: 0.878, alpha: 1)
    })
}

extension TransactionType {
    var tint: Color { self == .income ? .ledgerIncome : .ledgerExpense }
    var softTint: Color { self == .income ? .ledgerIncomeSoft : .ledgerExpenseSoft }
}

extension View {
    /// Standard page padding used by bespoke ScrollView layouts.
    func ledgerPagePadding() -> some View {
        padding(.horizontal, 16)
    }

    /// Unifies inset-grouped lists and forms onto the Warm Editorial Paper canvas.
    func ledgerGroupedList() -> some View {
        self
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.ledgerCanvas)
    }

    /// Unifies bespoke ScrollView / ZStack screens onto the Warm Editorial Paper canvas.
    func ledgerPageBackground() -> some View {
        self.background(Color.ledgerCanvas)
    }

    /// Editorial card container: warm ivory surface with subtle hairline border.
    func ledgerEditorialCard(cornerRadius: CGFloat = 16, padding: CGFloat = 14) -> some View {
        self
            .padding(padding)
            .background(Color.ledgerCard, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.ledgerBorder, lineWidth: 0.75)
            )
    }
}

/// Cohesive soft-tinted editorial icon badge for menu rows and feature cards.
struct LedgerIconBadge: View {
    let systemImage: String
    let tint: Color
    let softTint: Color
    var size: CGFloat = 30
    var iconSize: CGFloat = 14
    var cornerRadius: CGFloat = 8

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: iconSize, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(softTint, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(tint.opacity(0.18), lineWidth: 0.5)
            )
            .accessibilityHidden(true)
    }
}

struct CommunityMark: View {
    var size: CGFloat = 74

    var body: some View {
        Image(systemName: "book.closed.fill")
            .font(.system(size: size * 0.6))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(.teal, in: RoundedRectangle(cornerRadius: size * 0.22))
            .accessibilityHidden(true)
    }
}

enum LedgerSymbols {
    private static let lock = NSLock()
    private static var availabilityCache: [String: Bool] = [:]

    /// Validates an SF Symbol name once per process and caches the result so
    /// high-density lists (Home, Category Management, Quick Entry) never call
    /// `UIImage(systemName:)` repeatedly on the main thread during layout.
    static func validName(_ name: String, fallback: String = "tag.fill") -> String {
        lock.lock()
        if let available = availabilityCache[name] {
            lock.unlock()
            return available ? name : fallback
        }
        lock.unlock()

        let available = UIImage(systemName: name) != nil
        lock.lock()
        if availabilityCache.count < 512 {
            availabilityCache[name] = available
        }
        lock.unlock()
        return available ? name : fallback
    }
}

extension View {
    /// Keep dismissal inside the page safe area while an input is focused.
    func ledgerKeyboardDone(_ focused: Bool, id: String, dismiss: @escaping () -> Void) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            if focused {
                HStack {
                    Spacer()
                    Button("完成", action: dismiss)
                        .font(.body.weight(.semibold))
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityIdentifier(id)
                }
                .padding(.horizontal, 16)
                .background(.regularMaterial)
            }
        }
    }
}
