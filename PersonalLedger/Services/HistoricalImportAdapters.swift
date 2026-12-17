import Foundation

/// Extension seam for dedicated legacy-app import adapters.
///
/// No export format is implemented here by guesswork: the frozen PRD requires
/// real, user-provided export samples before field rules can be verified.
/// Until then, these sources go through the generic CSV/XLSX mapping pipeline
/// and the UI explicitly marks the dedicated adapters as unverified.
enum HistoricalAdapterReadiness: Equatable {
    case awaitingRealExportSamples
    case verifiedAgainstRealExport
}

struct SuiShouJiAdapter {
    static let sourceName = "随手记"
    static let readiness: HistoricalAdapterReadiness = .awaitingRealExportSamples
    static let verificationNote = "尚未获取随手记真实导出样本，不推断其字段格式。"
}

struct SharkAccountingAdapter {
    static let sourceName = "鲨鱼记账"
    static let readiness: HistoricalAdapterReadiness = .awaitingRealExportSamples
    static let verificationNote = "尚未获取鲨鱼记账真实导出样本，不推断其字段格式。"
}

enum HistoricalImportAdapters {
    static let reservedSourceNames = [
        SuiShouJiAdapter.sourceName, SharkAccountingAdapter.sourceName
    ]

    static var requiresRealSamples: Bool {
        SuiShouJiAdapter.readiness == .awaitingRealExportSamples ||
            SharkAccountingAdapter.readiness == .awaitingRealExportSamples
    }
}
