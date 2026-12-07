import Foundation
import SwiftUI

/// What a day's spend ring is measured against. Spending has no natural
/// maximum, so the ring needs a denominator, chosen in this order:
/// the user's budget, then their usual day, then the month's biggest day.
enum SpendDenominator: Equatable {
    /// The monthly budget divided by the days in the month.
    case dailyBudget(Decimal)
    /// The median of the last 30 days that had any spending.
    case usualDay(Decimal)
    /// The visible month's biggest day. Relative only; a last resort.
    case monthMax(Decimal)
    case unavailable

    var amount: Decimal? {
        switch self {
        case .dailyBudget(let value), .usualDay(let value), .monthMax(let value): value
        case .unavailable: nil
        }
    }

    /// "vs your $40/day budget", for the UI to say what a full ring means.
    func explanation(currency: String = Money.homeCurrency) -> String? {
        switch self {
        case .dailyBudget(let value): "vs your \(Money.format(value, currency: currency))/day budget"
        case .usualDay(let value): "vs your usual \(Money.format(value, currency: currency))/day"
        case .monthMax(let value): "vs this month's biggest day, \(Money.format(value, currency: currency))"
        case .unavailable: nil
        }
    }
}

/// Low is good for money, the opposite of a fitness ring.
enum BudgetStatus: Equatable {
    case under, near, over

    /// ≤ 70% under, up to 100% near, beyond that over.
    init(fraction: Double) {
        self = fraction <= 0.7 ? .under : fraction <= 1 ? .near : .over
    }

    var color: Color {
        switch self {
        case .under: .green
        case .near: .orange
        case .over: .red
        }
    }

    var word: String {
        switch self {
        case .under: "under"
        case .near: "near"
        case .over: "over"
        }
    }
}

/// One coloured arc of a day's ring: a category's share of that day.
struct RingSegment: Identifiable, Equatable {
    let id: String
    let name: String
    let amount: Decimal
    /// Share of the day's spending, exact. All of a day's fractions add up to exactly 1.
    let fraction: Decimal
    let colorHex: String?
    let isOther: Bool

    var color: Color { colorHex.map(Color.init(hex:)) ?? Color(.systemGray) }
}

/// Everything a calendar cell and the day sheet show for one day.
struct DaySpendSummary: Equatable {
    let date: Date
    /// Money spent in the home currency. Money received is never counted.
    let totalSpend: Decimal
    let denominator: SpendDenominator
    let segments: [RingSegment]
    let transactionCount: Int
    /// Money received that day, shown apart and never counted as spending.
    let receivedTotal: Decimal
    /// Spending that day that isn't in the home currency, which has no rate to convert.
    let foreignCount: Int

    var hasSpending: Bool { totalSpend > 0 }

    /// Spend against the denominator; above 1 when over.
    var fillFraction: Double {
        guard let amount = denominator.amount, amount > 0 else { return 0 }
        return (totalSpend / amount).doubleValue
    }

    var status: BudgetStatus? {
        denominator.amount == nil || !hasSpending ? nil : BudgetStatus(fraction: fillFraction)
    }

    /// "18% over your daily budget": the status in words, so colour is never the only signal.
    var statusPhrase: String? {
        guard let status, denominator.amount != nil else { return nil }
        let percent = Int((abs(fillFraction - 1) * 100).rounded())
        let basis: String
        switch denominator {
        case .dailyBudget: basis = "your daily budget"
        case .usualDay: basis = "your usual day"
        case .monthMax: basis = "this month's biggest day"
        case .unavailable: return nil
        }
        switch status {
        case .over: return "\(percent)% over \(basis)"
        case .near, .under:
            return percent == 0 ? "right on \(basis)" : "\(percent)% under \(basis)"
        }
    }

    /// "7 December, spent $47.00, 18% over your daily budget, mostly Food & Drink and Transport".
    func accessibilityLabel(calendar: Calendar = .current) -> String {
        let day = date.formatted(.dateTime.day().month(.wide))
        guard hasSpending else { return "\(day), nothing spent" }
        var parts = ["\(day), spent \(Money.format(totalSpend))"]
        if let statusPhrase { parts.append(statusPhrase) }
        let top = segments.filter { !$0.isOther }.prefix(2).map(\.name)
        if !top.isEmpty { parts.append("mostly " + top.joined(separator: " and ")) }
        return parts.joined(separator: ", ")
    }
}

/// A month of day summaries, built from expenses. Pure and synchronous, like
/// `HomeSummary`, so it can be tested without any UI.
///
/// Counts the same spending as Home: money spent in the home currency,
/// including transfers out (they're asked what they were for); money received
/// is shown apart and never counted.
struct SpendCalendar {
    static let maxSegments = 4
    static let minSegmentDegrees: Decimal = 8

    let month: Date
    let denominator: SpendDenominator
    /// Keyed by the start of each day that has any entry.
    let days: [Date: DaySpendSummary]
    /// Each day's entries, newest first, for the day sheet.
    let entries: [Date: [Expense]]

    /// - Parameters:
    ///   - expenses: at least the visible month and the 30 days before `now`.
    ///   - monthlyBudget: the user's budget, if they set one.
    init(
        expenses: [Expense],
        month: Date,
        now: Date = .now,
        calendar: Calendar = .current,
        monthlyBudget: Decimal? = nil,
        homeCurrency: String = Money.homeCurrency
    ) {
        let interval = calendar.dateInterval(of: .month, for: month) ?? DateInterval(start: month, duration: 0)
        self.month = interval.start

        let inMonth = expenses.filter { interval.contains($0.date) }
        let byDay = Dictionary(grouping: inMonth) { calendar.startOfDay(for: $0.date) }
        func spending(_ list: [Expense]) -> [Expense] {
            list.filter { !$0.isReceived && $0.currencyCode == homeCurrency && $0.amount > 0 }
        }
        let monthDailyTotals = byDay.mapValues { spending($0).reduce(Decimal.zero) { $0 + $1.amount } }

        let denominator = Self.denominator(
            monthlyBudget: monthlyBudget, daysInMonth: calendar.range(of: .day, in: .month, for: interval.start)?.count ?? 30,
            recentDailyTotals: Self.dailyTotals(of: expenses, before: now, days: 30, calendar: calendar, homeCurrency: homeCurrency),
            monthDailyTotals: Array(monthDailyTotals.values)
        )
        self.denominator = denominator

        var days: [Date: DaySpendSummary] = [:]
        for (day, list) in byDay {
            let spent = spending(list)
            days[day] = DaySpendSummary(
                date: day,
                totalSpend: spent.reduce(Decimal.zero) { $0 + $1.amount },
                denominator: denominator,
                segments: Self.segments(for: spent),
                transactionCount: spent.count,
                receivedTotal: list.filter(\.isReceived).filter { $0.currencyCode == homeCurrency }.reduce(Decimal.zero) { $0 + $1.amount },
                foreignCount: list.filter { !$0.isReceived && $0.currencyCode != homeCurrency }.count
            )
        }
        self.days = days
        self.entries = byDay.mapValues { $0.sorted { $0.date > $1.date } }
    }

    func summary(for date: Date, calendar: Calendar = .current) -> DaySpendSummary? {
        days[calendar.startOfDay(for: date)]
    }

    // MARK: - Denominator

    /// Budget first, then the usual day (needs at least 5 days with spending to
    /// mean anything), then the month's biggest day. Never the biggest day first:
    /// every ring's meaning would change whenever a new high day landed.
    static func denominator(
        monthlyBudget: Decimal?, daysInMonth: Int, recentDailyTotals: [Decimal], monthDailyTotals: [Decimal]
    ) -> SpendDenominator {
        if let monthlyBudget, monthlyBudget > 0, daysInMonth > 0 {
            return .dailyBudget((monthlyBudget / Decimal(daysInMonth)).rounded(scale: 2))
        }
        let spendingDays = recentDailyTotals.filter { $0 > 0 }.sorted()
        if spendingDays.count >= 5 {
            let middle = spendingDays.count / 2
            let median = spendingDays.count.isMultiple(of: 2)
                ? (spendingDays[middle - 1] + spendingDays[middle]) / 2
                : spendingDays[middle]
            return .usualDay(median.rounded(scale: 2))
        }
        if let biggest = monthDailyTotals.max(), biggest > 0 {
            return .monthMax(biggest)
        }
        return .unavailable
    }

    /// Spending per day for the `days` days before `now`'s day (today excluded,
    /// since it isn't over yet). Days with nothing are left out.
    static func dailyTotals(of expenses: [Expense], before now: Date, days: Int, calendar: Calendar, homeCurrency: String) -> [Decimal] {
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -days, to: today) else { return [] }
        let recent = expenses.filter {
            $0.date >= start && $0.date < today && !$0.isReceived && $0.currencyCode == homeCurrency && $0.amount > 0
        }
        return Dictionary(grouping: recent) { calendar.startOfDay(for: $0.date) }
            .values.map { $0.reduce(Decimal.zero) { $0 + $1.amount } }
    }

    // MARK: - Segments

    /// At most 4 arcs fit a ~32pt cell: the top 3 categories, and everything else
    /// (including any arc under 8°) as Other. Largest first, Other last. The
    /// fractions are exact and add up to exactly 1.
    static func segments(for spending: [Expense]) -> [RingSegment] {
        let total = spending.reduce(Decimal.zero) { $0 + $1.amount }
        guard total > 0 else { return [] }

        let groups = Dictionary(grouping: spending) { $0.category?.name ?? "" }
            .map { key, list in
                (key: key, name: list[0].category.displayName, colorHex: list[0].category?.colorHex,
                 amount: list.reduce(Decimal.zero) { $0 + $1.amount })
            }
            .sorted { ($0.amount, $1.name) > ($1.amount, $0.name) }

        var kept: [(key: String, name: String, colorHex: String?, amount: Decimal)] = []
        var other: Decimal = 0
        for (index, group) in groups.enumerated() {
            let degrees = group.amount / total * 360
            // The fourth slot is Other's whenever there's more than four groups.
            let fitsInSlot = index < maxSegments - 1 || (index == maxSegments - 1 && groups.count == maxSegments)
            if fitsInSlot && degrees >= minSegmentDegrees {
                kept.append(group)
            } else {
                other += group.amount
            }
        }
        // A lone group too small to show still has to fill the ring.
        if kept.isEmpty, groups.count == 1 { kept = groups; other = 0 }

        var segments: [RingSegment] = []
        var given: Decimal = 0
        let count = kept.count + (other > 0 ? 1 : 0)
        for (index, group) in kept.enumerated() {
            let isLast = index == count - 1
            let fraction = isLast ? 1 - given : group.amount / total
            given += fraction
            segments.append(RingSegment(id: group.key, name: group.name, amount: group.amount, fraction: fraction,
                                        colorHex: group.colorHex, isOther: false))
        }
        if other > 0 {
            segments.append(RingSegment(id: "__other", name: "Other", amount: other, fraction: 1 - given,
                                        colorHex: nil, isOther: true))
        }
        return segments
    }

    // MARK: - Grid

    /// The month as calendar cells: nil for the blanks before day 1, so the first
    /// day falls under its weekday. Weeks start on the calendar's first weekday.
    static func grid(for month: Date, calendar: Calendar = .current) -> [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let dayCount = calendar.range(of: .day, in: .month, for: interval.start)?.count
        else { return [] }
        let weekday = calendar.component(.weekday, from: interval.start)
        let blanks = (weekday - calendar.firstWeekday + 7) % 7
        let days = (0..<dayCount).compactMap { calendar.date(byAdding: .day, value: $0, to: interval.start) }
        return Array(repeating: nil, count: blanks) + days.map(Optional.some)
    }

    /// Weekday initials in grid order: "SUN", "MON"… from the first weekday.
    static func weekdaySymbols(calendar: Calendar = .current) -> [String] {
        let symbols = calendar.shortWeekdaySymbols.map { $0.uppercased() }
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }
}
