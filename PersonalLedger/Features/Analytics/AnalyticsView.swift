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
    @State private var trendScrollPosition = 0
    @State private var reopenCategoryStatsOnReturn = false
    @State private var pieRotationOffsetDegrees = 0.0
    @State private var pieDragLastAngleRadians: Double?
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
            resetTrendScroll()
            clearTrendSelection()
        }
        .onChange(of: trendGranularity) { _, _ in
            trendShowsFullRange = false
            resetTrendScroll()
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
                financialReviewEntry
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

    /// Compact, native-feeling entry to the monthly review. No promotional
    /// card, badge or gating: it reads like any other analytics navigation row.
    private var financialReviewEntry: some View {
        Button {
            router.openFinancialReview()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "book.closed.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("月度回顾")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(L10n.localized("最近完整月份：\(DateDisplay.monthTitle(FinancialReviewPeriod.latestCompleteMonth(asOf: app.reviewClock.today())))"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(uiColor: .secondarySystemBackground),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.localized("月度回顾，查看最近完整月份的收支与变化"))
        .accessibilityIdentifier("analytics.financialReview")
    }

    private func selectedBucketBanner(_ bucket: TrendBucket) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal.decrease.circle.fill")
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 1) {
                Text(L10n.localized("已筛选至 \(bucket.label)"))
                    .font(.caption.weight(.semibold))
                    .accessibilityIdentifier("analytics.trend.selection")
                Text(L10n.localized("\(bucket.startDate) – \(bucket.endDate) · 汇总、明细与分类统计已联动"))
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
        pieRotationOffsetDegrees = 0
        pieDragLastAngleRadians = nil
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
                            resetTrendScroll()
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
                    Text(L10n.localized("按\(trendGranularity.title)展示，每周从周一开始；左右滑动查看更早/更晚区间，点按数据点筛选下方明细。"))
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
        let incomeLabel = L10n.localized("收入")
        let expenseLabel = L10n.localized("支出")
        let typeLabel = L10n.localized("类型")
        let visibleCount = trendVisibleCount
        let visibleRange = trendVisibleRange
        let minorUnitScale = pow(10, Double(
            CurrencyCatalog.fractionDigits(for: CurrencyDisplay.baseCurrency)
        ))
        return Chart {
            ForEach(Array(buckets.enumerated()), id: \.element.id) { item in
                let index = item.offset
                let bucket = item.element
                LineMark(
                    x: .value(L10n.localized("时间"), index),
                    y: .value(L10n.localized("金额"), Double(bucket.incomeMinor) / minorUnitScale)
                )
                .foregroundStyle(by: .value(typeLabel, incomeLabel))
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.linear)
                PointMark(
                    x: .value(L10n.localized("时间"), index),
                    y: .value(L10n.localized("金额"), Double(bucket.incomeMinor) / minorUnitScale)
                )
                .foregroundStyle(by: .value(typeLabel, incomeLabel))
                .symbolSize(34)

                LineMark(
                    x: .value(L10n.localized("时间"), index),
                    y: .value(L10n.localized("金额"), Double(bucket.expenseMinor) / minorUnitScale)
                )
                .foregroundStyle(by: .value(typeLabel, expenseLabel))
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.linear)
                PointMark(
                    x: .value(L10n.localized("时间"), index),
                    y: .value(L10n.localized("金额"), Double(bucket.expenseMinor) / minorUnitScale)
                )
                .foregroundStyle(by: .value(typeLabel, expenseLabel))
                .symbolSize(34)
            }
        }
        .chartForegroundStyleScale([incomeLabel: Color.ledgerIncome, expenseLabel: Color.ledgerExpense])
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
        .chartScrollPosition(x: $trendScrollPosition)
        // Do not put a tap-catching Rectangle in chartOverlay: since iOS 18
        // such an overlay takes the horizontal drag away from Swift Charts'
        // own scroll view. chartGesture keeps tap-to-select and the native
        // scroll gesture working together.
        .chartGesture { proxy in
            SpatialTapGesture().onEnded { value in
                if let raw: Double = proxy.value(atX: value.location.x) {
                    let index = Int(raw.rounded())
                    if buckets.indices.contains(index) {
                        let bucket = buckets[index]
                        if selectedBucket?.startDate == bucket.startDate,
                           selectedBucket?.endDate == bucket.endDate {
                            selectedBucket = nil
                        } else {
                            selectedBucket = bucket
                        }
                    }
                }
            }
        }
        .frame(height: 236)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("收支趋势折线图，\(trendGranularity.title)，共 \(buckets.count) 个时间段。收入合计 \(Money.plain(baseSnapshot.incomeMinor))，支出合计 \(Money.plain(baseSnapshot.expenseMinor, type: .expense))。")
        .accessibilityHint("点按数据点筛选下方明细；图表可左右滑动。")
        .accessibilityValue(Text(verbatim: "\(visibleRange.lowerBound + 1)–\(visibleRange.upperBound + 1) / \(buckets.count)"))
        .accessibilityIdentifier("analytics.trend.chart")
    }

    /// Number of buckets rendered in the visible plot domain. Seven is the
    /// default window; `查看全部` expands it to every bucket in the range.
    private var trendVisibleCount: Int {
        let count = baseSnapshot.trend.count
        return trendShowsFullRange ? max(1, count) : min(max(1, count), 7)
    }

    /// Zero-based indices currently inside the scroll viewport. The binding
    /// reports the leading edge, so the last visible index is the lead plus
    /// one window minus one.
    private var trendVisibleRange: ClosedRange<Int> {
        let count = baseSnapshot.trend.count
        guard count > 0 else { return 0...0 }
        let visible = min(trendVisibleCount, count)
        let start = min(max(trendScrollPosition, 0), max(0, count - visible))
        let end = min(start + visible - 1, count - 1)
        return start...max(start, end)
    }

    private func resetTrendScroll() {
        trendScrollPosition = 0
    }

    // MARK: - Trend-linked transaction details

    private var detailsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Text(selectedBucket == nil ? "账单明细" : "所选周期账单明细")
                    .font(.headline)
                Text(L10n.localized("共 \(details.count) 笔"))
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
        return Button {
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
                app.showToast("统计加载失败：\(error.localizedDescription)", style: .failure)
            }
            loading = false
        }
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
