import SwiftUI
import Charts

struct AnalyticsView: View {
    @Environment(AppModel.self) private var app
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
    @State private var loading = true
    @State private var loadError: String?

    @State private var trendGranularity: TrendBucketGranularity = .week
    @State private var selectedBucket: TrendBucket?
    @State private var detailSort: SearchSort = .dateDesc

    @State private var categoryScope: TransactionType?
    @State private var categoryLevel: CategoryDisplayLevel = .primary
    @State private var categoryChartStyle: CategoryChartStyle = .pie
    @State private var trendShowsFullRange = false
    @State private var reopenCategoryStatsOnReturn = false
    @State private var highlightedCategoryId: String?
    @State private var selectedPieValue: Double?
    @State private var showCategoryStats = false
    @State private var loadedBaseKey: BaseKey?
    @State private var loadedSnapshotKey: SnapshotKey?
    @State private var loadedDetailKey: DetailKey?

    private struct RefreshKey: Hashable {
        let range: TimeRangeSelection
        let granularity: TrendBucketGranularity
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
        let sort: SearchSort
        let version: Int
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

    private var highlightedCategoryStat: AnalyticsCategoryStat? {
        guard let highlightedCategoryId else { return nil }
        return categoryStats.first { $0.id == highlightedCategoryId }
    }

    var body: some View {
        Group {
            if loading && snapshot == .empty && baseSnapshot == .empty {
                LoadingStateView(label: "正在计算收支统计…")
            } else if let loadError, snapshot == .empty && baseSnapshot == .empty {
                ErrorStateView(message: loadError) { Task { await load() } }
            } else {
                analyticsContent
            }
        }
        .navigationTitle("统计分析")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showCategoryStats = true
                } label: {
                    Image(systemName: "chart.pie.fill")
                        .font(.body.weight(.semibold))
                }
                .accessibilityLabel("分类统计")
                .accessibilityIdentifier("analytics.categoryStats.open")
            }
        }
        .sheet(isPresented: $showCategoryStats) { categoryStatsSheet }
        .background(Color(uiColor: .systemBackground))
        .task(id: refreshKey) { await load() }
        .onChange(of: range) { _, _ in
            trendShowsFullRange = false
            clearTrendSelection()
        }
        .onChange(of: trendGranularity) { _, _ in
            trendShowsFullRange = false
            clearTrendSelection()
        }
        .onChange(of: router.analyticsPath) { _, path in
            if path.isEmpty, reopenCategoryStatsOnReturn {
                reopenCategoryStatsOnReturn = false
                showCategoryStats = true
            }
        }
    }

    private var refreshKey: RefreshKey {
        RefreshKey(range: range, granularity: trendGranularity,
                   bucketStart: selectedBucket?.startDate, bucketEnd: selectedBucket?.endDate,
                   sort: detailSort, version: app.dataVersion)
    }

    private var analyticsContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                TimeRangeBar(
                    selection: $range,
                    allStart: allDataStart,
                    allEnd: allDataEnd,
                    allowedKinds: HomeTimeRangePreference.allowedKinds,
                    quickVisibleLimit: 2,
                    titleIdentifier: "analytics.periodTitle",
                    previousIdentifier: "analytics.previous",
                    nextIdentifier: "analytics.next"
                )
                SummaryHeader(
                    incomeMinor: snapshot.incomeMinor,
                    expenseMinor: snapshot.expenseMinor,
                    netMinor: snapshot.netMinor,
                    onIncome: { openSearch(activePeriod.searchFilter(type: .income)) },
                    onExpense: { openSearch(activePeriod.searchFilter(type: .expense)) },
                    onNet: { openSearch(activePeriod.searchFilter(type: nil)) }
                )
                if !snapshot.unconverted.isEmpty {
                    UnconvertedCurrencySummary(buckets: snapshot.unconverted)
                }
                if let selectedBucket {
                    selectedBucketBanner(selectedBucket)
                }
                Divider()
                trendSection
                Divider()
                detailsSection
                Text("全部统计与明细均由本地账单实时计算；净额 = 收入 − 支出，不代表账户资产余额。分类统计在右上角菜单中查看。")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.bottom, 8)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 20)
        }
        .refreshable {
            loadedBaseKey = nil
            loadedSnapshotKey = nil
            loadedDetailKey = nil
            await load()
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func selectedBucketBanner(_ bucket: TrendBucket) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal.decrease.circle.fill")
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 1) {
                Text("已筛选至 \(bucket.label)")
                    .font(.caption.weight(.semibold))
                    .accessibilityIdentifier("analytics.trend.selection")
                Text("\(bucket.startDate) – \(bucket.endDate) · 汇总、明细与分类统计已联动")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button("清除") {
                selectedBucket = nil
            }
            .font(.caption.weight(.medium))
            .accessibilityIdentifier("analytics.trend.clearSelection")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.accentColor.opacity(0.09),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func clearTrendSelection() {
        selectedBucket = nil
        clearCategoryChartSelection()
    }

    private func clearCategoryChartSelection() {
        selectedPieValue = nil
        highlightedCategoryId = nil
    }

    private func openSearch(_ filter: SearchFilter) {
        router.analyticsPath.append(.search(filter))
    }

    // MARK: - Trend

    private var trendSection: some View {
        let bucketCount = baseSnapshot.trend.count
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("收支趋势")
                    .font(.headline)
                Spacer()
                trendGranularitySwitch
            }
            if baseSnapshot.transactionCount == 0 {
                Text("当前时间范围没有可展示的趋势数据。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 14)
            } else {
                trendChart
                if bucketCount > 7 {
                    HStack(spacing: 8) {
                        Text(L10n.localized("共 \(bucketCount) 个区间"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 4)
                        Button(trendShowsFullRange ? "收起全部" : "查看全部") {
                            trendShowsFullRange.toggle()
                        }
                        .font(.caption.weight(.semibold))
                        .accessibilityIdentifier("analytics.trend.showAll")
                    }
                }
                if trendShowsFullRange {
                    Text("已显示全部区间；点按数据点筛选下方明细。")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                } else {
                    Text("按\(trendGranularity.title)展示，每周从周一开始；左右滑动查看更早/更晚区间，点按数据点筛选下方明细。")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    private var trendGranularitySwitch: some View {
        HStack(spacing: 2) {
            ForEach(TrendBucketGranularity.allCases) { granularity in
                let selected = trendGranularity == granularity
                Button {
                    trendGranularity = granularity
                } label: {
                    Text(granularity.title)
                        .font(.caption.weight(selected ? .semibold : .regular))
                        .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(selected ? Color.accentColor.opacity(0.13) : Color.clear, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("analytics.trend.\(granularity.rawValue)")
            }
        }
        .padding(3)
        .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
    }

    private var trendChart: some View {
        let buckets = baseSnapshot.trend
        let visibleCount = trendShowsFullRange ? max(1, buckets.count) : min(max(1, buckets.count), 7)
        let minorUnitScale = pow(10, Double(
            CurrencyCatalog.fractionDigits(for: CurrencyDisplay.baseCurrency)
        ))
        return Chart {
            ForEach(Array(buckets.enumerated()), id: \.element.id) { item in
                let index = item.offset
                let bucket = item.element
                LineMark(
                    x: .value("时间", index),
                    y: .value("金额", Double(bucket.incomeMinor) / minorUnitScale)
                )
                .foregroundStyle(by: .value("类型", "收入"))
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.linear)
                PointMark(
                    x: .value("时间", index),
                    y: .value("金额", Double(bucket.incomeMinor) / minorUnitScale)
                )
                .foregroundStyle(by: .value("类型", "收入"))
                .symbolSize(34)

                LineMark(
                    x: .value("时间", index),
                    y: .value("金额", Double(bucket.expenseMinor) / minorUnitScale)
                )
                .foregroundStyle(by: .value("类型", "支出"))
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.linear)
                PointMark(
                    x: .value("时间", index),
                    y: .value("金额", Double(bucket.expenseMinor) / minorUnitScale)
                )
                .foregroundStyle(by: .value("类型", "支出"))
                .symbolSize(34)
            }
        }
        .chartForegroundStyleScale(["收入": Color.ledgerIncome, "支出": Color.ledgerExpense])
        .chartLegend(position: .top, alignment: .leading, spacing: 8)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { value in
                AxisTick()
                AxisValueLabel {
                    if let index = value.as(Int.self), buckets.indices.contains(index) {
                        Text(buckets[index].label)
                            .font(.caption2)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine().foregroundStyle(Color.secondary.opacity(0.12))
                AxisValueLabel {
                    if let amount = value.as(Double.self) {
                        let minor = Int64((amount * minorUnitScale).rounded())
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
        .chartScrollableAxes(buckets.count > visibleCount ? .horizontal : Axis.Set())
        .chartXVisibleDomain(length: visibleCount)
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        SpatialTapGesture().onEnded { value in
                            guard let plotFrame = proxy.plotFrame else { return }
                            let frame = geometry[plotFrame]
                            let x = value.location.x - frame.origin.x
                            if let index: Int = proxy.value(atX: x),
                               buckets.indices.contains(index) {
                                let bucket = buckets[index]
                                if selectedBucket?.startDate == bucket.startDate,
                                   selectedBucket?.endDate == bucket.endDate {
                                    selectedBucket = nil
                                } else {
                                    selectedBucket = bucket
                                }
                            }
                        }
                    )
            }
        }
        .frame(height: 236)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("收支趋势折线图，\(trendGranularity.title)，共 \(buckets.count) 个时间段。收入合计 \(Money.plain(baseSnapshot.incomeMinor))，支出合计 \(Money.plain(baseSnapshot.expenseMinor, type: .expense))。")
        .accessibilityHint("点按数据点筛选下方明细；图表可左右滑动。")
        .accessibilityIdentifier("analytics.trend.chart")
    }

    // MARK: - Trend-linked transaction details

    private var detailsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Text(selectedBucket == nil ? "账单明细" : "所选周期账单明细")
                    .font(.headline)
                Text("共 \(details.count) 笔")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("analytics.details.count")
                Spacer(minLength: 4)
                detailSortMenu
            }
            if details.isEmpty {
                Text(selectedBucket == nil ? "当前时间范围没有账单明细。" : "所选时间段没有账单明细。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 12)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(details) { detail in
                        NavigationLink(value: BillsRoute.detail(detail.transaction.id)) {
                            TransactionRowView(detail: detail)
                                .padding(.vertical, 7)
                        }
                        .buttonStyle(.plain)
                        if detail.id != details.last?.id {
                            Divider().padding(.leading, 52)
                        }
                    }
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

    /// Category statistics live in a secondary screen reachable from the
    /// always-visible top-right menu, so a long transaction list can never
    /// bury the entrance below the fold.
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
                HStack(spacing: 14) {
                    categoryLegendDot(title: "收入", type: .income)
                    categoryLegendDot(title: "支出", type: .expense)
                    Spacer(minLength: 0)
                }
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
            } else {
                categoryChart
                Text(categoryChartStyle == .pie
                     ? "在圆环上滑动查看分类名称、金额和占比；点按下方分类信息查看明细。"
                     : "点按条形查看分类名称、金额和占比；点按下方分类信息查看明细。")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                if let highlightedCategoryStat {
                    categoryChartSelectionCard(highlightedCategoryStat)
                }
                VStack(spacing: 0) {
                    ForEach(categoryStats) { stat in
                        categoryRow(stat)
                        if stat.id != categoryStats.last?.id {
                            Divider().padding(.leading, 46)
                        }
                    }
                }
            }
        }
    }

    private func categoryChartSelectionCard(_ stat: AnalyticsCategoryStat) -> some View {
        Button {
            drill(stat)
        } label: {
            HStack(spacing: 10) {
                Circle()
                    .fill(chartColor(stat))
                    .frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(stat.displayName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("\(stat.breakdown.count) 笔 · \(Money.percentage(stat.share))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                MoneyText(minor: stat.breakdown.amountMinor, type: stat.type,
                          style: .plain, font: .body, weight: .medium)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color.ledgerFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("查看 \(stat.displayName) 明细，\(stat.breakdown.count) 笔，\(Money.percentage(stat.share))")
        .accessibilityIdentifier("analytics.chart.selectionDetail")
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

    private func categoryLegendDot(title: String, type: TransactionType) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(type.tint)
                .frame(width: 8, height: 8)
            Text(L10n.localized(title))
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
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
            Label(title, systemImage: icon)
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

    private var categoryChart: some View {
        Group {
            switch categoryChartStyle {
            case .bar: categoryBarChart
            case .pie: categoryPieChart
            }
        }
    }

    private func chartColor(_ stat: AnalyticsCategoryStat) -> Color {
        // The all-scope legend is income/expense, so match its two semantic
        // colours there. Inside a single-type scope, each category keeps its
        // own hue so adjacent slices and bars remain distinguishable.
        categoryScope == nil ? stat.type.tint : Color(hex: stat.breakdown.color)
    }

    private func chartOpacity(_ stat: AnalyticsCategoryStat) -> Double {
        guard let highlightedCategoryId else { return 1 }
        return highlightedCategoryId == stat.id ? 1 : 0.28
    }

    private var categoryBarChart: some View {
        Chart(categoryStats) { stat in
            BarMark(
                x: .value("金额", Double(stat.breakdown.amountMinor) / 100.0),
                y: .value("分类", stat.displayName)
            )
            .foregroundStyle(chartColor(stat).opacity(chartOpacity(stat)))
            .cornerRadius(4)
            .annotation(position: .trailing, alignment: .leading) {
                Text(Money.percentage(stat.share))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(preset: .extended, position: .leading) { value in
                AxisValueLabel {
                    if let name = value.as(String.self) {
                        Text(name).font(.caption2)
                    }
                }
            }
        }
        .frame(height: max(140, CGFloat(categoryStats.count) * 32))
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        SpatialTapGesture().onEnded { value in
                            guard let plotFrame = proxy.plotFrame else { return }
                            let frame = geometry[plotFrame]
                            let y = value.location.y - frame.origin.y
                            if let name: String = proxy.value(atY: y),
                               let stat = categoryStats.first(where: { $0.displayName == name }) {
                                highlightedCategoryId = stat.id
                                selectedPieValue = nil
                            }
                        }
                    )
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("分类条形图，\(categoryStats.count) 个分类，合计 \(Money.plain(categoryTotalForChart))")
        .accessibilityHint("点按条形选择分类，再点下方分类信息查看明细")
        .accessibilityIdentifier("analytics.chart.barView")
    }

    private var categoryPieChart: some View {
        ZStack {
            Chart(categoryStats) { stat in
                SectorMark(
                    angle: .value("金额", Double(stat.breakdown.amountMinor)),
                    innerRadius: .ratio(0.58),
                    angularInset: 1.5
                )
                .cornerRadius(4)
                .foregroundStyle(chartColor(stat).opacity(chartOpacity(stat)))
            }
            .chartLegend(.hidden)
            Group {
                if let stat = highlightedCategoryStat {
                    VStack(spacing: 2) {
                        Text(stat.displayName)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: 130)
                        Text(Money.plain(stat.breakdown.amountMinor, type: stat.type))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                        Text("\(Money.percentage(stat.share)) · \(stat.breakdown.count) 笔")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    VStack(spacing: 2) {
                        Text(categoryScope == nil ? "总发生额" : "总\(categoryScope!.title)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(Money.plain(categoryTotalForChart, type: categoryScope))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                    }
                }
            }
            .allowsHitTesting(false)
        }
        .frame(height: 220)
        .chartAngleSelection(value: $selectedPieValue)
        .onChange(of: selectedPieValue) { _, value in
            handlePieSelection(value)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("分类饼图，\(categoryStats.count) 个分类，合计 \(Money.plain(categoryTotalForChart))")
        .accessibilityHint("滑动圆环选择分类，再点下方分类信息查看明细")
        .accessibilityIdentifier("analytics.chart.pieView")
    }

    private func handlePieSelection(_ value: Double?) {
        guard let value else { return }
        var cumulative = 0.0
        for stat in categoryStats {
            cumulative += Double(stat.breakdown.amountMinor)
            if value <= cumulative {
                highlightedCategoryId = stat.id
                return
            }
        }
        highlightedCategoryId = nil
    }

    private func categoryRow(_ stat: AnalyticsCategoryStat) -> some View {
        let category = stat.breakdown
        return Button {
            drill(stat)
        } label: {
            HStack(spacing: 8) {
                CategoryIcon(category: CategoryRecord(
                    id: category.id, name: category.name, type: stat.type, parentId: nil,
                    icon: category.icon, color: category.color, sortOrder: 0, isActive: true,
                    isSystem: false, createdAt: "", updatedAt: "", customIcon: category.customIcon
                ), size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        if categoryScope == nil {
                            Text(stat.type.title)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(stat.type.tint)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(stat.type.tint.opacity(0.12), in: Capsule())
                        }
                        Text(category.name)
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                    }
                    Text("\(category.count) 笔 · \(Money.percentage(stat.share))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 6)
                MoneyText(minor: category.amountMinor,
                          type: stat.type,
                          style: .plain,
                          font: .body, weight: .medium)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
            .padding(.vertical, 10)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(stat.type.title)分类 \(category.name)，\(category.count) 笔，\(Money.plain(category.amountMinor, type: stat.type))，占比 \(Money.percentage(stat.share))")
        .accessibilityHint("点按查看相关账单")
        .accessibilityIdentifier("analytics.category.\(category.id)")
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
            // The base snapshot only depends on the range, granularity and data
            // version. Selecting a bucket or changing detail sort used to
            // recompute it (and all category breakdowns) every time.
            if loadedBaseKey != baseKey {
                let bounds = try await app.transactions.dateRangeAsync()
                guard !Task.isCancelled else { return }
                allDataStart = bounds?.first
                allDataEnd = bounds?.last
                if requestedRange.kind == .all && bounds == nil {
                    baseSnapshot = .empty
                    snapshot = .empty
                    details = []
                    loadedBaseKey = baseKey
                    loadedSnapshotKey = nil
                    loadedDetailKey = nil
                    loadError = nil
                    loading = false
                    return
                }
                let resolvedBase = requestedRange.period(allStart: bounds?.first,
                                                         allEnd: bounds?.last)
                let base = try await app.analytics.snapshotAsync(
                    for: resolvedBase, trendGranularity: requestedGranularity
                )
                guard !Task.isCancelled else { return }
                baseSnapshot = base
                loadedBaseKey = baseKey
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
                    guard !Task.isCancelled else { return }
                    snapshot = active
                    loadedSnapshotKey = key
                }
            } else {
                resolvedActive = resolvedBase
                snapshot = baseSnapshot
                loadedSnapshotKey = nil
            }

            // Details have their own cache key: sorting or filtering one bucket
            // does not need another analytics snapshot, and changing trend
            // granularity does not need to re-read the detail rows.
            let detailKey = DetailKey(period: resolvedActive, sort: requestedSort,
                                      version: requestedVersion)
            if loadedDetailKey != detailKey {
                let loaded = try await app.transactions.allDetailsAsync(
                    matching: SearchFilter(startDate: resolvedActive.start,
                                           endDate: resolvedActive.end, sort: requestedSort)
                )
                guard !Task.isCancelled else { return }
                details = loaded
                loadedDetailKey = detailKey
            }
            loadError = nil
            loading = false
        } catch {
            guard !Task.isCancelled else { return }
            if snapshot == .empty && baseSnapshot == .empty {
                loadError = error.localizedDescription
            } else {
                app.showToast("统计加载失败：\(error.localizedDescription)")
            }
            loading = false
        }
    }
}
