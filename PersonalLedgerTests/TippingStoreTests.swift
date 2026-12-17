import XCTest
import StoreKit
import StoreKitTest
@testable import PersonalLedger

@MainActor
final class TippingStoreTests: XCTestCase {
    private var session: SKTestSession!

    override func setUp() async throws {
        session = try SKTestSession(configurationFileNamed: "TipTiers")
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
    }

    override func tearDown() async throws {
        session?.clearTransactions()
        session = nil
    }

    func testLoadsAllConfiguredTiersUsingStoreKitTesting() async throws {
        let store = TippingStore()
        await store.load()
        XCTAssertNil(store.errorMessage)
        XCTAssertEqual(store.products.map(\.id), TippingConfiguration.productIDs)
        XCTAssertEqual(store.products.count, 4)
        XCTAssertTrue(store.products.allSatisfy { !$0.displayPrice.isEmpty })
        XCTAssertTrue(store.products.allSatisfy { !$0.displayName.isEmpty })
    }

    func testSuccessfulPurchaseShowsThanksAndCreatesTransaction() async throws {
        let store = TippingStore()
        await store.load()
        let product = try XCTUnwrap(store.products.first)
        await store.purchase(product)
        XCTAssertNil(store.errorMessage)
        XCTAssertTrue(store.message?.contains("谢谢") == true)
        XCTAssertEqual(session.allTransactions().count, 1)
    }

    func testFailedPurchaseShowsAnErrorInsteadOfThanks() async throws {
        let store = TippingStore()
        await store.load()
        let product = try XCTUnwrap(store.products.first)
        try await session.setSimulatedError(
            SKTestFailures.Purchase.purchase(.productUnavailable), forAPI: StoreKitPurchaseAPI()
        )
        await store.purchase(product)
        XCTAssertNil(store.message)
        XCTAssertNotNil(store.errorMessage)
    }

    func testCancelledResultClearsPreviousSuccessMessage() async throws {
        let store = TippingStore()
        store.message = "之前的感谢信息"
        store.errorMessage = "之前的错误"
        await store.handlePurchaseResult(.userCancelled)
        XCTAssertNil(store.message)
        XCTAssertNil(store.errorMessage)
    }

    func testDisplayPriceUsesStorefrontCurrency() async throws {
        session.storefront = "USA"
        session.locale = Locale(identifier: "en_US")
        let usStore = TippingStore()
        await usStore.load()
        let usPrice = try XCTUnwrap(usStore.products.first?.displayPrice)

        session.storefront = "GBR"
        session.locale = Locale(identifier: "en_GB")
        let ukStore = TippingStore()
        await ukStore.load()
        let ukPrice = try XCTUnwrap(ukStore.products.first?.displayPrice)

        XCTAssertNotEqual(usPrice, ukPrice)
        XCTAssertTrue(usPrice.contains("$") || usPrice.contains("USD"), usPrice)
        XCTAssertTrue(ukPrice.contains("£") || ukPrice.contains("GBP"), ukPrice)
    }
}
