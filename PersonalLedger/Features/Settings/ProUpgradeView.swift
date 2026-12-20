import SwiftUI

/// The single purchase screen for the one-time Ledger Pro unlock. It is also
/// shown when a gated feature is tapped, so it names that feature at the top.
struct ProUpgradeView: View {
    @Environment(AppModel.self) private var app
    let featureTitle: String?

    init(featureTitle: String? = nil) {
        self.featureTitle = featureTitle
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let featureTitle {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(L10n.localized(featureTitle), systemImage: "lock.fill")
                            .font(.headline)
                        Text("这是账页 Pro 功能。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(uiColor: .secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }

                header
                unlockSection
                featuresCard
                freeCard
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("账页 Pro")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await app.pro.start()
            if !app.pro.isPro { await app.pro.loadProductIfNeeded() }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 54, height: 54)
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
            Text("一次买断，解锁便捷功能。核心记账始终免费。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var unlockSection: some View {
        if app.pro.isPro {
            VStack(alignment: .leading, spacing: 8) {
                Label("账页 Pro 已解锁", systemImage: "checkmark.seal.fill")
                    .font(.headline)
                    .foregroundStyle(Color.ledgerIncome)
                Text("感谢支持。Pro 功能现在可用；同一 Apple 账户可在其他设备恢复购买。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let message = app.pro.message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("pro.message")
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.ledgerIncomeSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else if app.pro.isCheckingEntitlement {
            HStack(spacing: 10) {
                ProgressView()
                Text("正在确认 Pro 状态…")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else {
            purchaseCard
        }
    }

    private var purchaseCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let product = app.pro.product {
                HStack(alignment: .firstTextBaseline) {
                    Text(product.displayName)
                        .font(.headline)
                    Spacer(minLength: 8)
                    Text(product.displayPrice)
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(Color.accentColor)
                }
                if !product.description.isEmpty {
                    Text(product.description)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if app.pro.isLoadingProduct {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在读取 Pro 商品…")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if let message = app.pro.message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("pro.message")
            }
            if let error = app.pro.errorMessage {
                InlineNotice(icon: "exclamationmark.triangle.fill", text: error, tint: .orange)
                    .accessibilityIdentifier("pro.error")
            }

            Button {
                Task { await app.pro.purchase() }
            } label: {
                HStack(spacing: 8) {
                    if app.pro.isPurchasing { ProgressView().tint(.white) }
                    Text("购买 Pro")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity, minHeight: 46)
            }
            .buttonStyle(.borderedProminent)
            .disabled(app.pro.product == nil || app.pro.isPurchasing)
            .accessibilityIdentifier("pro.purchase")

            Button("恢复购买") {
                Task { await app.pro.restorePurchases() }
            }
            .frame(maxWidth: .infinity, minHeight: 38)
            .disabled(app.pro.isRestoring)
            .accessibilityIdentifier("pro.restore")

            Text("一次购买，不是订阅。更换设备后可用同一 Apple 账户恢复购买。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var featuresCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pro 解锁")
                .font(.headline)
            proFeature(icon: "clock.arrow.circlepath",
                       title: "自动备份",
                       detail: "快照写到本机、iCloud Drive 或你选择的文件夹")
            proFeature(icon: "arrow.2.squarepath",
                       title: "范围备份与合并",
                       detail: "按日期、类型或分类导出，并选择性合并恢复")
            proFeature(icon: "photo.on.rectangle",
                       title: "自定义分类图标",
                       detail: "从相册选择图片作为分类图标")
            proFeature(icon: "chart.bar.xaxis",
                       title: "顶部指标自定义",
                       detail: "选择并排序「我的」顶部的 1–4 个指标")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var freeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("免费版已包含")
                .font(.headline)
            freeFeature("记账、明细、搜索、收支趋势与分类统计")
            freeFeature("完整 JSON 备份与恢复")
            freeFeature("多币种与手动汇率")
            freeFeature("应用锁、语言与外观")
            Text("这些核心功能不收费也不会上锁。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func proFeature(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(Color.accentColor)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(L10n.localized(title))
                    .font(.subheadline.weight(.semibold))
                Text(L10n.localized(detail))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func freeFeature(_ text: String) -> some View {
        Label(L10n.localized(text), systemImage: "checkmark.circle.fill")
            .font(.subheadline)
            .foregroundStyle(.primary)
            .labelStyle(.titleAndIcon)
    }
}
