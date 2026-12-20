import XCTest
import StoreKit
import StoreKitTest
@testable import PersonalLedger

@MainActor
final class ProStoreTests: XCTestCase {
    private var session: SKTestSession!
    private let expectedProductID = "com.personalledger.ios.pro"

    override func setUp() async throws {
        session = try SKTestSession(configurationFileNamed: "LedgerPro")
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
    }

    override func tearDown() async throws {
        session?.clearTransactions()
        session = nil
    }

    func testLoadsOneNonConsumableProProduct() async throws {
        XCTAssertEqual(LedgerProConfiguration.productID, expectedProductID)
        let store = ProStore()
        XCTAssertEqual(store.state, .checking)

        await store.refreshEntitlements()
        XCTAssertEqual(store.state, .free)
        await store.loadProductIfNeeded()
        XCTAssertNil(store.errorMessage)
        XCTAssertEqual(store.product?.id, expectedProductID)
        XCTAssertEqual(store.product?.type, .nonConsumable)
        XCTAssertFalse(try XCTUnwrap(store.product?.displayPrice).isEmpty)
    }

    func testSuccessfulPurchaseUnlocksAndALaterStoreRestoresEntitlement() async throws {
        let store = ProStore()
        await store.refreshEntitlements()
        await store.loadProductIfNeeded()
        let product = try XCTUnwrap(store.product)
        XCTAssertEqual(product.id, expectedProductID)

        await store.purchase()
        XCTAssertTrue(store.isPro)
        XCTAssertNil(store.errorMessage)
        XCTAssertTrue(store.message?.contains("已购买") == true)
        XCTAssertEqual(session.allTransactions().count, 1)

        // A fresh instance (like a reinstall or a second device using the same
        // Apple Account) reads the entitlement from StoreKit, not UserDefaults.
        let fresh = ProStore()
        await fresh.refreshEntitlements()
        XCTAssertTrue(fresh.isPro)
    }

    func testFailedPurchaseShowsAnErrorAndDoesNotUnlock() async throws {
        let store = ProStore()
        await store.refreshEntitlements()
        await store.loadProductIfNeeded()
        _ = try XCTUnwrap(store.product)
        try await session.setSimulatedError(
            SKTestFailures.Purchase.purchase(.productUnavailable), forAPI: StoreKitPurchaseAPI()
        )

        await store.purchase()
        XCTAssertFalse(store.isPro)
        XCTAssertNil(store.message)
        XCTAssertNotNil(store.errorMessage)
    }

    func testCancelledResultLeavesTheStoreFreeAndClearsPreviousMessages() async throws {
        let store = ProStore()
        await store.refreshEntitlements()
        await store.handlePurchaseResult(.userCancelled)
        XCTAssertFalse(store.isPro)
        XCTAssertNil(store.message)
        XCTAssertNil(store.errorMessage)
    }

    func testDisplayPriceUsesTheStorefrontCurrency() async throws {
        session.storefront = "USA"
        session.locale = Locale(identifier: "en_US")
        let usStore = ProStore()
        await usStore.loadProductIfNeeded()
        let usPrice = try XCTUnwrap(usStore.product?.displayPrice)

        session.storefront = "GBR"
        session.locale = Locale(identifier: "en_GB")
        let ukStore = ProStore()
        await ukStore.loadProductIfNeeded()
        let ukPrice = try XCTUnwrap(ukStore.product?.displayPrice)

        XCTAssertNotEqual(usPrice, ukPrice)
        XCTAssertTrue(usPrice.contains("$") || usPrice.contains("USD"), usPrice)
        XCTAssertTrue(ukPrice.contains("£") || ukPrice.contains("GBP"), ukPrice)
    }
}
