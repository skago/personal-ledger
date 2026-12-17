import Foundation

/// User-selectable metrics shown at the top of 我的. The persisted value is a
/// tiny JSON array of raw values in display order; at most four unique entries
/// are kept. Unknown future values are ignored instead of breaking the page.
enum ManageMetric: String, CaseIterable, Codable, Identifiable, Hashable {
    case transactions
    case categories
    case tags
    case merchants
    case income
    case expense
    case net

    var id: String { rawValue }

    var title: String {
        switch self {
        case .transactions: L10n.localized("账单笔数")
        case .categories: L10n.localized("分类数量")
        case .tags: L10n.localized("标签数量")
        case .merchants: L10n.localized("常用商户")
        case .income: L10n.localized("收入总额")
        case .expense: L10n.localized("支出总额")
        case .net: L10n.localized("收支结余")
        }
    }

    var icon: String {
        switch self {
        case .transactions: "list.bullet.rectangle"
        case .categories: "square.grid.2x2"
        case .tags: "tag"
        case .merchants: "storefront"
        case .income: "arrow.down.left.circle"
        case .expense: "arrow.up.right.circle"
        case .net: "equal.circle"
        }
    }

    static let defaultSelection: [ManageMetric] = [.transactions, .categories, .tags, .merchants]
    static let maximumSelectionCount = 4

    static func decode(_ raw: String?) -> [ManageMetric] {
        guard let raw else { return defaultSelection }
        guard let data = raw.data(using: .utf8),
              let values = try? JSONDecoder().decode([String].self, from: data) else {
            return defaultSelection
        }
        var seen = Set<ManageMetric>()
        let metrics = values.compactMap(ManageMetric.init(rawValue:)).filter { seen.insert($0).inserted }
        return Array(metrics.prefix(maximumSelectionCount))
    }

    static func encode(_ metrics: [ManageMetric]) -> String {
        var seen = Set<ManageMetric>()
        let values = metrics.filter { seen.insert($0).inserted }
            .prefix(maximumSelectionCount)
            .map(\.rawValue)
        guard let data = try? JSONEncoder().encode(Array(values)),
              let string = String(data: data, encoding: .utf8) else { return "[]" }
        return string
    }
}
