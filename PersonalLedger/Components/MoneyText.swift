import SwiftUI

struct MoneyText: View {
    enum Style {
        case compact
        case currency
        case signedCurrency
        case plain
    }

    let minor: Int64
    var type: TransactionType?
    var style: Style = .compact
    var font: Font = .body
    var weight: Font.Weight = .semibold
    /// nil uses the active base currency display context.
    var currencyCode: String? = nil

    private var text: String {
        switch style {
        case .compact:
            if let type { return Money.signedCompact(minor, type: type, currencyCode: currencyCode) }
            return Money.currency(minor, currencyCode: currencyCode)
        case .currency:
            return (minor < 0 ? "-" : "") + Money.currency(abs(minor), currencyCode: currencyCode)
        case .signedCurrency:
            if let type { return Money.signedCurrency(minor, type: type, currencyCode: currencyCode) }
            return (minor < 0 ? "-" : "") + Money.currency(minor, currencyCode: currencyCode)
        case .plain:
            return Money.plain(minor, type: type, currencyCode: currencyCode)
        }
    }

    private var tint: Color {
        if style == .currency || style == .plain { return .primary }
        return type?.tint ?? .primary
    }

    var body: some View {
        Text(text)
            .font(font)
            .fontWeight(weight)
            .monospacedDigit()
            .foregroundStyle(tint)
            .lineLimit(1)
            .minimumScaleFactor(0.72)
            .accessibilityLabel(L10n.localized(type.map { "\($0.title) \(text)" } ?? text))
    }
}
