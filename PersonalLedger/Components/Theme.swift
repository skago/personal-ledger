import SwiftUI
import UIKit

extension Color {
    init(hex: String) {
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
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: 1)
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
}

enum LedgerSymbols {
    static func validName(_ name: String, fallback: String = "tag.fill") -> String {
        UIImage(systemName: name) == nil ? fallback : name
    }
}
