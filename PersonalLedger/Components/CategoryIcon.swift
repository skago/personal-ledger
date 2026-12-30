import SwiftUI

struct CategoryIcon: View {
    @Environment(AppModel.self) private var app
    let category: CategoryRecord
    var size: CGFloat = 40

    var body: some View {
        let tint = Color(hex: category.color)
        Group {
            if let filename = category.customIcon, let image = app.categoryIcons.image(named: filename) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .fill(tint.opacity(0.15))
                    .frame(width: size, height: size)
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                            .stroke(tint.opacity(0.22), lineWidth: 0.5)
                    )
                    .overlay {
                        Image(systemName: LedgerSymbols.validName(category.icon))
                            .font(.system(size: size * 0.42, weight: .semibold))
                            .foregroundStyle(tint)
                    }
            }
        }
        .accessibilityHidden(true)
    }
}

struct TagChip: View {
    let tag: TagRecord

    var body: some View {
        Text(L10n.localized("#\(tag.name)"))
            .font(.caption2.weight(.medium))
            .foregroundStyle(Color(hex: tag.color))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Color(hex: tag.color).opacity(0.11), in: Capsule())
            .accessibilityLabel("标签 \(tag.name)")
    }
}

struct SummaryHeader: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let incomeMinor: Int64
    let expenseMinor: Int64
    let netMinor: Int64
    let onIncome: () -> Void
    let onExpense: () -> Void
    let onNet: () -> Void

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // Three large currency columns truncate at accessibility sizes.
                // Give each metric the full width instead of dropping digits.
                VStack(alignment: .leading, spacing: 10) {
                    summaryButton(title: "收入", action: onIncome) {
                        MoneyText(minor: incomeMinor, type: .income, style: .plain,
                                  font: .headline, weight: .semibold)
                    }
                    summaryButton(title: "支出", action: onExpense) {
                        MoneyText(minor: expenseMinor, type: .expense, style: .plain,
                                  font: .headline, weight: .semibold)
                    }
                    summaryButton(title: "净额", action: onNet) {
                        MoneyText(minor: netMinor, type: nil, style: .plain,
                                  font: .headline, weight: .semibold)
                    }
                }
            } else {
                HStack(alignment: .top, spacing: 10) {
                    summaryButton(title: "收入", action: onIncome) {
                        MoneyText(minor: incomeMinor, type: .income, style: .plain,
                                  font: .callout, weight: .semibold)
                    }
                    summaryButton(title: "支出", action: onExpense) {
                        MoneyText(minor: expenseMinor, type: .expense, style: .plain,
                                  font: .callout, weight: .semibold)
                    }
                    summaryButton(title: "净额", action: onNet) {
                        MoneyText(minor: netMinor, type: nil, style: .plain,
                                  font: .callout, weight: .semibold)
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func summaryButton<Content: View>(
        title: String, action: @escaping () -> Void, @ViewBuilder content: () -> Content
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                Text(L10n.localized(title))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                content()
                    .lineLimit(1)
                    .minimumScaleFactor(0.62)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("查看对应账单")
    }
}
