import SwiftUI

/// Shared range navigator used on 明细 / 搜索 / 图表. It owns only presentation;
/// the resolved dates come from TimeRangeSelection and AnalyticsPeriod.
struct TimeRangeBar: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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

    enum Presentation { case full, dates, periods, title }
    var presentation: Presentation = .full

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

    private var compactTitle: String {
        let span = selection.period(allStart: allStart, allEnd: allEnd)
        switch selection.kind {
        case .week, .custom:
            let start = span.start.string.replacingOccurrences(of: "-", with: ".")
            let end = span.end.string.replacingOccurrences(of: "-", with: ".")
            return start + " – " + (span.start.year == span.end.year ? String(end.suffix(5)) : end)
        case .day: return span.start.string.replacingOccurrences(of: "-", with: ".")
        default: return span.title
        }
    }

    var body: some View {
        Group {
            switch presentation {
            case .title:
                Button {
                    pickerRequest = RangePickerRequest(initialKind: nil)
                } label: {
                    HStack(spacing: 5) {
                        Text(compactTitle)
                            .font(.title2.bold()).multilineTextAlignment(.leading)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                            .minimumScaleFactor(0.65)
                            .accessibilityLabel(selection.title(allStart: allStart, allEnd: allEnd))
                        Image(systemName: "chevron.down").font(.caption.bold())
                    }
                    .foregroundStyle(.primary).frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(titleIdentifier)
                .accessibilityAdjustableAction { direction in
                    shift(direction == .increment ? 1 : -1)
                }
                .contextMenu {
                    if canShift {
                        Button("上一周期") { shift(-1) }.accessibilityIdentifier(previousIdentifier)
                        Button("下一周期") { shift(1) }.accessibilityIdentifier(nextIdentifier)
                    }
                }
            case .dates:
                periodNavigator
            case .periods:
                overflowSpanMenu(allowedKinds)
            case .full:
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                    : AnyLayout(HStackLayout(spacing: 2))
                layout {
                    periodNavigator.layoutPriority(1)
                    adaptiveSpanSwitch
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .sheet(item: $pickerRequest) { request in
            TimeRangePickerSheet(selection: selection, allStart: allStart, allEnd: allEnd,
                                 allowedKinds: allowedKinds,
                                 initialKind: request.initialKind) { selected in
                selection = selected
            }
        }
    }

    private var periodNavigator: some View {
        HStack(spacing: 2) {
            Button { shift(-1) } label: {
                Image(systemName: "chevron.left")
                    .font(.subheadline.weight(.medium))
                    .frame(width: 28, height: 40)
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
                        .font(.headline.weight(.semibold))
                        .monospacedDigit()
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                        .minimumScaleFactor(0.55)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(minHeight: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("选择时间范围，当前 \(selection.title(allStart: allStart, allEnd: allEnd))")
            .accessibilityIdentifier(titleIdentifier)
            .layoutPriority(1)

            Button { shift(1) } label: {
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.medium))
                    .frame(width: 28, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canShift)
            .opacity(canShift ? 1 : 0.25)
            .accessibilityLabel("下一周期")
            .accessibilityIdentifier(nextIdentifier)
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
            if presentation == .periods {
                Image(systemName: "calendar").frame(width: 44, height: 44)
            } else {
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

    @Environment(\.dynamicTypeSize) private var size

    private func kindButton(_ kind: StatisticsPeriodKind) -> some View {
        Button { select(kind) } label: {
            Text(kind.title).font(.subheadline)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(kind == draft.kind ? Color.white : Color.primary)
                .background(kind == draft.kind ? Color.accentColor : .ledgerFill,
                            in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(kind == draft.kind ? .isSelected : [])
        .accessibilityIdentifier("timeRange.kind.\(kind.rawValue)")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    let periods = [StatisticsPeriodKind.day, .week, .month, .quarter, .year].filter { allowedKinds.contains($0) }
                    let extra = [StatisticsPeriodKind.custom, .all].filter { allowedKinds.contains($0) }
                    VStack(spacing: 6) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4),
                                                 count: size.isAccessibilitySize ? 2 : max(1, periods.count)), spacing: 6) {
                            ForEach(periods) { kind in kindButton(kind) }
                        }
                        HStack(spacing: 4) {
                            ForEach(extra) { kind in kindButton(kind) }
                        }
                    }
                }

                if draft.kind == .custom {
                    Section {
                        dateRow("开始日期", date: draft.customStart, edge: .start)
                        dateRow("结束日期", date: draft.customEnd, edge: .end)
                        if let edge = editingCustomDate {
                            DatePicker(edge.title, selection: customBinding, displayedComponents: .date)
                                .datePickerStyle(.graphical).id(edge)
                        }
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
                } else if [.month, .quarter, .year].contains(draft.kind) {
                    let quarter = draft.kind == .quarter
                    Section {
                        HStack {
                            Button { draft.anchor = draft.anchor.adding(years: draft.kind == .year ? -12 : -1) } label: {
                                Image(systemName: "chevron.left").frame(width: 44, height: 44)
                            }.accessibilityLabel("上一周期")
                            Spacer()
                            Text(DateDisplay.yearTitle(draft.anchor.year)).font(.headline)
                            Spacer()
                            Button { draft.anchor = draft.anchor.adding(years: draft.kind == .year ? 12 : 1) } label: {
                                Image(systemName: "chevron.right").frame(width: 44, height: 44)
                            }.accessibilityLabel("下一周期")
                        }.buttonStyle(.plain)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: quarter ? 2 : 3)) {
                            ForEach(1...(quarter ? 4 : 12), id: \.self) { index in
                                let yearly = draft.kind == .year
                                let year = draft.anchor.year - (draft.anchor.year % 12) + index - 1
                                let month = quarter ? (index - 1) * 3 + 1 : index
                                let selected = yearly ? year == draft.anchor.year :
                                    (quarter ? (draft.anchor.month - 1) / 3 + 1 == index : draft.anchor.month == month)
                                Button {
                                    draft.anchor = yearly ? draft.anchor.adding(years: year - draft.anchor.year)
                                        : draft.anchor.adding(months: month - draft.anchor.month)
                                } label: {
                                    Text(yearly ? DateDisplay.yearTitle(year) : (quarter ? "Q\(index)" : DateDisplay.monthLabel(month)))
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .foregroundStyle(selected ? Color.white : Color.primary)
                                        .background(selected ? Color.accentColor : .ledgerFill,
                                                    in: RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(selected ? .isSelected : [])
                                .accessibilityIdentifier("timeRange.\(draft.kind.rawValue).\(yearly ? year : index)")
                            }
                        }
                    }
                } else if draft.kind != .all {
                    Section {
                        DatePicker("日期", selection: anchorBinding, displayedComponents: .date)
                            .datePickerStyle(.graphical)
                    } header: {
                        Text(draft.title())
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
        }
        .presentationDetents([.fraction(0.78), .large])
    }

    private func dateRow(_ title: String, date: DateOnly, edge: CustomDateEdge) -> some View {
        Button {
            editingCustomDate = editingCustomDate == edge ? nil : edge
        } label: {
            HStack(spacing: 8) {
                Text(L10n.localized(title))
                    .foregroundStyle(.primary)
                Spacer()
                Text(date.string)
                    .monospacedDigit()
                    .foregroundStyle(editingCustomDate == edge ? Color.accentColor : Color.primary)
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

    private var customBinding: Binding<Date> {
        Binding(get: { (editingCustomDate == .end ? draft.customEnd : draft.customStart).date },
                set: { value in
                    if editingCustomDate == .end { draft.customEnd = DateOnly(date: value) }
                    else { draft.customStart = DateOnly(date: value) }
                })
    }

    private var hasInvalidCustomRange: Bool {
        draft.kind == .custom && draft.customStart > draft.customEnd
    }

    private var anchorBinding: Binding<Date> {
        Binding(get: { draft.anchor.date }, set: { draft.anchor = DateOnly(date: $0) })
    }

    private func select(_ kind: StatisticsPeriodKind) {
        guard kind != draft.kind else { return }
        editingCustomDate = kind == .custom ? .start : nil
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
