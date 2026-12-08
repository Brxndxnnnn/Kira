import Foundation

/// What Home is showing: one day, or one month. Everything on Home below the
/// overview card follows it, so no two numbers on the screen describe
/// different stretches of time.
enum HomeScope {
    case day, month
}

/// The date arithmetic behind Home's overview card. Pure, so it can be tested.
enum HomePeriod {
    /// Steps the selected date by days or months, never past today. A month
    /// step keeps the day of the month where it can (31 March back to 28 February).
    static func step(_ date: Date, by amount: Int, scope: HomeScope, today: Date, calendar: Calendar = .current) -> Date {
        let component: Calendar.Component = scope == .day ? .day : .month
        let next = calendar.date(byAdding: component, value: amount, to: calendar.startOfDay(for: date)) ?? date
        return min(next, calendar.startOfDay(for: today))
    }

    /// Whether anything was recorded before this day or month, so going back can find something.
    static func canStepBack(_ date: Date, scope: HomeScope, earliest: Date?, calendar: Calendar = .current) -> Bool {
        guard let earliest else { return false }
        switch scope {
        case .day: return calendar.startOfDay(for: earliest) < calendar.startOfDay(for: date)
        case .month: return monthStart(earliest, calendar) < monthStart(date, calendar)
        }
    }

    /// Whether the next day or month has started yet.
    static func canStepForward(_ date: Date, scope: HomeScope, today: Date, calendar: Calendar = .current) -> Bool {
        switch scope {
        case .day: calendar.startOfDay(for: date) < calendar.startOfDay(for: today)
        case .month: monthStart(date, calendar) < monthStart(today, calendar)
        }
    }

    static func monthStart(_ date: Date, _ calendar: Calendar = .current) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? date
    }

    /// TODAY, YESTERDAY or MON 8 DEC for a day; DECEMBER, or NOVEMBER 2025 outside this year, for a month.
    static func label(_ date: Date, scope: HomeScope, today: Date, calendar: Calendar = .current) -> String {
        var style = Date.FormatStyle.dateTime
        style.timeZone = calendar.timeZone
        style.locale = Money.locale
        switch scope {
        case .day:
            if calendar.isDate(date, inSameDayAs: today) { return "TODAY" }
            if let yesterday = calendar.date(byAdding: .day, value: -1, to: today), calendar.isDate(date, inSameDayAs: yesterday) {
                return "YESTERDAY"
            }
            return date.formatted(style.weekday(.abbreviated).day().month(.abbreviated)).uppercased()
                .replacingOccurrences(of: ",", with: "")
        case .month:
            let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: today)
            return (sameYear ? date.formatted(style.month(.wide)) : date.formatted(style.month(.wide).year())).uppercased()
        }
    }

    /// The seven days of the week that holds `date`, starting on the calendar's first weekday.
    static func week(containing date: Date, calendar: Calendar = .current) -> [Date] {
        let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    /// A finished month against the whole month before it. (The current month
    /// is compared with the same point last month instead: see `HomeSummary.change`.)
    static func change(total: Decimal, previous: Decimal) -> HomeSummary.Change? {
        guard previous > 0 else { return nil }
        let ratio = ((total - previous) / previous * 100).rounded(scale: 0)
        let percent = NSDecimalNumber(decimal: ratio).intValue
        if percent == 0 { return .same }
        return percent > 0 ? .up(percent: percent) : .down(percent: -percent)
    }
}
