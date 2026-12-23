import SwiftUI
import UIKit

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
    let clock: FinancialReviewClock

    @State private var dateState: FinancialReviewDateState
    @State private var report: FinancialReviewReport?
    @State private var isLoading = true
    @State private var loadFailure: FinancialReviewLoadFailure?
    @State private var mainEvidenceExpanded = false
    @State private var streakEvidenceExpanded = false
    @State private var showMonthPicker = false
    @State private var showHelp = false
    @State private var reloadToken = 0
    @State private var hasAppeared = false
    @State private var traceRequestStart: CFAbsoluteTime = 0
    @State private var traceWaitingForContent = false
    @AccessibilityFocusState private var focusedControl: String?

    init(entry: FinancialReviewEntry, clock: FinancialReviewClock = .live) {
        self.entry = entry
        self.clock = clock
        let today = clock.today()
        _dateState = State(initialValue: FinancialReviewDateState(
            anchor: FinancialReviewPeriod.latestCompleteMonth(asOf: today),
            asOf: today
        ))
    }

    private struct LoadKey: Hashable {
        let reviewKey: FinancialReviewRefreshKey
        let reloadToken: Int
    }

    private var loadKey: LoadKey {
        LoadKey(
            reviewKey: FinancialReviewRefreshKey(
                anchor: dateState.anchor, asOf: dateState.asOf,
                baseCurrency: CurrencyCatalog.normalizedCode(app.appSettings.currency),
                dataVersion: app.dataVersion
            ),
            reloadToken: reloadToken
        )
    }

    private var canGoNextMonth: Bool { dateState.anchor < dateState.currentMonth }

    var body: some View {
        Group {
            if isLoading && report == nil {
                LoadingStateView(label: "正在计算月度回顾…")
            } else if let loadFailure, report == nil {
                failureView(loadFailure)
            } else if let report {
                reviewContent(report)
                    .onAppear { recordContentReadyIfNeeded() }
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
            FinancialReviewMonthPickerSheet(current: dateState.anchor, today: dateState.asOf) { selected in
                dateState.anchor = selected
            }
        }
        .sheet(isPresented: $showHelp) {
            NavigationStack {
                HelpCenterView()
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("完成") { showHelp = false }
                                .accessibilityIdentifier("review.help.close")
                        }
                    }
            }
        }
        .task(id: loadKey) { await load() }
        .onChange(of: dateState.anchor) { _, _ in
            mainEvidenceExpanded = false
            streakEvidenceExpanded = false
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            refreshAsOf()
        }
        // No polling: these system notifications cover midnight, timezone/DST
        // changes and significant clock adjustments while the app stays in the
        // foreground. `refreshAsOf` only changes the cutoff, never the month
        // the user selected.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            refreshAsOf()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            refreshAsOf()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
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
        _ = dateState.refresh(asOf: clock.today())
    }

    @MainActor
    private func load() async {
        let requestedAnchor = dateState.anchor
        let requestedAsOf = dateState.asOf
        let key = loadKey
        traceRequestStart = CFAbsoluteTimeGetCurrent()
        traceWaitingForContent = true
        if report?.period.anchor != requestedAnchor { report = nil }
        isLoading = report == nil
        do {
            let loaded = try await FinancialReviewRepository(manager: app.manager)
                .reportAsync(anchor: requestedAnchor, asOf: requestedAsOf)
            guard !Task.isCancelled, loadKey == key else { return }
#if DEBUG
            let stateStart = CFAbsoluteTimeGetCurrent()
#endif
            report = loaded
            loadFailure = nil
            isLoading = false
#if DEBUG
            FinancialReviewTimingRecorder.record(
                "main-state-update",
                milliseconds: (CFAbsoluteTimeGetCurrent() - stateStart) * 1000
            )
#endif
        } catch {
            guard !Task.isCancelled, loadKey == key else { return }
            traceWaitingForContent = false
            report = nil
            loadFailure = FinancialReviewLoadFailure(error: error)
            isLoading = false
        }
    }

    private func recordContentReadyIfNeeded() {
#if DEBUG
        guard traceWaitingForContent else { return }
        traceWaitingForContent = false
        FinancialReviewTimingRecorder.record(
            "content-ready",
            milliseconds: (CFAbsoluteTimeGetCurrent() - traceRequestStart) * 1000
        )
#endif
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
                    dateState.anchor = dateState.anchor.adding(months: -1)
                }
                Button {
                    showMonthPicker = true
                } label: {
                    Text(DateDisplay.monthTitle(dateState.anchor))
                        .font(.title2.weight(.bold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.localized("选择月份：\(DateDisplay.monthTitle(dateState.anchor))"))
                .accessibilityIdentifier("review.monthTitle")
                monthButton(systemName: "chevron.right", label: "下一个月",
                            identifier: "review.nextMonth", disabled: !canGoNextMonth) {
                    guard canGoNextMonth else { return }
                    dateState.anchor = dateState.anchor.adding(months: 1)
                }
            }
            if !report.period.isComplete || !dateState.isViewingCurrentMonth {
                HStack(spacing: 8) {
                    if !report.period.isComplete {
                        Text(L10n.localized("截至 \(DateDisplay.shortDay(dateState.asOf))"))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.orange)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.orange.opacity(0.12), in: Capsule())
                            .accessibilityIdentifier("review.periodStatus")
                    }
                    Spacer(minLength: 4)
                    if !dateState.isViewingCurrentMonth {
                        Button("回到本月") {
                            dateState.anchor = dateState.currentMonth
                        }
                        .font(.caption.weight(.semibold))
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("review.currentMonth")
                    }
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
                         text: "截至 \(DateDisplay.shortDay(dateState.asOf))，本月尚未结束", tint: .orange)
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
            if !dateState.isViewingCurrentMonth {
                Button("查看本月") { dateState.anchor = dateState.currentMonth }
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
                title: "\(DateDisplay.monthTitle(dateState.anchor)) 还没有账单",
                message: "可以切换到其他月份，或记一笔后再回来查看。",
                actionTitle: "记一笔",
                action: { router.openNewEntry() }
            )
            if !dateState.isViewingCurrentMonth {
                Button("查看本月") { dateState.anchor = dateState.currentMonth }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("review.noRecords.viewCurrentMonth")
            }
        }
    }

    private func unconvertedOnlyState(_ report: FinancialReviewReport) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("账单均未完成货币换算")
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
                Text("未换算账单")
                    .font(.subheadline.weight(.semibold))
                UnconvertedCurrencySummary(buckets: report.unconverted,
                                           amountHidden: router.reviewAmountsHidden)
            }
        }
    }

    private func calculationFooter(_ report: FinancialReviewReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if report.state == .ready || report.state == .singleRecord || report.state == .unconvertedOnly {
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
            Text("支出变化")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            switch report.changeInsight {
            case .analysis(let analysis):
                let headline = headlineText(analysis)
                ReviewAmountSentence(headline, font: .title3.weight(.bold), weight: .bold)
                    .accessibilityIdentifier("review.insight.headline")
                let fragments = insightFragments(analysis)
                if !fragments.isEmpty {
                    let summaryText = fragments.joined(separator: " ")
                    ReviewAmountSentence(summaryText)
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
                        Text("上个月的未换算账单")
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
        let previous = dateState.anchor.adding(months: -1)
        let currentTitle = DateDisplay.monthTitle(dateState.anchor)
        let previousTitle = DateDisplay.monthTitle(previous)
        let chinese = L10n.locale.identifier.lowercased().hasPrefix("zh")
        let currentLabel = chinese && dateState.anchor.year == previous.year
            ? DateDisplay.monthLabel(dateState.anchor.month) : currentTitle
        let previousLabel = chinese && dateState.anchor.year == previous.year
            ? DateDisplay.monthLabel(previous.month) : previousTitle
        switch analysis.kind {
        case .increase:
            return L10n.localized("与\(previousLabel)相比，\(currentLabel)支出增加 \(AmountPrivacy.currency(analysis.deltaMinor, hidden: hidden))")
        case .decrease:
            return L10n.localized("与\(previousLabel)相比，\(currentLabel)支出减少 \(AmountPrivacy.currency(-analysis.deltaMinor, hidden: hidden))")
        case .structureChange:
            return L10n.localized("与\(previousLabel)相比，\(currentLabel)支出持平，但构成有变化")
        case .noChange:
            return L10n.localized("与\(previousLabel)相比，\(currentLabel)支出持平")
        }
    }

    private func insightFragments(_ analysis: FinancialReviewChangeAnalysis) -> [String] {
        let hidden = router.reviewAmountsHidden
        var fragments: [String] = []
        if !analysis.leadingChanges.isEmpty {
            let list = changeList(analysis.leadingChanges, hidden: hidden, limit: 2)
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
            fragments.append(L10n.localized("部分变化被抵消：\(changeList(analysis.offsettingChanges, hidden: hidden, limit: 2))。"))
        }
        if analysis.otherNetDeltaMinor != 0 {
            fragments.append(L10n.localized("其余分类合计 \(AmountPrivacy.delta(analysis.otherNetDeltaMinor, hidden: hidden))。"))
        }
        if analysis.kind == .noChange {
            fragments.append(L10n.localized("各分类支出与上个月相同。"))
        }
        return fragments
    }

    private func changeList(_ changes: [FinancialReviewCategoryChange], hidden: Bool,
                            limit: Int? = nil) -> String {
        let shownCount = limit.map { min($0, changes.count) } ?? changes.count
        let shown = changes.prefix(shownCount).map { change in
            "\(change.category.displayName) \(AmountPrivacy.delta(change.deltaMinor, hidden: hidden))"
        }.joined(separator: L10n.localized("、"))
        guard changes.count > shownCount else { return shown }
        return shown + " " + L10n.localized("等 \(changes.count) 个分类")
    }

    private func unavailableText(_ reason: FinancialReviewChangeUnavailableReason) -> String {
        switch reason {
        case .noCurrentEligibleExpenseRecords:
            return L10n.localized("没有可计入的支出，暂时无法查看支出变化。")
        case .comparisonUnavailable(let comparisonReason):
            switch comparisonReason {
            case .currentPeriodIncomplete:
                return L10n.localized("本月尚未结束，暂不比较。")
            case .noCurrentEligibleRecords:
                return L10n.localized("没有可计入的支出，暂时无法查看支出变化。")
            case .noPreviousEligibleRecords:
                return L10n.localized("上个月暂无账单，暂时无法比较。")
            case .previousPeriodUnconvertedOnly:
                return L10n.localized("上个月账单均未完成货币换算，暂时无法比较。")
            case .insufficientLedgerHistory:
                return L10n.localized("账本记录还不够早，暂时无法比较。")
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
        let basisTotal = basisTotalText(analysis, hidden: hidden)
        let otherNet = L10n.localized("其他分类净变化 \(AmountPrivacy.delta(analysis.otherNetDeltaMinor, hidden: hidden))")
        return VStack(alignment: .leading, spacing: 12) {
            Text("计算依据")
                .font(.headline)
                .accessibilityIdentifier("review.basis.title")
            ReviewAmountSentence(basisTotal, font: .subheadline, weight: .semibold)
                .accessibilityIdentifier("review.basis.total")
            Text("变化 = 本期 − 上期；变化率 = 变化 ÷ 上期 × 100（仅两期计入金额都大于 0 时显示）。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if !analysis.leadingChanges.isEmpty {
                let text = L10n.localized("主要变化分类：\(changeList(analysis.leadingChanges, hidden: hidden))")
                ReviewAmountSentence(text, font: .caption)
                    .foregroundStyle(.secondary)
            }
            if !analysis.offsettingChanges.isEmpty {
                let text = L10n.localized("抵消分类：\(changeList(analysis.offsettingChanges, hidden: hidden))")
                ReviewAmountSentence(text, font: .caption)
                    .foregroundStyle(.secondary)
            }
            Divider()
            if analysis.changedCategories.isEmpty {
                Text("各分类支出与上个月相同。")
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
            ReviewAmountSentence(otherNet, font: .footnote, weight: .semibold)
                .accessibilityIdentifier("review.basis.otherNet")
            Divider()
            Text("笔数说明")
                .font(.subheadline.weight(.semibold))
            Text(L10n.localized("计入范围：按已换算为 \(report.baseCurrency) 的账单统计；未换算账单单独列示，不计入合计。"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ReviewAdaptiveGridLayout(maxColumns: 4, columnSpacing: 8, rowSpacing: 10) {
                countCell("全部记录", report.totals.allRecordCount, id: "review.basis.allCount")
                countCell("已计入", report.totals.includedRecordCount, id: "review.basis.includedCount")
                countCell("支出", report.totals.expenseCount, id: "review.basis.expenseCount")
                countCell("收入", report.totals.incomeCount, id: "review.basis.incomeCount")
            }
            if report.totals.unconvertedCount > 0 {
                Text(L10n.localized("未换算 \(report.totals.unconvertedCount) 笔，未计入以上合计。"))
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            Text("变化按两期实际金额直接比较。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let comparison = report.comparison, !comparison.previousUnconverted.isEmpty {
                Text(L10n.localized("上个月另有 \(comparison.previousTotals.unconvertedCount) 笔未换算账单，未计入比较。"))
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                UnconvertedCurrencySummary(buckets: comparison.previousUnconverted,
                                           amountHidden: hidden)
            }
            if !report.unconverted.isEmpty {
                Text("未换算账单按原币种单独列出，不计入收入、支出、变化或占比。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("查看完整统计说明") { showHelp = true }
                .font(.caption.weight(.semibold))
                .frame(minHeight: 44)
                .accessibilityIdentifier("review.help.statistics")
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
        let delta = AmountPrivacy.delta(change.deltaMinor, hidden: hidden)
        let range = amountRangeText(change, hidden: hidden)
        let counts = L10n.localized("本期 \(change.currentCount) 笔 · 上期 \(change.previousCount) 笔")
        return VStack(alignment: .leading, spacing: 4) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(change.category.displayName)
                            .font(.subheadline.weight(.medium))
                        if isLeading { tagText("主要变化") }
                        else if isOffsetting { tagText("抵消因素") }
                    }
                    ReviewAmountSentence(delta, font: .subheadline, weight: .semibold)
                }
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text(change.category.displayName)
                        .font(.subheadline.weight(.medium))
                    if isLeading {
                        tagText("主要变化")
                    } else if isOffsetting {
                        tagText("抵消因素")
                    }
                    Spacer(minLength: 6)
                    ReviewAmountSentence(delta, font: .subheadline, weight: .semibold)
                }
            }
            ReviewAmountSentence(range, font: .caption)
                .foregroundStyle(.secondary)
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    Text(counts)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    evidenceBillsButton(change)
                }
            } else {
                HStack(spacing: 8) {
                    Text(counts)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    evidenceBillsButton(change)
                }
            }
        }
        .padding(.vertical, 8)
    }

    private func evidenceBillsButton(_ change: FinancialReviewCategoryChange) -> some View {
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
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: "\(value)")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    // MARK: - Summary

    private func summarySection(_ report: FinancialReviewReport) -> some View {
        let hidden = router.reviewAmountsHidden
        return VStack(alignment: .leading, spacing: 10) {
            ReviewAdaptiveGridLayout(maxColumns: 3, columnSpacing: 8, rowSpacing: 12) {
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
            Divider()
            Text(L10n.localized("共 \(report.totals.expenseCount) 笔支出 · 记录覆盖 \(report.totals.includedRecordDayCount) 天"))
                .font(.subheadline)
                .accessibilityIdentifier("review.summary.counts")
        }
    }

    private func summaryCell(title: String, value: String, hidden: Bool,
                             identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.localized(title))
                .font(.caption)
                .foregroundStyle(.secondary)
            ReviewAmountText(value, font: .headline, weight: .semibold)
                .accessibilityHidden(true)
        }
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
                    Text("各分类支出与上个月相同。")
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
        let range = amountRangeText(change, hidden: hidden)
        let counts = L10n.localized("本期 \(change.currentCount) 笔 · 上期 \(change.previousCount) 笔")
        let delta = AmountPrivacy.delta(change.deltaMinor, hidden: hidden)
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .top, spacing: 10) {
                        CategoryIcon(category: change.category, size: 38)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(change.category.displayName)
                                .font(.body.weight(.medium))
                            ReviewAmountSentence(range, font: .caption)
                                .foregroundStyle(.secondary)
                            Text(counts).font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    ReviewAmountSentence(delta, font: .subheadline, weight: .semibold)
                    sourceBillsButton(change)
                }
            } else {
                HStack(alignment: .top, spacing: 10) {
                    CategoryIcon(category: change.category, size: 38)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(change.category.displayName)
                            .font(.body.weight(.medium))
                        ReviewAmountSentence(range, font: .caption)
                            .foregroundStyle(.secondary)
                        Text(counts).font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 6)
                    VStack(alignment: .trailing, spacing: 4) {
                        ReviewAmountSentence(delta, font: .subheadline, weight: .semibold)
                        sourceBillsButton(change)
                    }
                }
            }
        }
        .padding(.vertical, 9)
        .accessibilityElement(children: .contain)
    }

    private func sourceBillsButton(_ change: FinancialReviewCategoryChange) -> some View {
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
                    let range = streakRangeText(analysis: analysis, first: first, last: last, hidden: hidden)
                    ReviewAmountSentence(range)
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
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 3) {
                    Text(DateDisplay.monthTitle(month.month))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    ReviewAmountText(AmountPrivacy.currency(month.amountMinor, hidden: hidden),
                                     font: .subheadline, weight: .semibold)
                    HStack(spacing: 6) {
                        Text(L10n.localized("\(month.count) 笔"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 4)
                        Text("查看账单")
                            .font(.caption.weight(.semibold))
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            } else {
                HStack(spacing: 10) {
                    Text(DateDisplay.monthTitle(month.month))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    ReviewAmountText(AmountPrivacy.currency(month.amountMinor, hidden: hidden),
                                     font: .subheadline, weight: .semibold)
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
