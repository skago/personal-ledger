import Foundation
import Observation
import StoreKit

/// The single non-consumable "Ledger Pro" product. The product identifier is
/// kept in Info.plist so it is visible next to the rest of the App Store
/// configuration; the fallback must match it exactly.
enum LedgerProConfiguration {
    static let fallbackProductID = "com.personalledger.ios.pro"

    static var productID: String {
        if let configured = Bundle.main.object(forInfoDictionaryKey: "ProProductID") as? String {
            let cleaned = configured.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty { return cleaned }
        }
        return fallbackProductID
    }
}

/// Retained one-time Ledger Pro StoreKit infrastructure. P1 removed every
/// Pro gate from existing features and there is no approved Pro-only benefit
/// yet, so this store is observed but not offered for sale by the UI.
/// Entitlements come from StoreKit's current entitlements rather than a local
/// "unlocked" flag, so a future restore can use the same Apple Account.
@MainActor
@Observable
final class ProStore {
    enum State: Equatable {
        case checking
        case free
        case pro
    }

    private(set) var state: State
    private(set) var product: Product?
    private(set) var isLoadingProduct = false
    private(set) var isPurchasing = false
    private(set) var isRestoring = false
    private(set) var message: String?
    private(set) var errorMessage: String?

    @ObservationIgnored private let productID: String
    @ObservationIgnored private let entitlementOverride: Bool?
    @ObservationIgnored private var transactionUpdatesTask: Task<Void, Never>?
    @ObservationIgnored private var didStartObserving = false

    /// `entitlementOverride` is for the DEBUG UI-test app only. Production
    /// always reads the App Store entitlement.
    init(productID: String = LedgerProConfiguration.productID, entitlementOverride: Bool? = nil) {
        self.productID = productID
        self.entitlementOverride = entitlementOverride
        self.state = entitlementOverride.map { $0 ? .pro : .free } ?? .checking
    }

    var isPro: Bool { state == .pro }
    var isCheckingEntitlement: Bool { state == .checking }

    /// Listen for purchases/restores completed outside this screen (another
    /// device, refund, family member) and then refresh the current entitlement.
    func start() async {
        startObservingTransactionsIfNeeded()
        await refreshEntitlements()
    }

    func refreshEntitlements() async {
        guard entitlementOverride == nil else { return }
        var owned = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            if transaction.productID == productID {
                owned = true
            }
        }
        state = owned ? .pro : .free
        startObservingTransactionsIfNeeded()
    }

    private func startObservingTransactionsIfNeeded() {
        guard entitlementOverride == nil, !didStartObserving else { return }
        didStartObserving = true
        transactionUpdatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                await self.processTransactionUpdate(result)
            }
        }
    }

    private func processTransactionUpdate(_ result: VerificationResult<Transaction>) async {
        switch result {
        case .verified(let transaction):
            if transaction.productID == productID {
                await refreshEntitlements()
            }
            await transaction.finish()
        case .unverified:
            errorMessage = L10n.localized("购买票据未能通过 App Store 验证，请稍后再试。")
        }
    }

    /// Product metadata is requested only when the Pro screen is opened, not
    /// on app launch. Entitlement checks use StoreKit's local current
    /// entitlements and the transaction-update listener.
    func loadProductIfNeeded() async {
        guard entitlementOverride == nil, product == nil, !isLoadingProduct else { return }
        isLoadingProduct = true
        defer { isLoadingProduct = false }
        do {
            let loaded = try await Product.products(for: [productID])
            if let first = loaded.first {
                product = first
                errorMessage = nil
            } else {
                errorMessage = L10n.localized("当前 App Store 地区没有返回可用的 Pro 商品，不影响任何功能。")
            }
        } catch {
            errorMessage = L10n.localized("读取 Pro 商品失败：\(error.localizedDescription)")
        }
    }

    func purchase() async {
        guard !isPurchasing else { return }
        if product == nil { await loadProductIfNeeded() }
        guard let product else { return }
        isPurchasing = true
        message = nil
        errorMessage = nil
        defer { isPurchasing = false }
        do {
            let result = try await product.purchase()
            await handlePurchaseResult(result)
        } catch {
            errorMessage = L10n.localized("购买 Pro 失败：\(error.localizedDescription)")
        }
    }

    /// Kept as a separate method so cancellation and pending results can be
    /// covered without relying on a real purchase sheet.
    func handlePurchaseResult(_ result: Product.PurchaseResult) async {
        switch result {
        case .success(let verification):
            switch verification {
            case .verified(let transaction):
                await transaction.finish()
                await refreshEntitlements()
                if isPro {
                    message = L10n.localized("已购买账页 Pro，感谢支持。")
                } else {
                    errorMessage = L10n.localized("购买票据未能通过 App Store 验证，请稍后再试。")
                }
            case .unverified:
                errorMessage = L10n.localized("购买票据未能通过 App Store 验证，请稍后再试。")
            }
        case .userCancelled:
            break
        case .pending:
            message = L10n.localized("购买正在等待 App Store 确认，确认完成后会自动解锁。")
        @unknown default:
            break
        }
    }

    func restorePurchases() async {
        guard !isRestoring else { return }
        isRestoring = true
        message = nil
        errorMessage = nil
        defer { isRestoring = false }
        do {
            try await AppStore.sync()
            await refreshEntitlements()
            if isPro {
                message = L10n.localized("已恢复账页 Pro。")
            } else if errorMessage == nil {
                message = L10n.localized("没有找到可恢复的购买。")
            }
        } catch {
            errorMessage = L10n.localized("恢复购买失败：\(error.localizedDescription)")
        }
    }
}
