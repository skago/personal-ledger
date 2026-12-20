import SwiftUI

/// P1 perspective: the one-time Pro model is retained, but no Pro-only
/// benefit has been approved, implemented and accepted yet. This screen must
/// therefore explain the plan without offering a purchase. StoreKit purchase
/// and restore code stays in `ProStore` for the future approved offering.
struct ProUpgradeView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 52, height: 52)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("账页 Pro")
                            .font(.title2.bold())
                        Text("一次买断，不是订阅")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Text("当前版本没有已批准并完成验收的 Pro 专属权益，因此暂未开放购买。所有现有功能均可免费使用。")
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("pro.plan.unavailable")

                planCard(title: "Pro 的用途") {
                    planRow("支持独立开发者持续维护和更新")
                    planRow("部分新增的正式功能可先向 Pro 用户开放")
                    planRow("部分确有额外价值的长期高级能力")
                }

                planCard(title: "开放原则") {
                    planRow("新增功能先完成开发、测试和正式发布质量验收")
                    planRow("TestFlight 仅是发布测试，不作为 Pro 权益")
                    planRow("不人为限制现有功能来制造 Pro 差异")
                    planRow("新功能是否收费、何时向全部用户免费，会按产品决定在发布说明中注明")
                }

                Text("一次买断，不是订阅。新增 Pro 权益未来会在完成验收后公布。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("账页 Pro")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func planCard<Content: View>(title: String,
                                         @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.localized(title))
                .font(.headline)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func planRow(_ text: String) -> some View {
        Label(L10n.localized(text), systemImage: "checkmark.circle.fill")
            .font(.subheadline)
            .foregroundStyle(.primary)
            .labelStyle(.titleAndIcon)
    }
}
