import Foundation

/// Stable identifiers for feature-level access decisions.
///
/// StoreKit decides whether the person currently has the optional Pro
/// entitlement. This file decides which audience may use a feature. Business
/// code should ask `AppModel.canUse(_:)` rather than inspecting `ProStore`.
///
/// P1 decision: every previously gated feature is available to everyone.
/// A future feature is added here only after its product decision, development,
/// testing and release-quality acceptance are complete. Do not list unfinished
/// or hypothetical features here.
enum LedgerFeature: String, CaseIterable, Hashable, Sendable {
    case headlineMetrics
    case categoryPhotoIcon
    case automaticBackup
    case scopedBackup
    case selectiveMerge
}

/// Who may use a shipped feature in this build. This is independent of whether
/// an individual has purchased Pro; StoreKit supplies only the entitlement.
enum FeatureAudience: String, Hashable, Sendable {
    case everyone
    case pro
}

/// The single, versioned feature-access table.
///
/// To move a shipped feature from Pro to everyone (or the reverse after an
/// approved pre-release product decision), change only this table and its
/// tests. Per-user early access is intentionally not represented: it would
/// require a server or stable identity to reproduce after reinstall. This
/// release supports all-Pro access only.
struct FeatureAccessPolicy: Equatable, Sendable {
    let audiences: [LedgerFeature: FeatureAudience]

    func audience(for feature: LedgerFeature) -> FeatureAudience {
        // A missing rule fails open so a free feature can never become
        // accidentally locked. Tests assert every shipped case has an explicit
        // row in `current`.
        audiences[feature] ?? .everyone
    }

    /// `isPro` is read only for `.pro` rows. A `.everyone` feature therefore
    /// stays available regardless of StoreKit state, refunds or lack of network.
    func allows(_ feature: LedgerFeature, isPro: @autoclosure () -> Bool) -> Bool {
        switch audience(for: feature) {
        case .everyone:
            return true
        case .pro:
            return isPro()
        }
    }

    /// P1: all five legacy gates are free. There is currently no approved
    /// Pro-only entitlement, so no row is `.pro`.
    static let current = FeatureAccessPolicy(audiences: [
        .headlineMetrics: .everyone,
        .categoryPhotoIcon: .everyone,
        .automaticBackup: .everyone,
        .scopedBackup: .everyone,
        .selectiveMerge: .everyone
    ])
}

@MainActor
extension AppModel {
    /// The single UI-facing feature check. It combines the local StoreKit
    /// entitlement (through `ProStore`) with the central feature-access table.
    func canUse(_ feature: LedgerFeature) -> Bool {
        FeatureAccessPolicy.current.allows(feature, isPro: pro.isPro)
    }
}
