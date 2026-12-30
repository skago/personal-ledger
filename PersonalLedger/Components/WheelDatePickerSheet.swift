import SwiftUI

/// Shared three-wheel Gregorian date picker. Year changes are handled with
/// bindings (not a state reset), so month and day remain editable after a year
/// change. Day clamps when the month/year changes (e.g. Jan 31 -> Feb 28/29).
struct WheelDatePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var year: Int
    @State private var month: Int
    @State private var day: Int

    let title: String
    let confirmIdentifier: String
    let wheelPrefix: String
    let showsQuickButtons: Bool
    let onSelect: (DateOnly) -> Void

    init(current: DateOnly,
         title: String = "选择日期",
         confirmIdentifier: String = "datePicker.confirm",
         wheelPrefix: String = "datePicker",
         showsQuickButtons: Bool = false,
         onSelect: @escaping (DateOnly) -> Void) {
        _year = State(initialValue: current.year)
        _month = State(initialValue: current.month)
        _day = State(initialValue: current.day)
        self.title = title
        self.confirmIdentifier = confirmIdentifier
        self.wheelPrefix = wheelPrefix
        self.showsQuickButtons = showsQuickButtons
        self.onSelect = onSelect
    }

    private var maximumDay: Int {
        DateOnly(year: year, month: month, day: 1)?.lastDayOfMonth.day ?? 31
    }

    private var yearSelection: Binding<Int> {
        Binding(get: { year }, set: { newValue in
            year = newValue
            day = min(day, DateOnly(year: newValue, month: month, day: 1)?.lastDayOfMonth.day ?? 31)
        })
    }

    private var monthSelection: Binding<Int> {
        Binding(get: { month }, set: { newValue in
            month = newValue
            day = min(day, DateOnly(year: year, month: newValue, day: 1)?.lastDayOfMonth.day ?? 31)
        })
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                if showsQuickButtons {
                    HStack(spacing: 10) {
                        quickButton(title: "昨天", days: -1)
                        quickButton(title: "今天", days: 0)
                        quickButton(title: "明天", days: 1)
                    }
                    .padding(.top, 8)
                }

                HStack(spacing: 0) {
                    Picker("年", selection: yearSelection) {
                        ForEach(1900...2100, id: \.self) { value in
                            Text(verbatim: DateDisplay.yearTitle(value)).tag(value)
                        }
                    }
                    .accessibilityIdentifier("\(wheelPrefix).year")

                    Picker("月", selection: monthSelection) {
                        ForEach(1...12, id: \.self) { value in
                            Text(verbatim: DateDisplay.monthLabel(value)).tag(value)
                        }
                    }
                    .accessibilityIdentifier("\(wheelPrefix).month")

                    Picker("日", selection: $day) {
                        ForEach(1...maximumDay, id: \.self) { value in
                            Text(verbatim: DateDisplay.dayLabel(value)).tag(value)
                        }
                    }
                    .accessibilityIdentifier("\(wheelPrefix).day")
                }
                .pickerStyle(.wheel)
                .labelsHidden()
                .frame(maxHeight: 220)

                Text("闰年与大小月按公历自动处理")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .navigationTitle(L10n.localized(title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                        .accessibilityIdentifier("\(wheelPrefix).cancel")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("确认") {
                        if let selected = DateOnly(year: year, month: month, day: day) {
                            onSelect(selected)
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier(confirmIdentifier)
                }
            }
        }
        .presentationDetents([.large])
    }

    private func quickButton(title: String, days: Int) -> some View {
        Button {
            let today = DateOnly.today().adding(days: days)
            year = today.year
            month = today.month
            day = today.day
        } label: {
            Text(L10n.localized(title))
        }
        .buttonStyle(.bordered)
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("\(wheelPrefix).quick.\(title)")
    }
}
