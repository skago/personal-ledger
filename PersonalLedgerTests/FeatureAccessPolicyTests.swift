import XCTest
@testable import PersonalLedger

final class FeatureAccessPolicyTests: XCTestCase {
    func testEveryLegacyGateIsFreeInCurrentPolicy() {
        let policy = FeatureAccessPolicy.current
        XCTAssertEqual(policy.audiences.count, LedgerFeature.allCases.count)
        for feature in LedgerFeature.allCases {
            XCTAssertEqual(policy.audience(for: feature), .everyone,
                           "\(feature.rawValue) must remain available without Pro")
            XCTAssertTrue(policy.allows(feature, isPro: false), feature.rawValue)
            XCTAssertTrue(policy.allows(feature, isPro: true), feature.rawValue)
        }
    }

    func testProAudienceRequiresAnEntitlement() {
        let policy = FeatureAccessPolicy(audiences: [.headlineMetrics: .pro])
        XCTAssertFalse(policy.allows(.headlineMetrics, isPro: false))
        XCTAssertTrue(policy.allows(.headlineMetrics, isPro: true))
    }

    func testChangingOnlyThePolicyMovesAFeatureToEveryone() {
        let proPolicy = FeatureAccessPolicy(audiences: [.headlineMetrics: .pro])
        let freePolicy = FeatureAccessPolicy(audiences: [.headlineMetrics: .everyone])
        XCTAssertFalse(proPolicy.allows(.headlineMetrics, isPro: false))
        XCTAssertTrue(freePolicy.allows(.headlineMetrics, isPro: false))
        // A feature without an explicit row (e.g. when an implementation is
        // added before its policy row) fails open rather than becoming paid.
        XCTAssertTrue(FeatureAccessPolicy(audiences: [:]).allows(.headlineMetrics, isPro: false))
    }

    @MainActor
    func testAppModelAllowsLegacyFeaturesWithNoEntitlement() throws {
        let directory = try TestSupport.makeTemporaryDirectory(prefix: "PLFeatureAccess")
        defer { try? FileManager.default.removeItem(at: directory) }
        let suite = "FeatureAccessPolicyTests-\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let manager = try DatabaseManager(url: directory.appendingPathComponent("ledger.sqlite"))
        let model = AppModel(manager: manager,
                             preferencesDefaults: UserDefaults(suiteName: suite)!,
                             proStore: ProStore(entitlementOverride: false))
        for feature in LedgerFeature.allCases {
            XCTAssertTrue(model.canUse(feature), feature.rawValue)
        }
    }
}
