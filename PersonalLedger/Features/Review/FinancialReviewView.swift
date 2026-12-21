import SwiftUI

/// The formal monthly financial review (P4.1.2-B). It renders only the
/// structured `FinancialReviewReport` produced by the data engine: all insight
/// selection, denominators, counts and query conditions come from that report.
struct FinancialReviewView: View {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let entry: FinancialReviewEntry

    @State private var anchor: DateOnly = FinancialReviewPeriod.latestCompleteMonth(
        asOf: FinancialReviewClock.today
    )
    @State private var asOf: DateOnly = FinancialReviewClock.today
    @State private var report: FinancialReviewReport?
    @State private var isLoading = true
    @State private var loadFailure: FinancialReviewLoadFailure?
    @State private var mainEvidenceExpanded = false
    @State private var streakEvidenceExpanded = false
    @State private var showMonthPicker = false
    @State private var reloadToken = 0
    @State private var hasAppeared = false
    @AccessibilityFocusState private var focusedControl: String?

    private struct LoadKey: Hashable {
        let reviewKey: FinancialReviewRefreshKey
        let reloadToken: Int
    }

    private var loadKey: LoadKey {
        LoadKey(
            reviewKey: FinancialReviewRefreshKey(
                anchor: anchor, asOf: asOf,
                baseCurrency: CurrencyCatalog.normalizedCode(app.appSettings.currency),
                dataVersion: app.dataVersion
            ),
            reloadToken: reloadToken
        )
    }

    private var currentMonth: DateOnly {
        FinancialReviewPeriod.monthStart(containing: asOf)
    }

    private var canGoNextMonth: Bool { anchor < currentMonth }
    private var isViewingCurrentMonth: Bool { anchor == currentMonth }

    var body: some View {
        Group {
            if isLoading && report == nil {
                LoadingStateView(label: "正在计算月度回顾…")
            } else if let loadFailure, report == nil {
                failureView(loadFailure)
            } else if let report {
                reviewContent(report)
            } else {
                LoadingStateView(label: "正在计算月度回顾…")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(uiColor: .systemBackground))
        .navigationTitle("月度回顾")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .sheet(isPresented: $showMonthPicker) {
            FinancialReviewMonthPickerSheet(current: anchor, today: asOf) { selected in
                anchor = selected
            }
        }
        .task(id: loadKey) { await load() }
        .onChange(of: anchor) { _, _ in
            mainEvidenceExpanded = false
            streakEvidenceExpanded = false
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            refreshAsOf()
        }
        .onAppear {
            refreshAsOf()
            if hasAppeared, let target = router.reviewReturnFocus {
                focusedControl = target
                router.reviewReturnFocus = nil
            }
            hasAppeared = true
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                router.reviewAmountsHidden.toggle()
            } label: {
                Image(systemName: router.reviewAmountsHidden ? "eye.slash" : "eye")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(router.reviewAmountsHidden ? "显示金额" : "隐藏金额")
            .accessibilityIdentifier("review.privacy.toggle")
        }
    }

    // MARK: - Load

    private func refreshAsOf() {
        let today = FinancialReviewClock.today
        if asOf != today { asOf = today }
    }

    @MainActor
    private func load() async {
        let requestedAnchor = anchor
        let requestedAsOf = asOf
        let key = loadKey
        if report?.period.anchor != requestedAnchor { report = nil }
        isLoading = report == nil
        do {
            let loaded = try await FinancialReviewRepository(manager: app.manager)
                .reportAsync(anchor: requestedAnchor, asOf: requestedAsOf)
            guard !Task.isCancelled, loadKey == key else { return }
            report = loaded
            loadFailure = nil
            isLoading = false
        } catch {
            guard !Task.isCancelled, loadKey == key else { return }
            report = nil
            loadFailure = FinancialReviewLoadFailure(error: error)
            isLoading = false
        }
    }

    private func retry() {
        loadFailure = nil
        reloadToken &+= 1
    }

    // MARK: - Content

    private func reviewContent(_ report: FinancialReviewReport) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                periodHeader(report)
                switch report.state {
                case .emptyLedger:
                    emptyLedgerState
                case .noRecordsInPeriod:
                    noRecordsState(report)
                case .unconvertedOnly:
                    unconvertedOnlyState(report)
                case .singleRecord, .ready:
                    readyContent(report)
                }
                calculationFooter(report)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .refreshable { await load() }
    }

    private func periodHeader(_ report: FinancialReviewReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                monthButton(systemName: "chevron.left", label: "上一个月",
                            identifier: "review.previousMonth", disabled: false) {
                    anchor = anchor.adding(months: -1)
                }
                Button {
                    showMonthPicker = true
                } label: {
                    Text(DateDisplay.monthTitle(anchor))
                        .font(.title2.weight(.bold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.localized("选择月份：\(DateDisplay.monthTitle(anchor))"))
                .accessibilityIdentifier("review.monthTitle")
                monthButton(systemName: "chevron.right", label: "下一个月",
                            identifier: "review.nextMonth", disabled: !canGoNextMonth) {
                    guard canGoNextMonth else { return }
                    anchor = anchor.adding(months: 1)
                }
            }
            HStack(spacing: 8) {
                Text(report.period.isComplete
                     ? L10n.localized("完整月份")
                     : L10n.localized("截至 \(DateDisplay.shortDay(asOf))"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(report.period.isComplete ? Color.secondary : Color.orange)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background((report.period.isComplete ? Color.secondary : Color.orange).opacity(0.12),
                                in: Capsule())
                    .accessibilityIdentifier("review.periodStatus")
                Spacer(minLength: 4)
                if !isViewingCurrentMonth {
                    Button("回到本月") {
                        anchor = currentMonth
                    }
                    .font(.caption.weight(.semibold))
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("review.currentMonth")
                }
            }
            if report.period.isComplete == false {
                incompleteNotice
            }
            if router.reviewAmountsHidden {
                Label("金额已隐藏。点右上角的按钮可显示。", systemImage: "eye.slash")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("review.privacy.banner")
            }
        }
    }

    private func monthButton(systemName: String, label: String, identifier: String,
                             disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .background(Color(uiColor: .secondarySystemBackground), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    private var incompleteNotice: some View {
        VStack(alignment: .leading, spacing: 4) {
            InlineNotice(icon: "calendar.badge.clock",
                         text: "截至 \(DateDisplay.shortDay(asOf))，本月尚未结束", tint: .orange)
            Text("这里只展示至今的累计，不与完整月份比较。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
        }
        .accessibilityIdentifier("review.incompleteNotice")
    }

    private var emptyLedgerState: some View {
        VStack(alignment: .leading, spacing: 8) {
            EmptyStateView(
                icon: "book.closed",
                title: "还没有账单",
                message: "开始记下第一笔收支，之后就能在这里查看每月回顾。",
                actionTitle: "记一笔",
                action: { router.openNewEntry() }
            )
            if !isViewingCurrentMonth {
                Button("查看本月") { anchor = currentMonth }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("review.empty.viewCurrentMonth")
            }
        }
    }

    private func noRecordsState(_ report: FinancialReviewReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            EmptyStateView(
                icon: "calendar",
                title: "\(DateDisplay.monthTitle(anchor)) 还没有账单",
                message: "可以切换到其他月份，或记一笔后再回来查看。",
                actionTitle: "记一笔",
                action: { router.openNewEntry() }
            )
            if !isViewingCurrentMonth {
                Button("查看本月") { anchor = currentMonth }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("review.noRecords.viewCurrentMonth")
            }
        }
    }

    private func unconvertedOnlyState(_ report: FinancialReviewReport) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("本月账单均未完成货币换算")
                    .font(.headline)
                    .accessibilityIdentifier("review.state.unconvertedOnly")
                Text("这些账单暂未计入统计。补充汇率或编辑账单后，金额才会进入月度回顾。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            UnconvertedCurrencySummary(buckets: report.unconverted,
                                       amountHidden: router.reviewAmountsHidden)
        }
    }

    @ViewBuilder
    private func readyContent(_ report: FinancialReviewReport) -> some View {
        insightSection(report)
        summarySection(report)
        if case .analysis = report.changeInsight {
            changeSourcesSection(report)
        }
        streakSection(report)
        if !report.unconverted.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("本月未换算账单")
                    .font(.subheadline.weight(.semibold))
                UnconvertedCurrencySummary(buckets: report.unconverted,
                                           amountHidden: router.reviewAmountsHidden)
            }
        }
    }

    private func calculationFooter(_ report: FinancialReviewReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if report.state == .ready || report.state == .singleRecord || report.state == .unconvertedOnly {
                Text(L10n.localized("统计范围：按已换算为 \(report.baseCurrency) 的账单统计；未换算账单单独列示，不计入合计。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("账面结余 = 收入 − 支出，不代表资产、存款或可支配余额。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("计算在本机完成，不上传账本。")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.top, 6)
    }

    // MARK: - Insight

    private func insightSection(_ report: FinancialReviewReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("本月变化")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            switch report.changeInsight {
            case .analysis(let analysis):
                Text(headlineText(analysis))
                    .font(.title3.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("review.insight.headline")
                let fragments = insightFragments(analysis)
                if !fragments.isEmpty {
                    Text(fragments.joined(separator: " "))
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("review.insight.summary")
                }
                insightActions(analysis)
                if mainEvidenceExpanded {
                    evidenceView(report, analysis: analysis)
                }
            case .unavailable(let reason):
                Text(unavailableText(reason))
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("review.insight.unavailable")
                if reason == .comparisonUnavailable(.previousPeriodUnconvertedOnly),
                   !report.previousUnconverted.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("上月的未换算账单")
                            .font(.subheadline.weight(.semibold))
                        UnconvertedCurrencySummary(buckets: report.previousUnconverted,
                                                   amountHidden: router.reviewAmountsHidden)
                    }
                }
            }
        }
    }

    private func headlineText(_ analysis: FinancialReviewChangeAnalysis) -> String {
        let hidden = router.reviewAmountsHidden
        switch analysis.kind {
        case .increase:
            return L10n.localized("本月支出比上月增加 \(AmountPrivacy.currency(analysis.deltaMinor, hidden: hidden))")
        case .decrease:
            return L10n.localized("本月支出比上月减少 \(AmountPrivacy.currency(-analysis.deltaMinor, hidden: hidden))")
        case .structureChange:
            return L10n.localized("本月支出与上月持平，但支出构成有变化")
        case .noChange:
            return L10n.localized("本月支出与上月持平")
        }
    }

    private func insightFragments(_ analysis: FinancialReviewChangeAnalysis) -> [String] {
        let hidden = router.reviewAmountsHidden
        var fragments: [String] = []
        if !analysis.leadingChanges.isEmpty {
            let list = changeList(analysis.leadingChanges, hidden: hidden)
            switch analysis.kind {
            case .increase:
                fragments.append(L10n.localized("增长主要来自：\(list)。"))
            case .decrease:
                fragments.append(L10n.localized("减少主要来自：\(list)。"))
            case .structureChange:
                fragments.append(L10n.localized("主要变化：\(list)。"))
            case .noChange:
                break
            }
        }
        if !analysis.offsettingChanges.isEmpty {
            fragments.append(L10n.localized("反向变化：\(changeList(analysis.offsettingChanges, hidden: hidden))。"))
        }
        if analysis.otherNetDeltaMinor != 0 {
            fragments.append(L10n.localized("其余分类合计 \(AmountPrivacy.delta(analysis.otherNetDeltaMinor, hidden: hidden))。"))
        }
        if analysis.kind == .noChange {
            fragments.append(L10n.localized("各分类支出与上月相同。"))
        }
        return fragments
    }

    private func changeList(_ changes: [FinancialReviewCategoryChange], hidden: Bool) -> String {
        changes.map { change in
            "\(change.category.displayName) \(AmountPrivacy.delta(change.deltaMinor, hidden: hidden))"
        }.joined(separator: L10n.localized("、"))
    }

    private func unavailableText(_ reason: FinancialReviewChangeUnavailableReason) -> String {
        switch reason {
        case .noCurrentEligibleExpenseRecords:
            return L10n.localized("本月没有可计入的支出，暂时无法查看支出变化。")
        case .comparisonUnavailable(let comparisonReason):
            switch comparisonReason {
            case .currentPeriodIncomplete:
                return L10n.localized("本月尚未结束，暂不比较。")
            case .noCurrentEligibleRecords:
                return L10n.localized("本月没有可计入的支出，暂时无法查看支出变化。")
            case .noPreviousEligibleRecords:
                return L10n.localized("上月暂无账单，暂时无法比较。")
            case .previousPeriodUnconvertedOnly:
                return L10n.localized("上月账单均未完成货币换算，暂时无法比较。")
            case .insufficientLedgerHistory:
                return L10n.localized("账本记录还不够早，暂时无法与上月比较。")
            }
        }
    }

    // MARK: - Evidence

    @ViewBuilder
    private func insightActions(_ analysis: FinancialReviewChangeAnalysis) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 16))
        layout {
            if let target = analysis.leadingChanges.first ?? analysis.changedCategories.first {
                Button {
                    openBills(
                        context: .comparison(
                            category: target.category,
                            current: target.currentBillsQuery,
                            previous: target.previousBillsQuery
                        ),
                        focusKey: "review.insight.relatedBills"
                    )
                } label: {
                    Text("查看相关账单")
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("review.insight.relatedBills")
                .accessibilityFocused($focusedControl, equals: "review.insight.relatedBills")
            }
            Button {
                mainEvidenceExpanded.toggle()
            } label: {
                HStack(spacing: 4) {
                    Text(mainEvidenceExpanded ? "收起计算依据" : "查看计算依据")
                    Image(systemName: mainEvidenceExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("review.main.evidenceToggle")
            .accessibilityValue(mainEvidenceExpanded ? "已展开" : "已收起")
            .accessibilityFocused($focusedControl, equals: "review.main.evidenceToggle")
        }
    }

    private func basisTotalText(_ analysis: FinancialReviewChangeAnalysis, hidden: Bool) -> String {
        var text = L10n.localized("上期 \(AmountPrivacy.currency(analysis.previousExpenseMinor, hidden: hidden)) → 本期 \(AmountPrivacy.currency(analysis.currentExpenseMinor, hidden: hidden))；变化 \(AmountPrivacy.delta(analysis.deltaMinor, hidden: hidden))")
        if let rate = AmountPrivacy.percent(analysis.changeRate, hidden: hidden) {
            text += " (\(rate))"
        }
        return text
    }

    private func amountRangeText(_ change: FinancialReviewCategoryChange, hidden: Bool) -> String {
        var text = L10n.localized("本期 \(AmountPrivacy.currency(change.currentAmountMinor, hidden: hidden)) · 上期 \(AmountPrivacy.currency(change.previousAmountMinor, hidden: hidden))")
        if let rate = AmountPrivacy.percent(change.changeRate, hidden: hidden) {
            text += " · \(rate)"
        }
        return text
    }

    private func evidenceView(_ report: FinancialReviewReport,
                              analysis: FinancialReviewChangeAnalysis) -> some View {
        let hidden = router.reviewAmountsHidden
        return VStack(alignment: .leading, spacing: 12) {
            Text("计算依据")
                .font(.headline)
                .accessibilityIdentifier("review.basis.title")
            Text(basisTotalText(analysis, hidden: hidden))
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("review.basis.total")
            Text("变化 = 本期 − 上期；变化率 = 变化 ÷ 上期 × 100（仅两期计入金额都大于 0 时显示）。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if !analysis.leadingChanges.isEmpty {
                Text(L10n.localized("主要变化分类：\(changeList(analysis.leadingChanges, hidden: hidden))"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !analysis.offsettingChanges.isEmpty {
                Text(L10n.localized("抵消分类：\(changeList(analysis.offsettingChanges, hidden: hidden))"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Divider()
            if analysis.changedCategories.isEmpty {
                Text("各分类支出与上月相同。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(analysis.changedCategories) { change in
                        evidenceCategoryRow(change, analysis: analysis, hidden: hidden)
                        if change.id != analysis.changedCategories.last?.id {
                            Divider()
                        }
                    }
                }
            }
            Text(L10n.localized("其他分类净变化 \(AmountPrivacy.delta(analysis.otherNetDeltaMinor, hidden: hidden))"))
                .font(.footnote.weight(.semibold))
                .accessibilityIdentifier("review.basis.otherNet")
            Divider()
            Text("笔数口径")
                .font(.subheadline.weight(.semibold))
            LazyVGrid(columns: countColumns, alignment: .leading, spacing: 10) {
                countCell("全部账单", report.totals.allRecordCount, id: "review.basis.allCount")
                countCell("计入统计", report.totals.includedRecordCount, id: "review.basis.includedCount")
                countCell("支出", report.totals.expenseCount, id: "review.basis.expenseCount")
                countCell("收入", report.totals.incomeCount, id: "review.basis.incomeCount")
            }
            if report.totals.unconvertedCount > 0 {
                Text(L10n.localized("未换算 \(report.totals.unconvertedCount) 笔，未计入以上合计。"))
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            Text("不设最低金额；按两期实际金额直接比较，即使只差 1 个最小货币单位也会显示。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let comparison = report.comparison, !comparison.previousUnconverted.isEmpty {
                Text(L10n.localized("上期另有 \(comparison.previousTotals.unconvertedCount) 笔未换算账单，未计入比较。"))
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                UnconvertedCurrencySummary(buckets: comparison.previousUnconverted,
                                           amountHidden: hidden)
            }
            if !report.unconverted.isEmpty {
                Text("本期未换算账单只按原币种列示，不计入收入、支出、变化或占比。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func evidenceCategoryRow(_ change: FinancialReviewCategoryChange,
                                     analysis: FinancialReviewChangeAnalysis,
                                     hidden: Bool) -> some View {
        let isLeading = analysis.leadingChanges.contains { $0.id == change.id }
        let isOffsetting = analysis.offsettingChanges.contains { $0.id == change.id }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(change.category.displayName)
                    .font(.subheadline.weight(.medium))
                if isLeading {
                    tagText("主要变化")
                } else if isOffsetting {
                    tagText("抵消因素")
                }
                Spacer(minLength: 6)
                Text(AmountPrivacy.delta(change.deltaMinor, hidden: hidden))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
            Text(amountRangeText(change, hidden: hidden))
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Text(L10n.localized("本期 \(change.currentCount) 笔 · 上期 \(change.previousCount) 笔"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Button("查看账单") {
                    openBills(
                        context: .comparison(category: change.category,
                                             current: change.currentBillsQuery,
                                             previous: change.previousBillsQuery),
                        focusKey: "review.basis.bills.\(change.id)"
                    )
                }
                .font(.caption.weight(.semibold))
                .frame(minHeight: 32)
                .accessibilityIdentifier("review.basis.bills.\(change.id)")
            }
        }
        .padding(.vertical, 8)
    }

    private func tagText(_ key: String) -> some View {
        Text(L10n.localized(key))
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.accentColor.opacity(0.10), in: Capsule())
    }

    private func countCell(_ key: String, _ value: Int, id: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(L10n.localized(key))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(verbatim: "\(value)")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    private var countColumns: [GridItem] {
        if dynamicTypeSize.isAccessibilitySize {
            return [GridItem(.flexible()), GridItem(.flexible())]
        }
        return Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
    }

    // MARK: - Summary

    private func summarySection(_ report: FinancialReviewReport) -> some View {
        let hidden = router.reviewAmountsHidden
        return VStack(alignment: .leading, spacing: 10) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    summaryCell(title: "收入",
                                value: AmountPrivacy.currency(report.totals.incomeMinor, hidden: hidden),
                                hidden: hidden, identifier: "review.summary.income")
                    summaryCell(title: "支出",
                                value: AmountPrivacy.expense(report.totals.expenseMinor, hidden: hidden),
                                hidden: hidden, identifier: "review.summary.expense")
                    summaryCell(title: "账面结余",
                                value: AmountPrivacy.currency(report.totals.netMinor, hidden: hidden),
                                hidden: hidden, identifier: "review.summary.net")
                }
            } else {
                HStack(alignment: .top, spacing: 8) {
                    summaryCell(title: "收入",
                                value: AmountPrivacy.currency(report.totals.incomeMinor, hidden: hidden),
                                hidden: hidden, identifier: "review.summary.income")
                    summaryCell(title: "支出",
                                value: AmountPrivacy.expense(report.totals.expenseMinor, hidden: hidden),
                                hidden: hidden, identifier: "review.summary.expense")
                    summaryCell(title: "账面结余",
                                value: AmountPrivacy.currency(report.totals.netMinor, hidden: hidden),
                                hidden: hidden, identifier: "review.summary.net")
                }
            }
            Divider()
            Text(L10n.localized("\(report.totals.expenseCount) 笔计入支出 · \(report.totals.includedRecordDayCount) 天有账单"))
                .font(.subheadline)
                .accessibilityIdentifier("review.summary.counts")
            Text(L10n.localized("统计范围：按已换算为 \(report.baseCurrency) 的账单统计；未换算账单单独列示，不计入合计。"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("review.summary.scope")
        }
    }

    private func summaryCell(title: String, value: String, hidden: Bool,
                             identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.localized(title))
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 0.45 : 0.55)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hidden
                            ? L10n.localized("\(title)，金额已隐藏")
                            : L10n.localized("\(title)，\(value)"))
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Change sources

    private func changeSourcesSection(_ report: FinancialReviewReport) -> some View {
        let hidden = router.reviewAmountsHidden
        guard case .analysis(let analysis) = report.changeInsight else { return AnyView(EmptyView()) }
        let changed = analysis.changedCategories
        let shown = Array(changed.prefix(4))
        return AnyView(
            VStack(alignment: .leading, spacing: 8) {
                Text("变化来源")
                    .font(.headline)
                if changed.isEmpty {
                    Text("各分类支出与上月相同。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text("按绝对变化金额排序；打开分类可查看本期与上期账单。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 0) {
                        ForEach(shown) { change in
                            sourceRow(change, hidden: hidden)
                            if change.id != shown.last?.id {
                                Divider()
                            }
                        }
                    }
                    if changed.count > shown.count {
                        Text(L10n.localized("还有 \(changed.count - shown.count) 个分类，展开计算依据查看。"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        )
    }

    private func sourceRow(_ change: FinancialReviewCategoryChange, hidden: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            CategoryIcon(category: change.category, size: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(change.category.displayName)
                    .font(.body.weight(.medium))
                Text(amountRangeText(change, hidden: hidden))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(L10n.localized("本期 \(change.currentCount) 笔 · 上期 \(change.previousCount) 笔"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 4) {
                Text(AmountPrivacy.delta(change.deltaMinor, hidden: hidden))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                Button("查看账单") {
                    openBills(
                        context: .comparison(category: change.category,
                                             current: change.currentBillsQuery,
                                             previous: change.previousBillsQuery),
                        focusKey: "review.source.bills.\(change.id)"
                    )
                }
                .font(.caption.weight(.semibold))
                .frame(minHeight: 32)
                .accessibilityIdentifier("review.source.bills.\(change.id)")
                .accessibilityFocused($focusedControl, equals: "review.source.bills.\(change.id)")
            }
        }
        .padding(.vertical, 9)
        .accessibilityElement(children: .contain)
    }

    // MARK: - Streak

    @ViewBuilder
    private func streakSection(_ report: FinancialReviewReport) -> some View {
        if case .analysis(let analysis) = report.streakInsight {
            let hidden = router.reviewAmountsHidden
            let first = analysis.months.first
            let last = analysis.months.last
            VStack(alignment: .leading, spacing: 10) {
                Text("持续变化")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(analysis.direction == .decrease
                     ? L10n.localized("\(analysis.category.displayName)支出连续 \(analysis.changeCount) 次环比下降")
                     : L10n.localized("\(analysis.category.displayName)支出连续 \(analysis.changeCount) 次环比上升"))
                    .font(.title3.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("review.streak.headline")
                if let first, let last {
                    Text(streakRangeText(analysis: analysis, first: first, last: last, hidden: hidden))
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(L10n.localized("\(analysis.consecutiveMonthCount) 个完整月 · \(analysis.changeCount) 次环比变化"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                VStack(spacing: 0) {
                    ForEach(Array(analysis.months.enumerated()), id: \.element.month) { index, month in
                        streakMonthRow(analysis: analysis, month: month,
                                       index: index, hidden: hidden)
                        if index < analysis.months.count - 1 { Divider() }
                    }
                }
                Button {
                    streakEvidenceExpanded.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Text(streakEvidenceExpanded ? "收起计算依据" : "查看计算依据")
                        Image(systemName: streakEvidenceExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption.weight(.semibold))
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("review.streak.evidenceToggle")
                .accessibilityValue(streakEvidenceExpanded ? "已展开" : "已收起")
                if streakEvidenceExpanded {
                    Text("四个连续完整自然月，每个月该分类都有计入支出，金额逐月严格变化；缺少任何一个月就不会生成，也不会补零。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(12)
                        .background(Color(uiColor: .secondarySystemBackground),
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .accessibilityIdentifier("review.streak.basis")
                }
            }
            .padding(14)
            .background(Color.ledgerHeroSurface,
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func streakRangeText(analysis: FinancialReviewStreakAnalysis,
                                 first: FinancialReviewStreakMonth,
                                 last: FinancialReviewStreakMonth,
                                 hidden: Bool) -> String {
        let start = DateDisplay.monthTitle(first.month)
        let end = DateDisplay.monthTitle(last.month)
        let firstAmount = AmountPrivacy.currency(first.amountMinor, hidden: hidden)
        let lastAmount = AmountPrivacy.currency(last.amountMinor, hidden: hidden)
        if analysis.direction == .decrease {
            return L10n.localized("\(start) 至 \(end)，从 \(firstAmount) 降至 \(lastAmount)。")
        }
        return L10n.localized("\(start) 至 \(end)，从 \(firstAmount) 升至 \(lastAmount)。")
    }

    private func streakMonthRow(analysis: FinancialReviewStreakAnalysis,
                                month: FinancialReviewStreakMonth,
                                index: Int,
                                hidden: Bool) -> some View {
        let focusKey = "review.streak.month.\(month.month.string)"
        return Button {
            openBills(
                context: .streak(category: analysis.category,
                                 months: analysis.months,
                                 initialMonth: month.month),
                focusKey: focusKey
            )
        } label: {
            HStack(spacing: 10) {
                Text(DateDisplay.monthTitle(month.month))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(AmountPrivacy.currency(month.amountMinor, hidden: hidden))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                Spacer(minLength: 4)
                Text(L10n.localized("\(month.count) 笔"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("查看账单")
                    .font(.caption.weight(.semibold))
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            hidden
            ? L10n.localized("\(DateDisplay.monthTitle(month.month))，\(analysis.category.displayName)，金额已隐藏，\(month.count) 笔，查看账单")
            : L10n.localized("\(DateDisplay.monthTitle(month.month))，\(analysis.category.displayName)，\(AmountPrivacy.currency(month.amountMinor, hidden: false))，\(month.count) 笔，查看账单")
        )
        .accessibilityIdentifier("review.streak.month.\(index)")
        .accessibilityFocused($focusedControl, equals: focusKey)
    }

    // MARK: - Navigation helpers

    private func openBills(context: FinancialReviewBillsContext, focusKey: String) {
        router.reviewReturnFocus = focusKey
        router.pushReviewBills(context)
    }

    // MARK: - Failure

    private func failureView(_ failure: FinancialReviewLoadFailure) -> some View {
        ScrollView {
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 28))
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text(failureTitle(failure))
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text(failureMessage(failure))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    Button("重试") { retry() }
                        .buttonStyle(.borderedProminent)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("review.error.retry")
                    Button("返回") { dismiss() }
                        .buttonStyle(.bordered)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("review.error.back")
                }
                .padding(.top, 6)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.vertical, 60)
        }
    }

    private func failureTitle(_ failure: FinancialReviewLoadFailure) -> String {
        switch failure {
        case .currencySnapshotMismatch:
            return L10n.localized("基准币种数据不一致")
        case .generic:
            return L10n.localized("暂时无法读取月度回顾")
        }
    }

    private func failureMessage(_ failure: FinancialReviewLoadFailure) -> String {
        switch failure {
        case .currencySnapshotMismatch(let count):
            return L10n.localized("有 \(count) 笔账单的基准币种与当前设置不一致。为避免把不同币种金额相加，本次未显示统计，也没有修改任何账单。")
        case .generic:
            return L10n.localized("请稍后重试；如果问题持续，请确认本地账本可用。")
        }
    }
}

/// Typed user-facing failure mapping. No raw SQLite / Swift error text ever
/// reaches the review UI.
enum FinancialReviewLoadFailure: Equatable {
    case currencySnapshotMismatch(Int)
    case generic

    init(error: Error) {
        if let reviewError = error as? FinancialReviewDataError,
           case .currencySnapshotMismatch(let count) = reviewError {
            self = .currencySnapshotMismatch(count)
        } else {
            self = .generic
        }
    }
}

/// Month grid used by the month title button. Only months up to the current
/// natural month are enabled, so the future can never be selected.
struct FinancialReviewMonthPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let current: DateOnly
    let today: DateOnly
    let onSelect: (DateOnly) -> Void

    @State private var year: Int

    private let minimumYear = 1970

    init(current: DateOnly, today: DateOnly, onSelect: @escaping (DateOnly) -> Void) {
        self.current = current
        self.today = today
        self.onSelect = onSelect
        _year = State(initialValue: current.year)
    }

    private var currentMonthStart: DateOnly { today.firstDayOfMonth }
    private var maxYear: Int { today.year }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Button {
                            year = max(minimumYear, year - 1)
                        } label: {
                            Image(systemName: "chevron.left")
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .disabled(year <= minimumYear)
                        .accessibilityLabel("上一年")
                        .accessibilityIdentifier("review.monthPicker.prevYear")
                        Spacer()
                        Text(DateDisplay.yearTitle(year))
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                        Spacer()
                        Button {
                            year = min(maxYear, year + 1)
                        } label: {
                            Image(systemName: "chevron.right")
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .disabled(year >= maxYear)
                        .accessibilityLabel("下一年")
                        .accessibilityIdentifier("review.monthPicker.nextYear")
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3),
                              spacing: 8) {
                        ForEach(1...12, id: \.self) { month in
                            let monthStart = DateOnly(year: year, month: month, day: 1)!
                            let enabled = monthStart <= currentMonthStart
                            Button {
                                onSelect(monthStart)
                                dismiss()
                            } label: {
                                Text(DateDisplay.monthLabel(month))
                                    .font(.body.weight(.medium))
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .background(Color(uiColor: .secondarySystemBackground),
                                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(!enabled)
                            .opacity(enabled ? 1 : 0.35)
                            .accessibilityAddTraits(monthStart == current.firstDayOfMonth ? [.isSelected] : [])
                            .accessibilityIdentifier("review.monthPicker.month.\(month)")
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
            }
            .navigationTitle("选择月份")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                        .accessibilityIdentifier("review.monthPicker.close")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
