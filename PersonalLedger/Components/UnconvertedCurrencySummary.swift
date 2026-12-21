import SwiftUI

/// Shows original-currency amounts that were deliberately saved without a
/// valid exchange rate. They are NEVER added to base-currency totals.
struct UnconvertedCurrencySummary: View {
    let buckets: [UnconvertedCurrencyBucket]
    /// P4.1.2 privacy: hide original-currency amounts (and their accessibility
    /// text) without changing the counts, currency code or which bills exist.
    var amountHidden: Bool = false

    var body: some View {
        if !buckets.isEmpty {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text("未换算 · 未计入合计")
                        .font(.caption.weight(.semibold))
                        .accessibilityIdentifier("unconverted.summary")
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.orange)
                ForEach(buckets) { bucket in
                    HStack(spacing: 6) {
                        Text(bucket.type.title)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(bucket.type.tint)
                        Text(bucket.currencyCode)
                            .font(.caption2.monospaced())
                        Text(amountHidden
                             ? AmountPrivacy.masked
                             : CurrencyDisplay.number(minor: bucket.amountMinor,
                                                      currencyCode: bucket.currencyCode))
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                        Spacer(minLength: 4)
                        Text(L10n.localized("\(bucket.count) 笔"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("unconverted.\(bucket.id)")
                }
                Text("这些账单保留原始金额。补充汇率或编辑账单后才会进入基准货币合计。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .background(Color.orange.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}
