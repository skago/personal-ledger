import SwiftUI
import Charts

struct AnalyticsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(AppRouter.self) private var router

    @State private var range = TimeRangeSelection(kind: .month, anchor: .today())
    @State private var allDataStart: DateOnly?
    @State private var allDataEnd: DateOnly?
    /// The result list below the trend (summary / details / categories) uses
    /// this snapshot. It is narrowed to a tapped trend bucket when selected.
    @State private var snapshot = AnalyticsSnapshot.empty
    /// The whole-range result used exclusively to draw the trend chart.
    @State private var baseSnapshot = AnalyticsSnapshot.empty
    @State private var details: [TransactionDetails] = []
    @State private var overviewExpanded = false
    @State private var showAllDetails = false
    @State private var loading = true
    @State private var detailsLoading = true
    @State private var loadError: String?

    @State private var trendGranularity: TrendBucketGranularity = .week
    @State private var allCategories: [CategoryRecord] = []
    @State private var selectedBucket: TrendBucket?
    @State private var detailSort: SearchSort = .dateDesc

    @State private var categoryScope: TransactionType?
    @State private var categoryLevel: CategoryDisplayLevel = .primary
    @State private var categoryChartStyle: CategoryChartStyle = .pie
    @State private var trendShowsFullRange = false
    @State private var trendScrollPosition = 0
    @State private var trendPopoverSize = CGSize(width: 156, height: 68)
    @State private var trendPopoverExpanded = false
    @State private var scrubIndex: Int?
    @State private var isScrubbing = false
    @State private var suppressNextChartTap = false
    @State private var lastHapticBucketIndex: Int?
    @State private var plotGeometryBox = TrendPlotGeometryBox()
    @State private var reopenCategoryStatsOnReturn = false
    @State private var pieRotationOffsetDegrees = 0.0
    @State private var pieDragLastAngleRadians: Double?
    @State private var chartOptions = false
    @State private var visibleDirection: TransactionType?
    @State private var magnified = false
    @State private var weekdayTotals: [Int64]?
    @State private var weekdayError = false
    @State private var previewCategory: AnalyticsCategoryStat?
    @State private var showCategoryStats = false
    @State private var pendingDelete: TransactionDetails?
    @State private var loadedBaseKey: BaseKey?
    @State private var loadedSnapshotKey: SnapshotKey?
    @State private var loadedDetailKey: DetailKey?

    private struct RefreshKey: Hashable {
        let needsDetails: Bool
        let range: TimeRangeSelection
        let granularity: TrendBucketGranularity
        let focusedCategoryId: String?
        let bucketStart: String?
        let bucketEnd: String?
        let sort: SearchSort
        let version: Int
    }

    private struct BaseKey: Equatable {
        let range: TimeRangeSelection
        let granularity: TrendBucketGranularity
        let version: Int
    }


    private struct SnapshotKey: Equatable {
        let period: AnalyticsPeriod
        let granularity: TrendBucketGranularity
        let version: Int
    }

    private struct DetailKey: Equatable {
        let period: AnalyticsPeriod
        let typeFilter: TransactionType?
        let categoryIds: Set<String>
        let sort: SearchSort
        let version: Int
    }

    private var activeDetailCategoryId: String? { nil }
    private var activeTrendBuckets: [TrendBucket] {
        return baseSnapshot.trend
    }

    private var basePeriod: AnalyticsPeriod {
        range.period(allStart: allDataStart, allEnd: allDataEnd)
    }

    private var activePeriod: AnalyticsPeriod {
        if let bucket = selectedBucket,
           let start = DateOnly(string: bucket.startDate),
           let end = DateOnly(string: bucket.endDate) {
            return AnalyticsPeriod.make(kind: .custom, anchor: start, customStart: start, customEnd: end)
        }
        return basePeriod
    }

    private var categoryStats: [AnalyticsCategoryStat] {
        snapshot.categoryStats(scope: categoryScope, level: categoryLevel)
    }

    private var categoryTotalForChart: Int64 {
        switch categoryScope {
        case .none: snapshot.incomeMinor + snapshot.expenseMinor
        case .expense?: snapshot.expenseMinor
        case .income?: snapshot.incomeMinor
        }
    }

    private static let analyticsAllowedKinds: [StatisticsPeriodKind] = [
        .all, .year, .quarter, .month, .week, .custom
    ]

    var body: some View {
        Group {
            if let loadError, snapshot == .empty && baseSnapshot == .empty && !loading {
                ErrorStateView(message: loadError) { Task { await load() } }
            } else {
                analyticsContent
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $chartOptions) { chartPanel }
        .sheet(item: $previewCategory) { stat in
            categoryDetail(stat)
        }
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showCategoryStats) { categoryStatsSheet }
        .background(Color.ledgerCanvas)
        .task(id: refreshKey) { await load() }
        .onChange(of: range) { _, _ in
            overviewExpanded = false
            trendShowsFullRange = false
            resetTrendScroll()
            clearTrendSelection()
        }
        .onChange(of: trendGranularity) { _, _ in
            trendShowsFullRange = false
            resetTrendScroll()
            clearTrendSelection()
        }
        .onChange(of: trendScrollPosition) { _, _ in
            if scrubIndex != nil || isScrubbing {
                cancelScrub()
            }
        }
        .onChange(of: router.analyticsPath) { _, path in
            if path.isEmpty, reopenCategoryStatsOnReturn {
                reopenCategoryStatsOnReturn = false
                showCategoryStats = true
            }
        }
        .alert("删除这笔账单？", isPresented: Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        ), presenting: pendingDelete) { detail in
            Button("取消", role: .cancel) { pendingDelete = nil }
            Button("删除", role: .destructive) { deleteBill(detail) }
        } message: { _ in
            Text("删除后将从收支记录及相关统计中移除。")
        }
    }

    private var refreshKey: RefreshKey {
        RefreshKey(needsDetails: needsDetails, range: range, granularity: trendGranularity,
                   focusedCategoryId: activeDetailCategoryId,
                   bucketStart: selectedBucket?.startDate, bucketEnd: selectedBucket?.endDate,
                   sort: detailSort, version: app.dataVersion)
    }

    private var analyticsContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    TimeRangeBar(
                    selection: $range,
                    allStart: allDataStart,
                    allEnd: allDataEnd,
                    allowedKinds: Self.analyticsAllowedKinds,
                    quickVisibleLimit: 3,
                    titleIdentifier: "analytics.periodTitle",
                    previousIdentifier: "analytics.previous",
                    nextIdentifier: "analytics.next", presentation: .title
                    )
                    Spacer()
                    Button { chartOptions.toggle() } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.title3).frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }.accessibilityLabel("筛选").accessibilityIdentifier("analytics.options")
                    Button { openSearch(activePeriod.searchFilter(type: nil)) } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.title3).frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }.accessibilityLabel("搜索账单").accessibilityIdentifier("analytics.search")
                }.buttonStyle(.plain)
                if !dynamicTypeSize.isAccessibilitySize {
                    HStack(spacing: 12) {
                        chartTotal(.expense, snapshot.expenseMinor)
                        Divider()
                        chartTotal(.income, snapshot.incomeMinor)
                    }.fixedSize(horizontal: false, vertical: true)
                } else {
                    SummaryHeader(
                        incomeMinor: snapshot.incomeMinor,
                        expenseMinor: snapshot.expenseMinor,
                        netMinor: snapshot.netMinor,
                        onIncome: { openSearch(activePeriod.searchFilter(type: .income)) },
                        onExpense: { openSearch(activePeriod.searchFilter(type: .expense)) },
                        onNet: { openSearch(activePeriod.searchFilter(type: nil)) }
                    )
                }
                if !snapshot.unconverted.isEmpty {
                    UnconvertedCurrencySummary(buckets: snapshot.unconverted)
                }
                trendSection
                Divider()
                categoryPreview
                if isOverview {
                    overviewToggle
                }
                if needsDetails {
                    detailsSection
                        .ledgerEditorialCard(cornerRadius: 16, padding: 12)
                }
                Text("全部统计与明细均由本地账单实时计算；净额 = 收入 − 支出，不代表账户资产余额。")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.bottom, 8)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 20)
            .background {
                if selectedBucket != nil {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if !isScrubbing && !suppressNextChartTap {
                                clearTrendSelection()
                            }
                        }
                        .accessibilityHidden(true)
                }
            }
        }
        .refreshable {
            loadedBaseKey = nil
            loadedSnapshotKey = nil
            loadedDetailKey = nil
            await load()
        }
        .scrollDismissesKeyboard(.interactively)
    }


    private var selectedIndex: Int? {
        guard let bucket = selectedBucket else { return nil }
        return activeTrendBuckets.firstIndex { $0.startDate == bucket.startDate && $0.endDate == bucket.endDate }
    }

    private var displayedIndex: Int? {
        if let scrubIndex, activeTrendBuckets.indices.contains(scrubIndex) {
            return scrubIndex
        }
        return selectedIndex
    }

    private struct TrendPopoverItem: Identifiable {
        let id: String
        let title: String
        let color: Color
        let amountMinor: Int64
        let isDimmed: Bool
        let accessibilityId: String
    }

    private var trendPopoverMaxInlineRows: Int {
        dynamicTypeSize.isAccessibilitySize ? 2 : 4
    }

    private func periodTitle(for bucket: TrendBucket) -> String {
        if let start = DateOnly(string: bucket.startDate),
           let end = DateOnly(string: bucket.endDate) {
            return AnalyticsPeriod.make(kind: .custom, anchor: start, customStart: start, customEnd: end).title
        }
        return bucket.label
    }

    private func trendPopoverItems(for index: Int) -> [TrendPopoverItem] {
        let buckets = activeTrendBuckets
        guard buckets.indices.contains(index) else { return [] }
        let bucket = buckets[index]
            var rows: [TrendPopoverItem] = []
            if visibleDirection != .income {
                rows.append(TrendPopoverItem(
                    id: "overview.expense",
                    title: TransactionType.expense.title,
                    color: .orange,
                    amountMinor: bucket.expenseMinor,
                    isDimmed: false,
                    accessibilityId: "analytics.selection.expense"
                ))
            }
            if visibleDirection != .expense {
                rows.append(TrendPopoverItem(
                    id: "overview.income",
                    title: TransactionType.income.title,
                    color: .ledgerIncome,
                    amountMinor: bucket.incomeMinor,
                    isDimmed: false,
                    accessibilityId: "analytics.selection.income"
                ))
            }
            return rows
    }

    private func selectBucket(_ bucket: TrendBucket) {
        clearCategoryChartSelection()
        scrubIndex = nil
        isScrubbing = false
        lastHapticBucketIndex = nil
        if selectedBucket?.startDate == bucket.startDate && selectedBucket?.endDate == bucket.endDate {
            selectedBucket = nil
            trendPopoverExpanded = false
        } else {
            selectedBucket = bucket
            trendPopoverExpanded = false
        }
    }

    private func handleChartTap(at index: Int, in buckets: [TrendBucket]) {
        guard buckets.indices.contains(index) else { return }
        if suppressNextChartTap {
            suppressNextChartTap = false
            return
        }
        selectBucket(buckets[index])
    }

    private func updateScrub(to index: Int, in buckets: [TrendBucket]) {
        guard buckets.indices.contains(index) else { return }
        if !isScrubbing {
            isScrubbing = true
            lastHapticBucketIndex = index
            scrubIndex = index
            return
        }
        if scrubIndex != index {
            scrubIndex = index
            triggerBucketChangeHaptic(for: index)
        }
    }

    private func commitScrub(in buckets: [TrendBucket]) {
        let targetIndex = scrubIndex
        isScrubbing = false
        scrubIndex = nil
        lastHapticBucketIndex = nil
        suppressNextChartTap = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            suppressNextChartTap = false
        }
        if let targetIndex, buckets.indices.contains(targetIndex) {
            clearCategoryChartSelection()
            selectedBucket = buckets[targetIndex]
            trendPopoverExpanded = false
        }
    }

    private func cancelScrub() {
        isScrubbing = false
        scrubIndex = nil
        lastHapticBucketIndex = nil
    }

    private func triggerBucketChangeHaptic(for index: Int) {
        guard lastHapticBucketIndex != index else { return }
        lastHapticBucketIndex = index
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred(intensity: 0.7)
    }

    private func clearTrendSelection() {
        cancelScrub()
        selectedBucket = nil
        trendPopoverExpanded = false
        clearCategoryChartSelection()
    }

    private func clearCategoryChartSelection() {
        pieRotationOffsetDegrees = 0
        pieDragLastAngleRadians = nil
    }

    private func openSearch(_ filter: SearchFilter) {
        router.analyticsPath.append(.search(filter))
    }

    private func deleteBill(_ detail: TransactionDetails) {
        pendingDelete = nil
        do {
            try app.transactions.delete(id: detail.transaction.id)
            app.dataDidChange()
            app.showSuccessToast("已删除账单", once: .deletedTransaction)
        } catch {
            app.showToast("删除失败：\(error.localizedDescription)", style: .failure)
        }
    }

    // MARK: - Trend

    private var trendSection: some View {
        let bucketCount = activeTrendBuckets.count
        let lines = trendLines
        let amounts = lines.flatMap(\.values)
        let peak = amounts.max() ?? 0
        let lowLimit = TrendScale.lowLimit(amounts)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(visibleDirection?.title ?? L10n.localized("收支趋势"))
                    .font(.headline)
                Spacer(minLength: 4)
                if selectedBucket != nil {
                    Button {
                        clearTrendSelection()
                    } label: {
                        Text("清除")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.localized("清除选中时间段"))
                    .accessibilityIdentifier("analytics.trend.clearSelection")
                }
                if lowLimit != nil {
                    Button(magnified ? "恢复完整范围" : "放大低值") { magnified.toggle() }
                        .font(.subheadline.weight(.medium))
                        .contentShape(Rectangle())
                        .accessibilityIdentifier("analytics.zoom")
                }
            }
            .frame(minHeight: 34)
            if loading && loadedBaseKey == nil {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("正在计算收支统计…")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 24)
            } else if baseSnapshot.transactionCount == 0 {
                Text("当前时间范围没有可展示的趋势数据。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 14)
            } else {
                if magnified, let limit = lowLimit {
                    trendPlot(lines, peak: peak, limit: nil, miniature: true)
                    Text("↑ " + Money.plain(peak) + " · " + L10n.localized("放大低值") + " 0 – " + Money.plain(limit))
                        .font(.footnote.weight(.medium)).monospacedDigit()
                    trendPlot(lines, peak: peak, limit: limit, miniature: false)
                } else {
                    trendPlot(lines, peak: peak, limit: nil, miniature: false)
                }
                if bucketCount > 7 {
                    HStack(spacing: 8) {
                        Text(L10n.localized("共 \(bucketCount) 个区间"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 4)
                        Button(trendShowsFullRange ? "收起全部" : "查看全部") {
                            trendShowsFullRange.toggle()
                            resetTrendScroll()
                        }
                        .font(.caption.weight(.semibold))
                        .contentShape(Rectangle())
                        .accessibilityIdentifier("analytics.trend.showAll")
                    }
                }
                if let index = displayedIndex, activeTrendBuckets.indices.contains(index) {
                    let allItems = trendPopoverItems(for: index)
                    if allItems.count > trendPopoverMaxInlineRows {
                        trendOverflowSeriesControl(allItems: allItems)
                    } else if trendShowsFullRange {
                        Text("已显示全部区间；点按数据点筛选下方明细。")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    } else {
                        let unit = trendGranularity.title.hasPrefix("按")
                            ? String(trendGranularity.title.dropFirst())
                            : trendGranularity.title
                        Text(L10n.localized("按\(unit)展示，每周从周一开始；左右滑动查看更早/更晚区间，点按数据点筛选下方明细。"))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                } else if trendShowsFullRange {
                    Text("已显示全部区间；点按数据点筛选下方明细。")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                } else {
                    let unit = trendGranularity.title.hasPrefix("按")
                        ? String(trendGranularity.title.dropFirst())
                        : trendGranularity.title
                    Text(L10n.localized("按\(unit)展示，每周从周一开始；左右滑动查看更早/更晚区间，点按数据点筛选下方明细。"))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    private func chartTotal(_ type: TransactionType, _ amount: Int64) -> some View {
        Button { openSearch(activePeriod.searchFilter(type: type)) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(type.title).font(.subheadline).foregroundStyle(.primary)
                Text(Money.plain(amount)).font(.title.bold()).monospacedDigit()
                    .foregroundStyle(Color.accentColor).lineLimit(1).minimumScaleFactor(0.52)
            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityIdentifier("analytics.total.\(type.rawValue)")
    }

    private var chartPanel: some View {
        NavigationStack {
            Form {
                Picker("收支类型", selection: $visibleDirection) {
                    Text("全部").tag(nil as TransactionType?)
                    Text("收入").tag(TransactionType.income as TransactionType?)
                    Text("支出").tag(TransactionType.expense as TransactionType?)
                }
                Picker("时间范围", selection: $trendGranularity) {
                    ForEach(TrendBucketGranularity.allCases) { item in Text(item.title).tag(item) }
                }
            }
            .navigationTitle("图表设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("完成") { chartOptions = false }.accessibilityIdentifier("analytics.options.done") }
            .onChange(of: trendGranularity) { _, _ in clearTrendSelection(); resetTrendScroll() }
        }
    }

    private struct TrendLine: Identifiable {
        let id: String
        let color: Color
        let values: [Int64]
        let income: Bool
    }

    private var trendLines: [TrendLine] {
        var lines: [TrendLine] = []
        if visibleDirection != .expense {
            lines.append(TrendLine(id: L10n.localized("收入"), color: .ledgerIncome,
                                   values: baseSnapshot.trend.map(\.incomeMinor), income: true))
        }
        if visibleDirection != .income {
            lines.append(TrendLine(id: L10n.localized("支出"), color: .orange,
                                   values: baseSnapshot.trend.map(\.expenseMinor), income: false))
        }
        return lines
    }

    private static let trendFocusSurface = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.094, green: 0.294, blue: 0.224, alpha: 0.97)
            : UIColor(red: 0.067, green: 0.247, blue: 0.188, alpha: 0.96)
    })

    private static let trendFocusBand = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.35, green: 0.78, blue: 0.58, alpha: 0.16)
            : UIColor(red: 0.42, green: 0.80, blue: 0.62, alpha: 0.16)
    })

    private static let trendFocusRule = Color.ledgerSage.opacity(0.68)

    private func xAxisTickIndices(count: Int, visibleCount: Int, focused: Int?) -> [Int] {
        guard count > 0 else { return [] }
        if count == 1 { return [0] }
        let isA11y = dynamicTypeSize.isAccessibilitySize
        let strideStep: Int
        if isA11y {
            strideStep = max(2, Int((Double(visibleCount) / 2.2).rounded(.up)))
        } else {
            strideStep = visibleCount <= 5 ? 1 : max(1, Int((Double(visibleCount) / 4.5).rounded(.up)))
        }
        var ticks = Array(stride(from: 0, to: count, by: strideStep))
        if let last = ticks.last, last != count - 1, (count - 1) - last >= max(1, strideStep - 1) {
            ticks.append(count - 1)
        }
        if let focused, focused >= 0, focused < count {
            if isA11y || visibleCount > 5 {
                let minGap = isA11y ? max(1, strideStep - 1) : (visibleCount <= 7 ? 1 : max(1, strideStep / 2))
                ticks.removeAll { $0 != focused && abs($0 - focused) <= minGap }
            }
            if !ticks.contains(focused) {
                ticks.append(focused)
                ticks.sort()
            }
        }
        return ticks
    }

    private func trendPlot(_ lines: [TrendLine], peak: Int64, limit: Int64?, miniature: Bool) -> some View {
        let buckets = activeTrendBuckets
        let typeLabel = L10n.localized("类型")
        let focus: String? = nil
        let selected = miniature ? nil : displayedIndex
        let isFocused = selected != nil
        let visibleCount = trendVisibleCount
        let isScrollable = !miniature && buckets.count > visibleCount
        let visibleRange = trendVisibleRange
        let xAxisTicks = xAxisTickIndices(count: buckets.count, visibleCount: visibleCount, focused: selected)
        let bandWidth: CGFloat = visibleCount <= 7 ? 26 : max(10, 176 / CGFloat(visibleCount))
        let minorUnitScale = pow(10, Double(
            CurrencyCatalog.fractionDigits(for: CurrencyDisplay.baseCurrency)
        ))
        let scrubMode: TrendChartScrubMode = {
            guard !miniature && buckets.count > 1 else { return .disabled }
            return isScrollable ? .holdDrag : .directPan
        }()
        return Chart {
            if let selected, buckets.indices.contains(selected) {
                RuleMark(x: .value(L10n.localized("时间"), selected))
                    .foregroundStyle(Self.trendFocusBand)
                    .lineStyle(StrokeStyle(lineWidth: bandWidth, lineCap: .butt))
                RuleMark(x: .value(L10n.localized("时间"), selected))
                    .foregroundStyle(Self.trendFocusRule)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
            ForEach(lines) { line in
                let dimmed = focus != nil && focus != line.id
                let stroke = StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round,
                                         dash: line.income ? [5, 4] : [])
                let lineOpacity: Double = dimmed ? 0.18 : (isFocused ? 0.72 : 1)
                let pointOpacity: Double = dimmed ? 0.18 : (isFocused ? 0.60 : 1)
                let lineColor = isFocused && !dimmed ? line.color.opacity(0.88) : line.color
                ForEach(Array(buckets.indices), id: \.self) { index in
                    let minor = line.values.indices.contains(index) ? line.values[index] : 0
                    let amount = Double(minor) / minorUnitScale
                    LineMark(
                        x: .value(L10n.localized("时间"), index),
                        y: .value(L10n.localized("金额"), amount),
                        series: .value(typeLabel, line.id)
                    )
                    .foregroundStyle(by: .value(typeLabel, line.id))
                    .lineStyle(stroke)
                    .interpolationMethod(.monotone)
                    .opacity(lineOpacity)
                    if selected != index {
                        PointMark(
                            x: .value(L10n.localized("时间"), index),
                            y: .value(L10n.localized("金额"), amount)
                        )
                        .foregroundStyle(lineColor)
                        .symbolSize(miniature ? 0 : 15)
                        .opacity(pointOpacity)
                    }
                }
            }
            if let selected, buckets.indices.contains(selected) {
                ForEach(lines) { line in
                    if line.values.indices.contains(selected) {
                        let dimmed = focus != nil && focus != line.id
                        let amount = Double(line.values[selected]) / minorUnitScale
                        PointMark(
                            x: .value(L10n.localized("时间"), selected),
                            y: .value(L10n.localized("金额"), amount)
                        )
                        .foregroundStyle(line.color)
                        .symbol {
                            ZStack {
                                Circle()
                                    .fill(line.color.opacity(dimmed ? 0.12 : 0.24))
                                    .frame(width: 22, height: 22)
                                Circle()
                                    .fill(Color.white)
                                    .frame(width: 13, height: 13)
                                    .shadow(color: Color.black.opacity(0.12), radius: 1.5, y: 0.5)
                                Circle()
                                    .fill(line.color)
                                    .frame(width: 8.5, height: 8.5)
                            }
                        }
                        .opacity(dimmed ? 0.32 : 1)
                    }
                }
            }
        }
        .chartForegroundStyleScale(domain: lines.map(\.id), range: lines.map(\.color))
        .chartLegend(!miniature ? .visible : .hidden)
        .chartYScale(domain: 0...max(1 / minorUnitScale, Double(limit ?? peak) / minorUnitScale * (limit == nil ? 1.08 : 1)))
        .chartPlotStyle { plot in
            plot.clipped()
        }
        .chartXAxis {
            AxisMarks(values: xAxisTicks) { value in
                AxisTick()
                    .foregroundStyle(Color.secondary.opacity(0.35))
                if let index = value.as(Int.self), buckets.indices.contains(index) {
                    let axisSelected = selected == index
                    let labelAnchor: UnitPoint = index == 0 && buckets.count > 1
                        ? .topLeading
                        : (index == buckets.count - 1 && buckets.count > 1 ? .topTrailing : .top)
                    AxisValueLabel(anchor: labelAnchor) {
                        Text(buckets[index].label)
                            .font(.caption2.weight(axisSelected ? .semibold : .regular))
                            .foregroundStyle(axisSelected ? Color.white : Color.secondary)
                            .padding(.horizontal, axisSelected ? 6 : 2)
                            .padding(.vertical, 2)
                            .background {
                                Capsule()
                                    .fill(axisSelected ? Self.trendFocusSurface : Color.clear)
                            }
                            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine().foregroundStyle(Color.secondary.opacity(0.12))
                AxisValueLabel {
                    if let amount = value.as(Double.self) {
                        let minor = Int64(exactly: (amount * minorUnitScale).rounded()) ?? Int64.max
                        Text(amount == 0 ? "0" : Money.plain(minor))
                            .font(.caption2)
                    }
                }
            }
        }
        // Swift Charts' scrollable categorical axis can assert during geometry
        // updates (especially when the bucket count is one). Use the stable
        // numeric index for x and only enable scrolling when there is actually
        // more than one screenful of buckets to reveal.
        .chartScrollableAxes(isScrollable ? .horizontal : Axis.Set())
        .chartXVisibleDomain(length: miniature ? max(1, buckets.count) : visibleCount)
        .chartScrollPosition(x: miniature ? .constant(0) : $trendScrollPosition)
        // Do not put a tap-catching Rectangle in chartOverlay: since iOS 18
        // such an overlay takes the horizontal drag away from Swift Charts'
        // own scroll view. Keep chartGesture limited to SpatialTapGesture so
        // native horizontal scrolling on long charts stays untouched; direct
        // horizontal pan (short charts) and hold-to-scrub (long charts) run
        // through dedicated UIKit gesture recognizers.
        .chartGesture { proxy in
            SpatialTapGesture().onEnded { value in
                guard !buckets.isEmpty else { return }
                if buckets.count == 1 {
                    handleChartTap(at: 0, in: buckets)
                } else if let raw: Double = proxy.value(atX: value.location.x), raw.isFinite {
                    let index = min(max(Int(raw.rounded()), 0), buckets.count - 1)
                    handleChartTap(at: index, in: buckets)
                }
            }
        }
        .modifier(TrendChartScrubModifier(
            mode: scrubMode,
            onChanged: { x in
                if let index = plotGeometryBox.nearestIndex(atX: x, count: buckets.count) {
                    updateScrub(to: index, in: buckets)
                }
            },
            onEnded: { x in
                if let x, let index = plotGeometryBox.nearestIndex(atX: x, count: buckets.count) {
                    updateScrub(to: index, in: buckets)
                }
                commitScrub(in: buckets)
            },
            onCancelled: {
                cancelScrub()
            }
        ))
        .frame(height: miniature ? 94 : 192)
        .allowsHitTesting(!miniature)
        .accessibilityHidden(miniature)
        .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("收支趋势折线图，\(trendGranularity.title)，共 \(buckets.count) 个时间段。收入合计 \(Money.plain(baseSnapshot.incomeMinor))，支出合计 \(Money.plain(baseSnapshot.expenseMinor, type: .expense))。"))
        .accessibilityHint("点按数据点筛选下方明细；图表可左右滑动。")
        .accessibilityValue(Text(verbatim: selected == nil
            ? "\(visibleRange.lowerBound + 1)–\(visibleRange.upperBound + 1) / \(buckets.count)"
            : (selected.flatMap { buckets.indices.contains($0) ? periodTitle(for: buckets[$0]) : nil } ?? activePeriod.title)))
        .modifier(TrendClearAccessibilityAction(isActive: !miniature && selectedBucket != nil) {
            clearTrendSelection()
        })
        .accessibilityIdentifier(miniature ? "analytics.trend.preview" : "analytics.trend.chart")
        .chartOverlay { proxy in
            if !miniature {
                GeometryReader { geo in
                    let _ = updatePlotGeometry(proxy: proxy, geo: geo, count: buckets.count)
                    if let selected, buckets.indices.contains(selected) {
                        trendPopoverContent(
                            proxy: proxy,
                            geo: geo,
                            lines: lines,
                            buckets: buckets,
                            index: selected,
                            minorUnitScale: minorUnitScale
                        )
                    }
                }
                .allowsHitTesting(false)
            }
        }
        .background {
            if !miniature {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isFocused ? Color.ledgerCard : Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(isFocused ? Color.ledgerBorder : Color.clear, lineWidth: 0.75)
                    )
                    .shadow(
                        color: isFocused ? Color.black.opacity(colorScheme == .dark ? 0.28 : 0.06) : .clear,
                        radius: 10, x: 0, y: 4
                    )
                    .padding(.horizontal, -8)
                    .padding(.vertical, -6)
            }
        }
        .animation(reduceMotion || isScrubbing ? nil : .easeInOut(duration: 0.2), value: selected)
    }

    private func updatePlotGeometry(proxy: ChartProxy, geo: GeometryProxy, count: Int) {
        guard let plotAnchor = proxy.plotFrame, count > 0 else {
            plotGeometryBox.reset()
            return
        }
        let plotRect = geo[plotAnchor]
        var positions: [(Int, CGFloat)] = []
        positions.reserveCapacity(min(count, 32))
        for index in 0..<count {
            if let relX = proxy.position(forX: index),
               relX.isFinite,
               relX >= -24,
               relX <= plotRect.width + 24 {
                positions.append((index, plotRect.minX + relX))
            }
        }
        plotGeometryBox.update(plotRect: plotRect, bucketXs: positions)
    }

    @ViewBuilder
    private func trendPopoverContent(proxy: ChartProxy,
                                     geo: GeometryProxy,
                                     lines: [TrendLine],
                                     buckets: [TrendBucket],
                                     index: Int,
                                     minorUnitScale: Double) -> some View {
        let items = trendPopoverItems(for: index)
        if !items.isEmpty, let plotAnchor = proxy.plotFrame {
            let plotRect = geo[plotAnchor]
            if let relX = proxy.position(forX: index),
               relX.isFinite,
               relX >= -4,
               relX <= plotRect.width + 4 {
                let anchorX = plotRect.minX + relX
                let pointYs: [CGFloat] = lines.compactMap { line in
                    guard line.values.indices.contains(index) else { return nil }
                    let val = Double(line.values[index]) / minorUnitScale
                    guard let relY = proxy.position(forY: val), relY.isFinite else { return nil }
                    return plotRect.minY + relY
                }
                let placement = trendPopoverCenter(
                    anchorX: anchorX,
                    pointYs: pointYs,
                    plotRect: plotRect,
                    containerSize: geo.size,
                    cardSize: trendPopoverSize
                )
                trendPopoverCard(
                    title: periodTitle(for: buckets[index]),
                    items: items,
                    maxWidth: max(132, geo.size.width - 16)
                )
                .onGeometryChange(for: CGSize.self) { $0.size } action: { newSize in
                    if abs(trendPopoverSize.width - newSize.width) > 0.5 ||
                        abs(trendPopoverSize.height - newSize.height) > 0.5 {
                        trendPopoverSize = newSize
                    }
                }
                .position(x: placement.x, y: placement.y)
                .allowsHitTesting(false)
            }
        }
    }

    private func trendPopoverCenter(anchorX: CGFloat,
                                    pointYs: [CGFloat],
                                    plotRect: CGRect,
                                    containerSize: CGSize,
                                    cardSize: CGSize) -> CGPoint {
        let marginX: CGFloat = 6
        let marginTop: CGFloat = 2
        let marginBottom: CGFloat = 4
        let clearance: CGFloat = 20
        let sideClearance: CGFloat = 16

        let cardW = min(max(cardSize.width, 96), max(96, containerSize.width - marginX * 2))
        let cardH = max(cardSize.height, 44)
        let minX = cardW / 2 + marginX
        let maxX = max(minX, containerSize.width - cardW / 2 - marginX)
        let minY = cardH / 2 + marginTop
        let maxY = max(minY, plotRect.maxY - cardH / 2 - marginBottom)

        let clampedCenterX = min(max(anchorX, minX), maxX)
        let topPointY = pointYs.min() ?? plotRect.midY
        let bottomPointY = pointYs.max() ?? plotRect.midY

        // 1. Prefer centered above the highest selected point, lifted neatly
        // into the upper area of the plot so the dashed stem connects clearly.
        let aboveY = topPointY - clearance - cardH / 2
        if aboveY >= minY {
            let preferredTopY = max(minY, plotRect.minY + cardH / 2 + 4)
            let chosenY = min(aboveY, max(preferredTopY, aboveY - 18))
            return CGPoint(x: clampedCenterX, y: min(chosenY, maxY))
        }

        // 2. Near a peak: flip beside the selected column if one side fits cleanly.
        let leftSpace = anchorX - sideClearance - marginX
        let rightSpace = (containerSize.width - marginX) - (anchorX + sideClearance)
        let sideY = min(maxY, max(minY, plotRect.minY + cardH / 2 + 4))
        if max(leftSpace, rightSpace) >= cardW {
            let sideX: CGFloat = rightSpace >= leftSpace
                ? min(maxX, anchorX + sideClearance + cardW / 2)
                : max(minX, anchorX - sideClearance - cardW / 2)
            return CGPoint(x: sideX, y: sideY)
        }

        // 3. Fallback below the lowest selected point if vertical room exists.
        let belowY = bottomPointY + clearance + cardH / 2
        if belowY <= maxY {
            return CGPoint(x: clampedCenterX, y: max(minY, belowY))
        }

        // 4. Last resort (e.g. accessibility text + tall spread): clamp on the
        // roomier side strictly inside chart bounds so the card never clips.
        let fallbackX = rightSpace >= leftSpace ? maxX : minX
        return CGPoint(x: fallbackX, y: sideY)
    }

    private func trendPopoverCard(title: String,
                                  items: [TrendPopoverItem],
                                  maxWidth: CGFloat) -> some View {
        let inlineLimit = trendPopoverMaxInlineRows
        let inlineItems = Array(items.prefix(inlineLimit))
        let remainingCount = max(0, items.count - inlineItems.count)
        return VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color.white.opacity(0.88))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .accessibilityIdentifier("analytics.trend.selection")
            ForEach(inlineItems) { item in
                HStack(spacing: 6) {
                    Circle()
                        .fill(item.color)
                        .frame(width: 7, height: 7)
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.75), lineWidth: 1)
                        )
                        .accessibilityHidden(true)
                    Text(item.title)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(Color.white.opacity(item.isDimmed ? 0.55 : 0.92))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 10)
                    Text(Money.plain(item.amountMinor))
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color.white.opacity(item.isDimmed ? 0.6 : 1))
                        .lineLimit(1)
                        .layoutPriority(1)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(item.accessibilityId)
            }
            if remainingCount > 0 {
                Text(verbatim: L10n.localized("另有 \(remainingCount) 项"))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Color.white.opacity(0.72))
                    .lineLimit(1)
                    .accessibilityIdentifier("analytics.trend.popoverOverflow")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: min(maxWidth, dynamicTypeSize.isAccessibilitySize ? maxWidth : 236),
               alignment: .leading)
        .fixedSize(horizontal: true, vertical: true)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Self.trendFocusSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(colorScheme == .dark ? 0.16 : 0.10), lineWidth: 0.75)
        )
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.36 : 0.18), radius: 8, x: 0, y: 4)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("analytics.trend.popover")
    }

    @ViewBuilder
    private func trendOverflowSeriesControl(allItems: [TrendPopoverItem]) -> some View {
        let inlineLimit = trendPopoverMaxInlineRows
        VStack(alignment: .leading, spacing: 6) {
            Button {
                trendPopoverExpanded.toggle()
            } label: {
                HStack(spacing: 4) {
                    Text(verbatim: trendPopoverExpanded
                         ? L10n.localized("收起列表")
                         : L10n.localized("展开全部 \(allItems.count) 项"))
                    Image(systemName: trendPopoverExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption2.weight(.semibold))
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .frame(minHeight: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("analytics.trend.expandSeries")

            if trendPopoverExpanded {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(allItems.enumerated()), id: \.element.id) { offset, item in
                        HStack(spacing: 8) {
                            Circle()
                                .fill(item.color)
                                .frame(width: 8, height: 8)
                                .accessibilityHidden(true)
                            Text(item.title)
                                .font(.caption)
                                .foregroundStyle(item.isDimmed ? .secondary : .primary)
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            Text(Money.plain(item.amountMinor))
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(item.isDimmed ? .secondary : .primary)
                                .lineLimit(1)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier(offset < inlineLimit
                            ? "analytics.selection.full.\(item.id)"
                            : item.accessibilityId)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.ledgerCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.ledgerBorder, lineWidth: 0.75)
                )
                .accessibilityIdentifier("analytics.trend.expandedSeriesList")
            }
        }
    }

    /// Number of buckets rendered in the visible plot domain. Seven is the
    /// default window; `查看全部` expands it to every bucket in the range.
    private var trendVisibleCount: Int {
        let count = activeTrendBuckets.count
        return trendShowsFullRange ? max(1, count) : min(max(1, count), 7)
    }

    /// Zero-based indices currently inside the scroll viewport. The binding
    /// reports the leading edge, so the last visible index is the lead plus
    /// one window minus one.
    private var trendVisibleRange: ClosedRange<Int> {
        let count = activeTrendBuckets.count
        guard count > 0 else { return 0...0 }
        let visible = min(trendVisibleCount, count)
        let start = min(max(trendScrollPosition, 0), max(0, count - visible))
        let end = min(start + visible - 1, count - 1)
        return start...max(start, end)
    }

    private func resetTrendScroll() {
        trendScrollPosition = 0
        magnified = false
    }

    // MARK: - Trend-linked transaction details

    private var isOverview: Bool {
        selectedBucket == nil
    }

    // Explicit selections always expose the linked bills. The default overview
    // needs only aggregate data, even for an all-time range.
    private var needsDetails: Bool { !isOverview || overviewExpanded }

    private var overviewToggle: some View {
        HStack(spacing: 8) {
            Text(L10n.localized("共 \(snapshot.transactionCount) 笔"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("analytics.details.count")
            Spacer(minLength: 4)
            Button {
                overviewExpanded.toggle()
            } label: {
                HStack {
                    Text(overviewExpanded ? "收起全部" : "查看账单")
                    Image(systemName: overviewExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption)
                }
                .font(.subheadline.weight(.medium))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("analytics.details.toggle")
        }
        .padding(.horizontal, 12)
    }

    private var categoryPreview: some View {
        VStack(alignment: .leading, spacing: 5) {
            Button { showCategoryStats = true } label: {
                HStack {
                    Text("分类统计").font(.headline).foregroundStyle(.primary)
                    if let selectedBucket {
                        Text(verbatim: selectedBucket.label).font(.caption).foregroundStyle(Color.accentColor)
                    }
                    Spacer()
                    Text("全部").font(.subheadline)
                    Image(systemName: "chevron.right").font(.caption)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.accessibilityIdentifier("analytics.categoryStats.open")
                let preferred = visibleDirection ?? .expense
                let scope: TransactionType = preferred == .expense && snapshot.expenseMinor == 0 && visibleDirection == nil ? .income : preferred
                let items = snapshot.categoryStats(scope: scope, level: .primary)
                ForEach(items.prefix(4)) { stat in
                    Button { weekdayTotals = nil; weekdayError = false; previewCategory = stat } label: {
                        compactCategory(stat.breakdown, maximum: items.first?.breakdown.amountMinor ?? 1)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("analytics.preview.\(stat.id)")
                }
        }
    }

    private func compactCategory(_ item: CategoryBreakdown, maximum: Int64) -> some View {
        HStack(spacing: 12) {
            CategoryIcon(category: CategoryRecord(
                id: item.id, name: item.name, type: .expense, parentId: nil,
                icon: item.icon, color: item.color, sortOrder: 0, isActive: true,
                isSystem: false, createdAt: "", updatedAt: "", customIcon: item.customIcon
            ), size: 34)
            VStack(alignment: .leading, spacing: 5) {
                Text(item.displayName)
                ProgressView(value: Double(item.amountMinor), total: Double(max(1, maximum)))
                    .tint(Color.accentColor).accessibilityHidden(true)
            }
            Text(Money.plain(item.amountMinor)).monospacedDigit().layoutPriority(1)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
        }.font(.body.weight(.medium)).frame(minHeight: 52).contentShape(Rectangle())
    }

    private func weekdayBars(_ amounts: [Int64]) -> some View {
        let monday = activePeriod.start.adding(days: -activePeriod.start.weekdayIndexMondayFirst)
        return Chart(amounts.indices, id: \.self) { index in
            let day = DateDisplay.weekday(monday.adding(days: index))
            BarMark(x: .value("日期", day), y: .value("金额", Double(amounts[index])))
                .cornerRadius(4).foregroundStyle(Color.accentColor.gradient)
                .accessibilityLabel(day).accessibilityValue(Money.plain(amounts[index]))
        }
        .chartYAxis(.hidden).frame(height: 140)
        .accessibilityIdentifier("analytics.weekdays")
    }

    private func categoryDetail(_ stat: AnalyticsCategoryStat) -> some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text(Money.plain(stat.breakdown.amountMinor)).font(.title.bold())
                            .foregroundStyle(Color.accentColor)
                        Spacer()
                        Text(Money.percentage(stat.share)).font(.headline)
                    }
                } header: {
                    Text(activePeriod.title)
                }
                Section("按星期汇总") {
                    if let weekdayTotals {
                        weekdayBars(weekdayTotals)
                    } else if weekdayError {
                        Text("加载失败")
                    } else { ProgressView() }
                }
                .task(id: stat.id) {
                    do {
                        let amounts = try await app.analytics.weekdayAmounts(period: activePeriod, root: stat.breakdown.id, type: stat.type)
                        if !Task.isCancelled { weekdayTotals = amounts }
                    } catch { if !Task.isCancelled { weekdayError = true } }
                }
                let children = stat.breakdown.children
                if !children.isEmpty {
                    Section("分类明细") {
                        ForEach(children) { item in
                            Button {
                                previewCategory = nil
                                var filter = activePeriod.searchFilter(type: stat.type)
                                filter.categoryIds = [item.id]
                                openSearch(filter)
                            } label: {
                                compactCategory(item, maximum: stat.breakdown.amountMinor)
                            }.buttonStyle(.plain)
                        }
                    }
                }
                Button("查看相关账单") {
                    previewCategory = nil
                    drill(stat)
                }.accessibilityIdentifier("analytics.related")
            }
            .ledgerGroupedList()
            .navigationTitle(stat.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { previewCategory = nil }
                }
            }
        }
    }

    private var detailsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Text(selectedBucket == nil ? "账单明细" : "所选周期账单明细")
                    .font(.subheadline.weight(.semibold))
                if !isOverview {
                    Text(L10n.localized("共 \(details.count) 笔"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("analytics.details.count")
                }
                Spacer(minLength: 4)
                detailSortMenu
            }
            if detailsLoading && loadedDetailKey == nil {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("正在读取账单…")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 16)
            } else if details.isEmpty {
                Text(selectedBucket == nil ? "当前时间范围没有账单明细。" : "所选时间段没有账单明细。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 12)
            } else {
                let displayedDetails = showAllDetails ? details : Array(details.prefix(40))
                LazyVStack(spacing: 0) {
                    ForEach(displayedDetails) { detail in
                        NavigationLink(value: BillsRoute.edit(detail.transaction.id)) {
                            TransactionRowView(detail: detail)
                                .padding(.vertical, 7)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                router.pushInCurrentTab(.edit(detail.transaction.id))
                            } label: {
                                Label("编辑", systemImage: "pencil")
                            }
                            Button {
                                router.openRepeatEntry(from: detail)
                            } label: {
                                Label("再记一笔", systemImage: "doc.on.doc")
                            }
                            Button(role: .destructive) {
                                pendingDelete = detail
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                        if detail.id != displayedDetails.last?.id {
                            Divider().padding(.leading, 52)
                        }
                    }
                }
                if !showAllDetails && details.count > 40 {
                    Button {
                        showAllDetails = true
                    } label: {
                        Text("\(L10n.localized("查看全部")) (\(details.count))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .background(Color.ledgerFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 8)
                    .accessibilityIdentifier("analytics.details.showAll")
                }
            }
        }
    }

    private var detailSortMenu: some View {
        Menu {
            ForEach(SearchSort.allCases) { sort in
                Button {
                    detailSort = sort
                } label: {
                    if detailSort == sort {
                        Label(detailSortLabel(sort), systemImage: "checkmark")
                    } else {
                        Text(detailSortLabel(sort))
                    }
                }
                .accessibilityIdentifier("analytics.details.sort.\(sort.rawValue)")
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.up.arrow.down")
                Text(detailSortLabel(detailSort))
                    .lineLimit(1)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(minHeight: 34)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("明细排序，当前 \(detailSortLabel(detailSort))")
        .accessibilityIdentifier("analytics.details.sort")
    }

    private func detailSortLabel(_ sort: SearchSort) -> String {
        switch sort {
        case .dateDesc: L10n.localized("时间 · 最新优先")
        case .dateAsc: L10n.localized("时间 · 最早优先")
        case .amountDesc: L10n.localized("金额 · 从高到低")
        case .amountAsc: L10n.localized("金额 · 从低到高")
        }
    }

    // MARK: - Category statistics

    /// Open the complete breakdown from the category preview above the bill list.
    private var categoryStatsSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(activePeriod.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("analytics.categoryStats.period")
                        Spacer(minLength: 8)
                        categoryTypeSwitch
                    }
                    categorySection(showsHeader: false)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .navigationTitle("分类统计")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { showCategoryStats = false }
                        .accessibilityIdentifier("analytics.categoryStats.close")
                }
            }
        }
        .presentationDetents([.large])
    }

    private func categorySection(showsHeader: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if showsHeader {
                HStack {
                    Text("分类统计")
                        .font(.headline)
                    Spacer()
                    categoryTypeSwitch
                }
            }
            HStack(spacing: 6) {
                categoryLevelSwitch
                Spacer(minLength: 0)
                chartStyleSwitch
            }
            Text(L10n.localized(categoryShareNote))
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("analytics.category.shareNote")
            if categoryScope == nil {
                Text("色块按分类区分，不表示收入或支出。")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("analytics.category.legend")
            }

            if categoryStats.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "chart.bar.doc.horizontal")
                        .font(.title2)
                        .foregroundStyle(.tertiary)
                    Text("本期没有分类数据")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            } else if categoryChartStyle == .pie {
                categoryPieChart
                if let stat = categoryPieSelection {
                    categoryPieSelectionSummary(stat)
                }
            } else {
                categoryBarRanking
            }
        }
    }

    private var categoryShareNote: String {
        switch categoryScope {
        case .none:
            return "全部：收入与支出分别统计，不相互抵销。分类占比 = 分类金额 ÷（收入 + 支出）总发生额。"
        case .expense?:
            return "支出分类占比 = 分类金额 ÷ 当前时间范围的总支出。"
        case .income?:
            return "收入分类占比 = 分类金额 ÷ 当前时间范围的总收入。"
        }
    }

    private var categoryTypeSwitch: some View {
        HStack(spacing: 2) {
            categoryScopeButton("全部", nil, id: "analytics.categoryType.all")
            categoryScopeButton("支出", .expense, id: "analytics.categoryType.expense")
            categoryScopeButton("收入", .income, id: "analytics.categoryType.income")
        }
        .padding(3)
        .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
    }

    private func categoryScopeButton(_ title: String, _ scope: TransactionType?, id: String) -> some View {
        let selected = categoryScope == scope
        let tint: Color = scope?.tint ?? .accentColor
        return Button {
            categoryScope = scope
            clearCategoryChartSelection()
        } label: {
            Text(L10n.localized(title))
                .font(.caption.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? tint : Color.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(selected ? tint.opacity(0.14) : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private var categoryLevelSwitch: some View {
        HStack(spacing: 2) {
            levelButton("一级分类", .primary)
            levelButton("二级分类", .secondary)
        }
        .padding(3)
        .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
    }

    private func levelButton(_ title: String, _ level: CategoryDisplayLevel) -> some View {
        let selected = categoryLevel == level
        return Button {
            categoryLevel = level
            clearCategoryChartSelection()
        } label: {
            Text(L10n.localized(title))
                .font(.caption.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(selected ? Color.accentColor.opacity(0.13) : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("analytics.level.\(level.rawValue)")
    }

    private var chartStyleSwitch: some View {
        HStack(spacing: 2) {
            chartStyleButton("条形图", icon: "chart.bar.fill", style: .bar)
            chartStyleButton("饼图", icon: "chart.pie.fill", style: .pie)
        }
        .padding(3)
        .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
    }

    private func chartStyleButton(_ title: String, icon: String, style: CategoryChartStyle) -> some View {
        let selected = categoryChartStyle == style
        return Button {
            categoryChartStyle = style
            clearCategoryChartSelection()
        } label: {
            Label(L10n.localized(title), systemImage: icon)
                .font(.caption.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                .padding(.horizontal, 9)
                .frame(minHeight: 32)
                .background(selected ? Color.accentColor.opacity(0.13) : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.localized(title))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("analytics.chart.\(style.rawValue)")
    }

    private var categoryPieTotalAmount: Double {
        Double(categoryStats.reduce(Int64(0)) { $0 + $1.breakdown.amountMinor })
    }

    private var categoryChartColors: [String: Color] {
        let preferences = categoryStats.map {
            CategoryChartColorPolicy.Preference(id: $0.id, color: $0.breakdown.color)
        }
        return CategoryChartColorPolicy.assignments(for: preferences).mapValues { Color(hex: $0) }
    }

    /// Put the center of the largest slice under the fixed bottom pointer.
    private var defaultPieRotationDegrees: Double {
        guard let first = categoryStats.first, categoryPieTotalAmount > 0 else { return 0 }
        let firstSpan = 360 * Double(first.breakdown.amountMinor) / categoryPieTotalAmount
        return 180 - firstSpan / 2
    }

    private var categoryPieSlices: [CategoryPieSlice] {
        let total = categoryPieTotalAmount
        guard total > 0 else { return [] }
        let colors = categoryChartColors
        var cursor = -90 + defaultPieRotationDegrees + pieRotationOffsetDegrees
        return categoryStats.map { stat in
            let span = 360 * Double(stat.breakdown.amountMinor) / total
            let gap = min(1.2, span / 3)
            let slice = CategoryPieSlice(
                id: stat.id,
                startAngle: cursor + gap,
                endAngle: cursor + span - gap,
                color: colors[stat.id] ?? Color(hex: stat.breakdown.color)
            )
            cursor += span
            return slice
        }
    }

    /// The slice passing the fixed six-o'clock pointer is the selected one.
    private var categoryPieSelection: AnalyticsCategoryStat? {
        let total = categoryPieTotalAmount
        guard total > 0, !categoryStats.isEmpty else { return nil }
        let raw = 180 - defaultPieRotationDegrees - pieRotationOffsetDegrees
        let remainder = raw.truncatingRemainder(dividingBy: 360)
        let pointerAngle = remainder < 0 ? remainder + 360 : remainder
        var cumulative = 0.0
        for stat in categoryStats {
            cumulative += 360 * Double(stat.breakdown.amountMinor) / total
            if pointerAngle < cumulative { return stat }
        }
        return categoryStats.last
    }

    private func pieRotationGesture(center: CGPoint) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let angle = atan2(
                    Double(value.location.y - center.y),
                    Double(value.location.x - center.x)
                )
                if let last = pieDragLastAngleRadians {
                    var delta = angle - last
                    if delta > .pi { delta -= 2 * .pi }
                    if delta < -.pi { delta += 2 * .pi }
                    pieRotationOffsetDegrees += delta * 180 / .pi
                }
                pieDragLastAngleRadians = angle
            }
            .onEnded { _ in
                pieDragLastAngleRadians = nil
            }
    }

    private func rotateCategoryPie(toIndex target: Int) {
        guard categoryStats.indices.contains(target), categoryPieTotalAmount > 0 else { return }
        var cumulative = 0.0
        for (index, stat) in categoryStats.enumerated() {
            let span = 360 * Double(stat.breakdown.amountMinor) / categoryPieTotalAmount
            if index == target {
                let targetRotation = 180 - cumulative - span / 2
                pieRotationOffsetDegrees = targetRotation - defaultPieRotationDegrees
                return
            }
            cumulative += span
        }
    }

    private var categoryPieChart: some View {
        GeometryReader { geometry in
            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            ZStack {
                ForEach(categoryPieSlices) { slice in
                    CategoryDonutSectorShape(
                        startAngle: slice.startAngle,
                        endAngle: slice.endAngle,
                        innerRatio: 0.58
                    )
                    .fill(slice.color)
                }
                VStack(spacing: 2) {
                    Text("总计")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(Money.plain(categoryTotalForChart, type: categoryScope))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
                .allowsHitTesting(false)
                VStack {
                    Spacer()
                    Image(systemName: "arrowtriangle.up.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color(uiColor: .systemBackground))
                        .shadow(color: .black.opacity(0.16), radius: 2, y: 1)
                        .padding(.bottom, 4)
                }
                .allowsHitTesting(false)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .contentShape(Circle())
            .gesture(pieRotationGesture(center: center))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("分类饼图，\(categoryStats.count) 个分类，总计 \(Money.plain(categoryTotalForChart))")
            .accessibilityValue(categoryPieSelection.map {
                "\($0.displayName)，\(Money.percentage($0.share))"
            } ?? "暂无分类")
            .accessibilityHint("滑动圆环选择分类，再点下方分类名称查看明细")
            .accessibilityAdjustableAction { direction in
                guard let selected = categoryPieSelection,
                      let index = categoryStats.firstIndex(where: { $0.id == selected.id }) else { return }
                let next = direction == .increment
                    ? (index + 1) % categoryStats.count
                    : (index - 1 + categoryStats.count) % categoryStats.count
                rotateCategoryPie(toIndex: next)
            }
            .accessibilityIdentifier("analytics.chart.pieView")
        }
        .frame(height: 250)
    }

    private func categoryPieSelectionSummary(_ stat: AnalyticsCategoryStat) -> some View {
        let tint = categoryChartColors[stat.id] ?? Color(hex: stat.breakdown.color)
        return VStack(spacing: 10) {
            Text(Money.percentage(stat.share))
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .padding(.horizontal, 15)
                .padding(.vertical, 4)
                .overlay(Capsule().stroke(tint.opacity(0.65), lineWidth: 1))
                .accessibilityIdentifier("analytics.chart.selectionShare")
            Button {
                drill(stat)
            } label: {
                HStack(spacing: 8) {
                    Text(stat.displayName)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    MoneyText(minor: stat.breakdown.amountMinor, type: stat.type,
                              style: .plain, font: .headline, weight: .semibold)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("查看 \(stat.displayName) 明细，\(stat.breakdown.count) 笔，\(Money.plain(stat.breakdown.amountMinor, type: stat.type))，占比 \(Money.percentage(stat.share))")
            .accessibilityIdentifier("analytics.chart.selectionDetail")
        }
        .frame(maxWidth: .infinity)
    }

    private var categoryBarRanking: some View {
        let maximum = max(1, categoryStats.map(\.breakdown.amountMinor).max() ?? 1)
        let colors = categoryChartColors
        return VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.localized(categoryScope == nil ? "总发生额" : "总\(categoryScope!.title)"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(Money.plain(categoryTotalForChart, type: categoryScope))
                    .font(.system(size: 30, weight: .semibold))
                    .monospacedDigit()
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("analytics.chart.barTotal")
            VStack(spacing: 0) {
                ForEach(categoryStats) { stat in
                    categoryBarRow(stat, maximum: maximum,
                                   tint: colors[stat.id] ?? Color(hex: stat.breakdown.color))
                    if stat.id != categoryStats.last?.id {
                        Divider().padding(.leading, 46)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("analytics.chart.barView")
    }

    private func categoryBarRow(_ stat: AnalyticsCategoryStat, maximum: Int64, tint: Color) -> some View {
        let category = stat.breakdown
        let ratio = CGFloat(Double(category.amountMinor) / Double(maximum))
        return HStack(alignment: .center, spacing: 6) {
            Button {
                drill(stat)
            } label: {
                HStack(alignment: .center, spacing: 8) {
                    CategoryIcon(category: CategoryRecord(
                        id: category.id, name: category.name, type: stat.type, parentId: nil,
                        icon: category.icon, color: category.color, sortOrder: 0, isActive: true,
                        isSystem: false, createdAt: "", updatedAt: "", customIcon: category.customIcon
                    ), size: 34)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            if categoryScope == nil {
                                Text(stat.type.title)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(stat.type.tint)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(stat.type.tint.opacity(0.12), in: Capsule())
                            }
                            Text(category.displayName)
                                .font(.body.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(Money.percentage(stat.share))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            MoneyText(minor: category.amountMinor, type: stat.type,
                                      style: .plain, font: .body, weight: .medium)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.ledgerFill)
                                Capsule()
                                    .fill(tint)
                                    .frame(width: max(4, geometry.size.width * ratio))
                            }
                        }
                        .frame(height: 4)
                        .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
                .padding(.vertical, 10)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(stat.type.title)分类 \(category.displayName)，\(category.count) 笔，\(Money.plain(category.amountMinor, type: stat.type))，占比 \(Money.percentage(stat.share))")
            .accessibilityHint("点按查看相关账单")
            .accessibilityIdentifier("analytics.category.\(category.id)")

        }
    }

    private func drill(_ stat: AnalyticsCategoryStat) {
        var filter = activePeriod.searchFilter(type: stat.type)
        filter.categoryIds = [stat.breakdown.id]
        // Dismiss the category sheet to push its search page, then restore the
        // sheet when that search stack pops back to this tab's root. Without
        // this, Back dropped the user on the analytics root and lost the
        // category scope, hierarchy level and chart mode.
        if showCategoryStats {
            reopenCategoryStatsOnReturn = true
            showCategoryStats = false
        }
        openSearch(filter)
    }

    // MARK: - Loading

    private func load() async {
        loading = true
        let requestedRange = range
        let requestedGranularity = trendGranularity
        let requestedBucket = selectedBucket
        let requestedSort = detailSort
        let requestedVersion = app.dataVersion
        let baseKey = BaseKey(range: requestedRange, granularity: requestedGranularity,
                              version: requestedVersion)
        do {
            // Stage 1: Fetch bounds, categories, and the trend/summary snapshot
            // first WITHOUT waiting on the bottom bill details query or tag
            // joins so 收支趋势 paints immediately on first open.
            if loadedBaseKey != baseKey {
                let bootstrap: AnalyticsBootstrapResult
                if let cached = app.cachedAnalyticsBootstrap(range: requestedRange, granularity: requestedGranularity) {
                    bootstrap = cached
                } else {
                    bootstrap = try await app.analytics.bootstrapAsync(
                        range: requestedRange,
                        granularity: requestedGranularity,
                        detailSort: requestedSort,
                        includeOverviewDetails: false
                    )
                    guard !Task.isCancelled else { return }
                    app.storeAnalyticsBootstrap(
                        bootstrap,
                        range: requestedRange,
                        granularity: requestedGranularity,
                        forVersion: requestedVersion
                    )
                }
                allDataStart = bootstrap.allDataStart
                allDataEnd = bootstrap.allDataEnd
                allCategories = bootstrap.categories
                if requestedRange.kind == .all && bootstrap.allDataStart == nil {
                    baseSnapshot = .empty
                    snapshot = .empty
                    details = []
                    loadedBaseKey = baseKey
                    loadedSnapshotKey = nil
                    loadedDetailKey = nil
                    loadError = nil
                    loading = false
                    detailsLoading = false
                    return
                }
                baseSnapshot = bootstrap.baseSnapshot
                loadedBaseKey = baseKey
                if requestedBucket == nil {
                    snapshot = bootstrap.baseSnapshot
                    loadedSnapshotKey = nil
                }
                loadError = nil
                loading = false
                // Let SwiftUI commit the SummaryHeader + Trend Chart frame
                // before loading the bottom detail list.
                await Task.yield()
                guard !Task.isCancelled else { return }
            }

            let resolvedBase = requestedRange.period(allStart: allDataStart, allEnd: allDataEnd)


            let resolvedActive: AnalyticsPeriod
            if let bucket = requestedBucket,
               let start = DateOnly(string: bucket.startDate),
               let end = DateOnly(string: bucket.endDate) {
                resolvedActive = AnalyticsPeriod.make(kind: .custom, anchor: start,
                                                       customStart: start, customEnd: end)
                let key = SnapshotKey(period: resolvedActive,
                                      granularity: requestedGranularity,
                                      version: requestedVersion)
                if loadedSnapshotKey != key {
                    let active = try await app.analytics.snapshotAsync(
                        for: resolvedActive, trendGranularity: requestedGranularity
                    )
                    guard !Task.isCancelled,
                          range == requestedRange,
                          trendGranularity == requestedGranularity,
                          selectedBucket?.startDate == requestedBucket?.startDate,
                          selectedBucket?.endDate == requestedBucket?.endDate else { return }
                    snapshot = active
                    loadedSnapshotKey = key
                }
            } else {
                guard !Task.isCancelled,
                      range == requestedRange,
                      trendGranularity == requestedGranularity,
                      selectedBucket == nil else { return }
                resolvedActive = resolvedBase
                snapshot = baseSnapshot
                loadedSnapshotKey = nil
            }

            guard !Task.isCancelled else { return }
            guard needsDetails else {
                details = []
                loadedDetailKey = nil
                showAllDetails = false
                detailsLoading = false
                loading = false
                loadError = nil
                return
            }
            let detailTypeFilter: TransactionType? = nil
            let detailCategoryIds = Set<String>()

            // Details have their own cache key: sorting or filtering one bucket
            // or switching trend scope does not recompute unrelated snapshots.
            let detailKey = DetailKey(period: resolvedActive,
                                      typeFilter: detailTypeFilter,
                                      categoryIds: detailCategoryIds,
                                      sort: requestedSort,
                                      version: requestedVersion)
            if loadedDetailKey != detailKey {
                details = []
                loadedDetailKey = nil
                detailsLoading = true
                var filter = SearchFilter(type: detailTypeFilter,
                                          startDate: resolvedActive.start,
                                          endDate: resolvedActive.end,
                                          sort: requestedSort)
                filter.categoryIds = detailCategoryIds
                let loaded = try await app.transactions.allDetailsAsync(matching: filter)
                guard !Task.isCancelled,
                      range == requestedRange,
                      trendGranularity == requestedGranularity,
                      selectedBucket?.startDate == requestedBucket?.startDate,
                      selectedBucket?.endDate == requestedBucket?.endDate else { return }
                details = loaded
                showAllDetails = false
                loadedDetailKey = detailKey
                detailsLoading = false
            }
            loadError = nil
            loading = false
            detailsLoading = false
        } catch {
            guard !Task.isCancelled else { return }
            if snapshot == .empty && baseSnapshot == .empty {
                loadError = error.localizedDescription
            } else {
                app.showToast("统计加载失败：\(error.localizedDescription)", style: .failure)
            }
            loading = false
            detailsLoading = false
        }
    }
}

private struct TrendLegendFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let positions = computePositions(maxWidth: maxWidth, subviews: subviews)
        return positions.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize,
                       subviews: Subviews, cache: inout ()) {
        let positions = computePositions(maxWidth: bounds.width, subviews: subviews)
        for (index, item) in positions.items.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + item.origin.x, y: bounds.minY + item.origin.y),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: item.size.width, height: item.size.height)
            )
        }
    }

    private func computePositions(maxWidth: CGFloat, subviews: Subviews) -> (items: [(origin: CGPoint, size: CGSize)], size: CGSize) {
        var items: [(origin: CGPoint, size: CGSize)] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxUsedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            items.append((CGPoint(x: x, y: y), size))
            x += size.width + horizontalSpacing
            maxUsedWidth = max(maxUsedWidth, x - horizontalSpacing)
            rowHeight = max(rowHeight, size.height)
        }
        return (items, CGSize(width: maxWidth.isFinite ? maxWidth : maxUsedWidth,
                              height: y + rowHeight))
    }
}

private struct CategoryPieSlice: Identifiable {
    let id: String
    let startAngle: Double
    let endAngle: Double
    let color: Color
}

private struct CategoryDonutSectorShape: Shape {
    let startAngle: Double
    let endAngle: Double
    let innerRatio: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outerRadius = min(rect.width, rect.height) * 0.47
        let innerRadius = outerRadius * innerRatio
        var path = Path()
        path.addArc(center: center, radius: outerRadius,
                    startAngle: .degrees(startAngle), endAngle: .degrees(endAngle),
                    clockwise: false)
        path.addArc(center: center, radius: innerRadius,
                    startAngle: .degrees(endAngle), endAngle: .degrees(startAngle),
                    clockwise: true)
        path.closeSubpath()
        return path
    }
}

private struct TrendClearAccessibilityAction: ViewModifier {
    let isActive: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        if isActive {
            content.accessibilityAction(named: L10n.localized("清除选中时间段"), action)
        } else {
            content
        }
    }
}

private final class TrendPlotGeometryBox {
    private(set) var plotRect: CGRect = .zero
    private(set) var bucketXs: [(index: Int, x: CGFloat)] = []

    func update(plotRect: CGRect, bucketXs: [(Int, CGFloat)]) {
        self.plotRect = plotRect
        self.bucketXs = bucketXs.map { (index: $0.0, x: $0.1) }
    }

    func reset() {
        plotRect = .zero
        bucketXs = []
    }

    func nearestIndex(atX x: CGFloat, count: Int) -> Int? {
        guard count > 0 else { return nil }
        if !bucketXs.isEmpty {
            let clamped = bucketXs.filter { $0.index >= 0 && $0.index < count }
            if let closest = clamped.min(by: { abs($0.x - x) < abs($1.x - x) }) {
                return closest.index
            }
        }
        guard plotRect.width > 0 else { return nil }
        if count == 1 { return 0 }
        let ratio = min(max((x - plotRect.minX) / plotRect.width, 0), 1)
        return min(max(Int((ratio * CGFloat(count - 1)).rounded()), 0), count - 1)
    }
}

private enum TrendChartScrubMode {
    case disabled
    case directPan
    case holdDrag
}

private struct TrendChartScrubModifier: ViewModifier {
    let mode: TrendChartScrubMode
    let onChanged: (CGFloat) -> Void
    let onEnded: (CGFloat?) -> Void
    let onCancelled: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            switch mode {
            case .disabled:
                content
            case .directPan:
                content.gesture(
                    TrendHorizontalPanRepresentable(
                        onChanged: onChanged,
                        onEnded: onEnded,
                        onCancelled: onCancelled
                    )
                )
            case .holdDrag:
                content.gesture(
                    TrendLongPressScrubRepresentable(
                        onChanged: onChanged,
                        onEnded: onEnded,
                        onCancelled: onCancelled
                    )
                )
            }
        } else {
            content
        }
    }
}

@available(iOS 18.0, *)
private struct TrendHorizontalPanRepresentable: UIGestureRecognizerRepresentable {
    let onChanged: (CGFloat) -> Void
    let onEnded: (CGFloat?) -> Void
    let onCancelled: () -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else {
                return false
            }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y) && abs(velocity.x) > 8
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {}

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let point = context.converter.location(in: .local)
        switch recognizer.state {
        case .began, .changed:
            onChanged(point.x)
        case .ended:
            onEnded(point.x)
        case .cancelled, .failed:
            onCancelled()
        default:
            break
        }
    }
}

@available(iOS 18.0, *)
private struct TrendLongPressScrubRepresentable: UIGestureRecognizerRepresentable {
    let onChanged: (CGFloat) -> Void
    let onEnded: (CGFloat?) -> Void
    let onCancelled: () -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            // Allow Swift Charts' internal horizontal UIScrollView and the
            // enclosing vertical ScrollView to receive normal swipes immediately
            // while the long-press recognizer waits (and fails on >8pt movement).
            gestureRecognizer.state == .possible
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let press = UILongPressGestureRecognizer()
        press.minimumPressDuration = 0.28
        press.allowableMovement = 8
        press.delegate = context.coordinator
        return press
    }

    func updateUIGestureRecognizer(_ recognizer: UILongPressGestureRecognizer, context: Context) {}

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let point = context.converter.location(in: .local)
        switch recognizer.state {
        case .began, .changed:
            onChanged(point.x)
        case .ended:
            onEnded(point.x)
        case .cancelled, .failed:
            onCancelled()
        default:
            break
        }
    }
}
