import SwiftUI

/// Shared range navigator used on 明细 / 搜索 / 图表. It owns only presentation;
/// the resolved dates come from TimeRangeSelection and AnalyticsPeriod.
struct TimeRangeBar: View {
    @Binding var selection: TimeRangeSelection
    let allStart: DateOnly?
    let allEnd: DateOnly?
    var allowedKinds: [StatisticsPeriodKind] = StatisticsPeriodKind.allCases
    /// Cap on the explicit span buttons in the compact strip. Remaining allowed
    /// kinds stay in the overflow menu so 明细 and 图表 show the same date
    /// control instead of letting a wider layout add an extra 更多.
    var quickVisibleLimit: Int? = nil
    var titleIdentifier: String = "timeRange.title"
    var previousIdentifier: String = "timeRange.previous"
    var nextIdentifier: String = "timeRange.next"

    @State private var pickerRequest: RangePickerRequest?

    private struct RangePickerRequest: Identifiable {
        let id = UUID()
        let initialKind: StatisticsPeriodKind?
    }

    private var canShift: Bool {
        switch selection.kind {
        case .year, .quarter, .month, .week, .day: true
        case .all, .custom: false
        }
    }

    var body: some View {
        HStack(spacing: 2) {
            Button { shift(-1) } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 32, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canShift)
            .opacity(canShift ? 1 : 0.25)
            .accessibilityLabel("上一周期")
            .accessibilityIdentifier(previousIdentifier)

            Button {
                pickerRequest = RangePickerRequest(initialKind: nil)
            } label: {
                HStack(spacing: 4) {
                    Text(selection.title(allStart: allStart, allEnd: allEnd))
                        .font(.title3.bold())
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("选择时间范围，当前 \(selection.title(allStart: allStart, allEnd: allEnd))")
            .accessibilityIdentifier(titleIdentifier)
            .layoutPriority(1)

            Button { shift(1) } label: {
                Image(systemName: "chevron.right")
                    .frame(width: 32, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canShift)
            .opacity(canShift ? 1 : 0.25)
            .accessibilityLabel("下一周期")
            .accessibilityIdentifier(nextIdentifier)

            adaptiveSpanSwitch
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(item: $pickerRequest) { request in
            TimeRangePickerSheet(selection: selection, allStart: allStart, allEnd: allEnd,
                                 allowedKinds: allowedKinds,
                                 initialKind: request.initialKind) { selected in
                selection = selected
            }
        }
    }

    /// Shows as many span shortcuts as fit within the optional cap, with the
    /// rest in an overflow menu. `ViewThatFits` still adapts to the available
    /// width; 明细 and 图表 use the same cap so their date strip cannot diverge.
    private var adaptiveSpanSwitch: some View {
        let visibleLimit = max(0, min(allowedKinds.count, quickVisibleLimit ?? allowedKinds.count))
        let variants = Array((0...visibleLimit).reversed())
        return ViewThatFits(in: .horizontal) {
            ForEach(variants, id: \.self) { visibleCount in
                spanRow(visibleCount: visibleCount)
            }
        }
    }

    private func spanRow(visibleCount: Int) -> some View {
        let visible = Array(allowedKinds.prefix(visibleCount))
        let hidden = Array(allowedKinds.dropFirst(visibleCount))
        return HStack(spacing: 0) {
            ForEach(visible) { kind in
                quickSpanButton(kind)
            }
            if !hidden.isEmpty {
                overflowSpanMenu(hidden)
            }
        }
        .padding(2)
        .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
        .fixedSize(horizontal: true, vertical: false)
    }

    private func quickSpanButton(_ kind: StatisticsPeriodKind) -> some View {
        let selected = selection.kind == kind
        return Button {
            selectQuickKind(kind)
        } label: {
            Text(kind.title)
                .font(.caption.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                .padding(.horizontal, 7)
                .frame(minHeight: 30)
                .background(selected ? Color.accentColor.opacity(0.13) : Color.clear,
                            in: Capsule())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("时间跨度，当前\(kind.title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("timeRange.quick.\(kind.rawValue)")
    }

    private func overflowSpanMenu(_ hidden: [StatisticsPeriodKind]) -> some View {
        let selectionIsHidden = hidden.contains(selection.kind)
        return Menu {
            ForEach(hidden) { kind in
                Button {
                    selectQuickKind(kind)
                } label: {
                    if kind == selection.kind {
                        Label(optionTitle(kind), systemImage: "checkmark")
                    } else {
                        Text(optionTitle(kind))
                    }
                }
                .accessibilityIdentifier("timeRange.quick.\(kind.rawValue)")
            }
        } label: {
            HStack(spacing: 2) {
                Text(selectionIsHidden ? selection.kind.title : L10n.localized("更多"))
                    .font(.caption.weight(selectionIsHidden ? .semibold : .regular))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(selectionIsHidden ? Color.accentColor : Color.secondary)
            .padding(.horizontal, 7)
            .frame(minHeight: 30)
            .background(selectionIsHidden ? Color.accentColor.opacity(0.13) : Color.clear,
                        in: Capsule())
            .contentShape(Rectangle())
        }
        .accessibilityLabel("更多时间跨度，当前\(selection.kind.title)")
        .accessibilityIdentifier("timeRange.quickMenu")
    }

    private func selectQuickKind(_ kind: StatisticsPeriodKind) {
        guard allowedKinds.contains(kind) else { return }
        if kind == .custom {
            pickerRequest = RangePickerRequest(initialKind: .custom)
            return
        }
        selection = selection.changingKind(to: kind, allStart: allStart, allEnd: allEnd)
    }

    private func optionTitle(_ kind: StatisticsPeriodKind) -> String {
        switch kind {
        case .all: L10n.localized("全部时间")
        case .year: L10n.localized("按年")
        case .quarter: L10n.localized("按季度")
        case .month: L10n.localized("按月")
        case .week: L10n.localized("按周")
        case .day: L10n.localized("按日")
        case .custom: L10n.localized("自定义日期")
        }
    }

    private func shift(_ step: Int) {
        guard canShift else { return }
        selection = selection.shifted(by: step, allStart: allStart, allEnd: allEnd)
    }
}

/// Shared time-range picker. 明细 restricts the choices to 年/季度/月/周/自定义;
/// 搜索 and 图表 keep their additional legacy choices.
struct TimeRangePickerSheet: View {
    @Environment(\.dismiss) private var dismiss

    let allStart: DateOnly?
    let allEnd: DateOnly?
    let allowedKinds: [StatisticsPeriodKind]
    let onSelect: (TimeRangeSelection) -> Void

    @State private var draft: TimeRangeSelection
    @State private var editingCustomDate: CustomDateEdge?

    private enum CustomDateEdge: String, Identifiable {
        case start, end
        var id: String { rawValue }
        var title: String { self == .start ? L10n.localized("开始日期") : L10n.localized("结束日期") }
    }

    init(selection: TimeRangeSelection, allStart: DateOnly? = nil, allEnd: DateOnly? = nil,
         allowedKinds: [StatisticsPeriodKind] = StatisticsPeriodKind.allCases,
         initialKind: StatisticsPeriodKind? = nil,
         onSelect: @escaping (TimeRangeSelection) -> Void) {
        self.allStart = allStart
        self.allEnd = allEnd
        self.allowedKinds = allowedKinds
        self.onSelect = onSelect
        // A quick-span request may open the sheet already positioned on the
        // custom screen; it must not apply a range until the user confirms.
        let initial = initialKind.map {
            selection.changingKind(to: $0, allStart: allStart, allEnd: allEnd)
        } ?? selection
        _draft = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("时间范围") {
                    ForEach(allowedKinds) { kind in
                        kindRow(kind)
                    }
                }

                if draft.kind == .custom {
                    Section {
                        dateRow("开始日期", date: draft.customStart, edge: .start)
                        dateRow("结束日期", date: draft.customEnd, edge: .end)
                    } header: {
                        Text("自定义起止日期")
                    } footer: {
                        if hasInvalidCustomRange {
                            Text("开始日期不能晚于结束日期，请调整开始或结束日期。")
                                .foregroundStyle(.red)
                        } else {
                            Text("开始和结束日期当天都包含在范围内。")
                        }
                    }
                } else if draft.kind != .all {
                    Section {
                        DatePicker("选择所在周期", selection: anchorBinding, displayedComponents: .date)
                            .environment(\.locale, Locale(identifier: "zh_CN"))
                    } header: {
                        Text("参考日期")
                    } footer: {
                        Text("年、季度、月、周按参考日期所在周期计算；每周从周一开始。")
                    }
                }
            }
            .navigationTitle("选择时间范围")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("确认") { apply() }
                        .fontWeight(.semibold)
                        .disabled(hasInvalidCustomRange)
                        .accessibilityIdentifier("timeRange.apply")
                }
            }
            .sheet(item: $editingCustomDate) { edge in
                WheelDatePickerSheet(
                    current: edge == .start ? draft.customStart : draft.customEnd,
                    title: edge.title,
                    confirmIdentifier: "timeRange.custom.\(edge.rawValue).confirm",
                    wheelPrefix: "timeRange.custom.\(edge.rawValue)"
                ) { selected in
                    if edge == .start { draft.customStart = selected } else { draft.customEnd = selected }
                }
            }
        }
        .presentationDetents([.large])
    }

    private func kindRow(_ kind: StatisticsPeriodKind) -> some View {
        let selected = draft.kind == kind
        return Button {
            select(kind)
        } label: {
            HStack {
                Text(optionTitle(kind))
                    .foregroundStyle(.primary)
                Spacer()
                if selected {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("timeRange.kind.\(kind.rawValue)")
    }

    private func dateRow(_ title: String, date: DateOnly, edge: CustomDateEdge) -> some View {
        Button {
            editingCustomDate = edge
        } label: {
            HStack(spacing: 8) {
                Text(L10n.localized(title))
                    .foregroundStyle(.primary)
                Spacer()
                Text(date.string)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) \(date.string)")
        .accessibilityIdentifier("timeRange.custom.\(edge.rawValue)")
    }

    private var hasInvalidCustomRange: Bool {
        draft.kind == .custom && draft.customStart > draft.customEnd
    }

    private var anchorBinding: Binding<Date> {
        Binding(get: { draft.anchor.date }, set: { draft.anchor = DateOnly(date: $0) })
    }

    private func optionTitle(_ kind: StatisticsPeriodKind) -> String {
        switch kind {
        case .all: L10n.localized("全部时间")
        case .year: L10n.localized("按年")
        case .quarter: L10n.localized("按季度")
        case .month: L10n.localized("按月")
        case .week: L10n.localized("按周")
        case .day: L10n.localized("按日")
        case .custom: L10n.localized("自定义日期")
        }
    }

    private func select(_ kind: StatisticsPeriodKind) {
        guard kind != draft.kind else { return }
        draft = draft.changingKind(to: kind, allStart: allStart, allEnd: allEnd)
    }

    private func apply() {
        guard !hasInvalidCustomRange else { return }
        if draft.kind == .all {
            draft.anchor = .today()
        }
        onSelect(draft)
        dismiss()
    }
}
