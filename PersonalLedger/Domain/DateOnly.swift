import Foundation

/// A timezone-independent calendar day. The persisted representation is always
/// `YYYY-MM-DD`; Date is only used for calendar arithmetic and DatePicker display.
struct DateOnly: Hashable, Comparable, Codable, CustomStringConvertible, Sendable {
    let year: Int
    let month: Int
    let day: Int

    init?(year: Int, month: Int, day: Int) {
        guard (1...9999).contains(year), (1...12).contains(month),
              day >= 1, day <= Self.daysInMonth(year: year, month: month) else {
            return nil
        }
        self.year = year
        self.month = month
        self.day = day
    }

    private static func daysInMonth(year: Int, month: Int) -> Int {
        switch month {
        case 1, 3, 5, 7, 8, 10, 12: return 31
        case 4, 6, 9, 11: return 30
        case 2:
            let leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
            return leap ? 29 : 28
        default: return 0
        }
    }

    init(date: Date, calendar: Calendar = .ledger) {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        self.year = components.year ?? 1970
        self.month = components.month ?? 1
        self.day = components.day ?? 1
    }

    /// Accepts the strict stored format plus the common human/export formats used
    /// by Chinese ledger apps. Hours on timestamp-like values are ignored.
    init?(string raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // Hot path: every persisted transaction date and every grouping bucket
        // uses the strict stored format. Parsing it without DateComponents or
        // Calendar avoids thousands of Foundation allocations in a long list.
        if trimmed.utf8.count == 10 {
            let bytes = Array(trimmed.utf8)
            if bytes[4] == 45, bytes[7] == 45,
               bytes[0...3].allSatisfy({ $0 >= 48 && $0 <= 57 }),
               bytes[5...6].allSatisfy({ $0 >= 48 && $0 <= 57 }),
               bytes[8...9].allSatisfy({ $0 >= 48 && $0 <= 57 }) {
                let year = Int(bytes[0] - 48) * 1000 + Int(bytes[1] - 48) * 100
                    + Int(bytes[2] - 48) * 10 + Int(bytes[3] - 48)
                let month = Int(bytes[5] - 48) * 10 + Int(bytes[6] - 48)
                let day = Int(bytes[8] - 48) * 10 + Int(bytes[9] - 48)
                self.init(year: year, month: month, day: day)
                return
            }
        }
        var value = trimmed
        if let space = value.firstIndex(where: { $0 == " " || $0 == "T" }) {
            let timePart = value[value.index(after: space)...]
            // Only treat it as a timestamp when a 4-digit year starts the value.
            if value.count >= 10 {
                value = String(value[..<space]) + (timePart.isEmpty ? "" : "")
            }
        }
        value = value.replacingOccurrences(of: "年", with: "-")
            .replacingOccurrences(of: "月", with: "-")
            .replacingOccurrences(of: "日", with: "")
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ".", with: "-")
        let parts = value.split(separator: "-").map(String.init)
        guard parts.count == 3,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) else {
            return nil
        }
        self.init(year: y, month: m, day: d)
    }

    var string: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }
    var description: String { string }

    /// Noon avoids DST transitions moving a calendar day.
    var date: Date {
        Calendar.ledger.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date()
    }

    static func today(calendar: Calendar = .ledger) -> DateOnly {
        DateOnly(date: Date(), calendar: calendar)
    }

    static func < (lhs: DateOnly, rhs: DateOnly) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    func adding(days: Int, calendar: Calendar = .ledger) -> DateOnly {
        guard let result = calendar.date(byAdding: .day, value: days, to: date) else { return self }
        return DateOnly(date: result, calendar: calendar)
    }

    func adding(months: Int, calendar: Calendar = .ledger) -> DateOnly {
        guard let result = calendar.date(byAdding: .month, value: months, to: date) else { return self }
        return DateOnly(date: result, calendar: calendar)
    }

    func adding(years: Int, calendar: Calendar = .ledger) -> DateOnly {
        guard let result = calendar.date(byAdding: .year, value: years, to: date) else { return self }
        return DateOnly(date: result, calendar: calendar)
    }

    /// Pure Gregorian serial day count relative to 1970-01-01 (Howard Hinnant's
    /// civil-from-days formula). Avoids Calendar / DateComponents allocations on
    /// hot list grouping and weekday formatting paths.
    private var daysSinceUnixEpoch: Int {
        var y = year
        if month <= 2 { y -= 1 }
        let era = y >= 0 ? y / 400 : (y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }

    /// 1-based Gregorian weekday matching Calendar.component(.weekday)
    /// (Sunday = 1, Monday = 2, ..., Saturday = 7).
    var gregorianWeekday: Int {
        // 1970-01-01 was Thursday (5).
        ((daysSinceUnixEpoch % 7) + 11) % 7 + 1
    }

    var dayOrdinal: Int {
        // 0001-01-01 has daysSinceUnixEpoch == -719162 and era ordinality == 1.
        daysSinceUnixEpoch + 719163
    }

    func days(to other: DateOnly) -> Int {
        other.dayOrdinal - dayOrdinal
    }

    var firstDayOfMonth: DateOnly {
        DateOnly(year: year, month: month, day: 1) ?? self
    }

    var lastDayOfMonth: DateOnly {
        DateOnly(year: year, month: month, day: Self.daysInMonth(year: year, month: month)) ?? self
    }

    var weekdayIndexMondayFirst: Int {
        // Gregorian: Sunday=1 ... Saturday=7. Monday-first: Monday=0 ... Sunday=6.
        (gregorianWeekday + 5) % 7
    }
}

extension Calendar {
    static var ledger: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        calendar.locale = Locale(identifier: "zh_CN")
        calendar.firstWeekday = 2
        return calendar
    }

    static var gregorianUTC: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }
}

enum DateDisplay {
    private static let weekdayNames = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
    private static let traditionalWeekdayNames = ["週日", "週一", "週二", "週三", "週四", "週五", "週六"]

    private static var isChinese: Bool { L10n.locale.identifier.lowercased().hasPrefix("zh") }
    private static var isTraditionalChinese: Bool {
        let identifier = L10n.locale.identifier.lowercased()
        return identifier.hasPrefix("zh-hant") || identifier.contains("hant")
    }

    private struct TemplateFormatterKey: Hashable {
        let localeIdentifier: String
        let timeZoneIdentifier: String
        let template: String
    }

    private struct DateTimeFormatterKey: Hashable {
        let localeIdentifier: String
        let timeZoneIdentifier: String
        let isChinese: Bool
    }

    private static let formatterLock = NSLock()
    private static var templateFormatters: [TemplateFormatterKey: DateFormatter] = [:]
    private static var dateTimeFormatters: [DateTimeFormatterKey: DateFormatter] = [:]

    private static func formatted(_ date: Date, format: String) -> String {
        let locale = L10n.locale
        let timeZone = TimeZone.current
        let key = TemplateFormatterKey(
            localeIdentifier: locale.identifier,
            timeZoneIdentifier: timeZone.identifier,
            template: format
        )
        formatterLock.lock()
        defer { formatterLock.unlock() }
        let formatter: DateFormatter
        if let existing = templateFormatters[key] {
            formatter = existing
        } else {
            if templateFormatters.count >= 64 {
                templateFormatters.removeAll(keepingCapacity: true)
            }
            let created = DateFormatter()
            created.locale = locale
            created.calendar = Calendar(identifier: .gregorian)
            created.timeZone = timeZone
            // Let ICU reorder a template for the composed language+region locale
            // (for example en_US vs en_GB day/month order) instead of hardcoding
            // one English order.
            created.setLocalizedDateFormatFromTemplate(format)
            templateFormatters[key] = created
            formatter = created
        }
        return formatter.string(from: date)
    }

    static func weekday(_ value: DateOnly) -> String {
        if isChinese {
            let weekday = value.gregorianWeekday
            let names = isTraditionalChinese ? traditionalWeekdayNames : weekdayNames
            return names[max(0, min(6, weekday - 1))]
        }
        return formatted(value.date, format: "EEE")
    }

    static func monthTitle(_ value: DateOnly) -> String {
        if isChinese { return "\(value.year)年\(value.month)月" }
        return formatted(value.date, format: "MMMM y")
    }

    static func dayTitle(_ value: DateOnly) -> String {
        if isChinese { return "\(value.month)月\(value.day)日 \(weekday(value))" }
        return formatted(value.date, format: "EEE, MMM d")
    }

    static func fullDayTitle(_ value: DateOnly) -> String {
        if isChinese {
            return "\(value.year)年\(value.month)月\(value.day)日 \(weekday(value))"
        }
        return formatted(value.date, format: "EEE, MMM d, y")
    }

    static func shortDay(_ value: DateOnly) -> String {
        if isChinese { return "\(value.month)月\(value.day)日" }
        return formatted(value.date, format: "MMM d")
    }

    static func yearTitle(_ year: Int) -> String {
        isChinese ? "\(year)年" : String(year)
    }

    static func monthLabel(_ month: Int) -> String {
        if isChinese { return "\(month)月" }
        let date = DateComponents(calendar: Calendar(identifier: .gregorian), year: 2024,
                                  month: month, day: 1).date ?? Date()
        return formatted(date, format: "MMM")
    }

    static func dayLabel(_ day: Int) -> String {
        isChinese ? "\(day)日" : "\(day)"
    }

    static func quarterTitle(_ start: DateOnly) -> String {
        let quarter = (start.month - 1) / 3 + 1
        return "\(start.year) Q\(quarter)"
    }

    /// The full date is still available to VoiceOver. Never drop the year
    /// when a custom interval or week crosses New Year.
    static func ledgerDay(_ date: DateOnly, in period: AnalyticsPeriod) -> String {
        guard period.kind != .all, date >= period.start, date <= period.end,
              period.start.year == period.end.year else { return fullDayTitle(date) }
        if period.kind == .month { return dayLabel(date.day) }
        return shortDay(date)
    }

    static func yearMonthTitle(_ date: DateOnly) -> String {
        if isChinese { return "\(date.year)/\(date.month)月" }
        return formatted(date.date, format: "MMM y")
    }

    static func dateRangeTitle(start: DateOnly, end: DateOnly) -> String {
        if start == end { return fullDayTitle(start) }
        if isChinese {
            if start.year == end.year {
                return "\(start.year)年\(start.month)月\(start.day)日 – \(end.month)月\(end.day)日"
            }
            return "\(start.year)年\(start.month)月\(start.day)日 – \(end.year)年\(end.month)月\(end.day)日"
        }
        let startText = start.year == end.year ? shortDay(start) : formatted(start.date, format: "MMM d, y")
        let endText = end.year == start.year ? shortDay(end) : formatted(end.date, format: "MMM d, y")
        return "\(startText) – \(endText)"
    }

    static func weekRangeTitle(start: DateOnly, end: DateOnly) -> String {
        dateRangeTitle(start: start, end: end)
    }

    static func timestamp(_ iso: String) -> String {
        guard let date = LedgerDateFormat.parseISO8601(iso) else { return iso }
        return dateTime(date)
    }

    /// Localized date + time for a Date value (used by safety-copy metadata
    /// and backup-reminder text). The backup file values still remain ISO text.
    static func dateTime(_ date: Date) -> String {
        let locale = L10n.locale
        let timeZone = TimeZone.current
        let chinese = isChinese
        let key = DateTimeFormatterKey(
            localeIdentifier: locale.identifier,
            timeZoneIdentifier: timeZone.identifier,
            isChinese: chinese
        )
        formatterLock.lock()
        defer { formatterLock.unlock() }
        let formatter: DateFormatter
        if let existing = dateTimeFormatters[key] {
            formatter = existing
        } else {
            if dateTimeFormatters.count >= 32 {
                dateTimeFormatters.removeAll(keepingCapacity: true)
            }
            let created = DateFormatter()
            created.locale = locale
            created.timeZone = timeZone
            if chinese {
                created.dateFormat = "yyyy年M月d日 HH:mm"
            } else {
                created.dateStyle = .medium
                created.timeStyle = .short
            }
            dateTimeFormatters[key] = created
            formatter = created
        }
        return formatter.string(from: date)
    }
}
