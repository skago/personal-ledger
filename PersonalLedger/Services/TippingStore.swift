import Foundation
import Observation
import StoreKit

/// Product IDs are maintained outside the view/layout code. They live in
/// Info.plist (`TipProductIDs`) so App Store Connect configuration can change
/// without hard-coded RMB amounts in the UI. The four defaults match the local
/// StoreKit Testing configuration; real App Store Connect IDs need to match.
enum TippingConfiguration {
    static let fallbackProductIDs = [
        "coffee.small",
        "coffee.medium",
        "coffee.large",
        "coffee.support"
    ]

    static var productIDs: [String] {
        if let configured = Bundle.main.object(forInfoDictionaryKey: "TipProductIDs") as? [String] {
            let cleaned = configured.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if !cleaned.isEmpty { return cleaned }
        }
        return fallbackProductIDs
    }
}

@MainActor
@Observable
final class TippingStore {
    var products: [Product] = []
    var isLoading = false
    var message: String?
    var errorMessage: String?

    func load() async {
        guard products.isEmpty, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let requestedIDs = TippingConfiguration.productIDs
            let loaded = try await Product.products(for: requestedIDs)
            let order = Dictionary(uniqueKeysWithValues: requestedIDs.enumerated().map { ($0.element, $0.offset) })
            products = loaded.sorted { (order[$0.id] ?? Int.max) < (order[$1.id] ?? Int.max) }
            if products.isEmpty {
                errorMessage = "当前 App Store 地区没有返回可用的打赏项目。请确认商品已在 App Store Connect 配置并可用于此地区。"
            } else {
                errorMessage = nil
            }
        } catch {
            errorMessage = "读取 App Store 打赏项目失败：\(error.localizedDescription)"
        }
    }

    func purchase(_ product: Product) async {
        message = nil
        errorMessage = nil
        do {
            let result = try await product.purchase()
            await handlePurchaseResult(result)
        } catch {
            errorMessage = "购买失败：\(error.localizedDescription)"
        }
    }

    /// Pure result handling (kept separate so cancellation / pending branches can
    /// be verified without asserting a fake success).
    func handlePurchaseResult(_ result: Product.PurchaseResult) async {
        message = nil
        errorMessage = nil
        switch result {
        case .success(let verification):
            switch verification {
            case .verified(let transaction):
                await transaction.finish()
                message = "谢谢你的支持！打赏已收到，不会解锁任何额外功能。"
            case .unverified:
                errorMessage = "购买票据未能通过 App Store 验证，请稍后再试。"
            }
        case .userCancelled:
            // message/error were cleared before purchase; do not show success.
            break
        case .pending:
            message = "购买正在等待 App Store 确认，确认完成后会显示感谢信息。"
        @unknown default:
            break
        }
    }
}
