import Foundation

/// One card in Home's banner stack: an insight about spending, the state of
/// automatic capture, or a short guide. Ticking a banner hides it for the rest
/// of the day.
struct InsightBanner: Identifiable, Equatable {
    enum Kind: Equatable { case automation, daily, monthly, guide }
    enum Tone: Equatable { case info, good, warning }

    /// Where tapping the banner goes.
    enum Action: Equatable {
        case none
        case openSetup
        case addExpense
        case openTab(AppTab)
        case openSettings(SettingsRoute)
    }

    /// Stable within a day, so a ticked banner stays ticked until tomorrow.
    let id: String
    let kind: Kind
    let tone: Tone
    let symbol: String
    let title: String
    let message: String
    var action: Action = .none
}

/// The numbers the banners are built from: plain values, so the wording can be
/// tested without SwiftData.
struct InsightInputs: Equatable {
    var now: Date
    var todaySpend: Decimal = 0
    var yesterdaySpend: Decimal = 0
    /// The median day from the spending calendar. Nil until there's enough history.
    var usualDay: Decimal?
    /// The biggest category on the day the daily banner describes (today, or
    /// yesterday before today's first payment).
    var dayTopCategory: Spend?
    var monthTotal: Decimal = 0
    var lastMonthTotal: Decimal = 0
    /// Today's day of the month (1-based) and the month's length, for the projection.
    var dayOfMonth: Int = 1
    var daysInMonth: Int = 30
    /// Days of the month gone so far: the completed days plus the share of today
    /// that has passed (4.3 at 7am on the 5th). Nil means `dayOfMonth`.
    var daysElapsed: Double?
    var topCategory: TopCategory?
    /// The newest automatic capture (Apple Pay or a payment notification).
    var lastCapture: Date?
    /// Automatic captures in the last 7 days.
    var recentCaptureCount: Int = 0
    var currency: String = Money.homeCurrency

    struct Spend: Equatable {
        let name: String
        let amount: Decimal
    }

    struct TopCategory: Equatable {
        let name: String
        let total: Decimal
        /// Share of the month's spending, 0...1.
        let fraction: Double
    }
}

enum InsightBanners {
    /// Days without an automatic capture before Kira says something.
    static let staleCaptureDays = 3
    /// A projection within this much of last month reads as a usual month.
    static let notableProjectionPercent = 10
    /// Before this day of the month a projection swings too much to mean anything.
    static let projectionFromDay = 5

    /// Every banner that applies, most important first.
    static func make(_ inputs: InsightInputs, calendar: Calendar = .current) -> [InsightBanner] {
        var banners: [InsightBanner] = []
        let automation = automation(inputs, calendar: calendar)
        if let automation, automation.tone == .warning { banners.append(automation) }
        if let daily = daily(inputs) { banners.append(daily) }
        if let monthly = monthly(inputs, calendar: calendar) { banners.append(monthly) }
        if let automation, automation.tone != .warning { banners.append(automation) }
        banners.append(guide(for: inputs.now, calendar: calendar))
        return banners
    }

    // MARK: - Daily

    /// How the day compares lives in the calendar right below, so the banner
    /// says what drove it instead.
    static func daily(_ inputs: InsightInputs) -> InsightBanner? {
        guard let usual = inputs.usualDay, usual > 0 else { return nil }
        let money = { Money.format($0, currency: inputs.currency) }

        let isToday = inputs.todaySpend > 0
        let spent = isToday ? inputs.todaySpend : inputs.yesterdaySpend
        guard spent > 0 else { return nil }

        let status = SpendStatus(fraction: (spent / usual).doubleValue)
        let title: String
        switch (status, isToday) {
        case (.under, true): title = "Light day so far"
        case (.near, true): title = "About a usual day"
        case (.over, true): title = "Bigger day than usual"
        case (.under, false): title = "Yesterday was a light day"
        case (.near, false): title = "Yesterday was about usual"
        case (.over, false): title = "Yesterday was a big day"
        }

        let day = isToday ? "today's" : "yesterday's"
        var message = "\(money(spent)) spent \(isToday ? "today" : "yesterday"), against a usual \(money(usual))."
        if let top = inputs.dayTopCategory, top.amount > 0 {
            message = top.amount >= spent
                ? "All \(money(spent)) of \(day) spending went on \(top.name)."
                : "\(top.name) was \(money(top.amount)) of \(day) \(money(spent))."
        }
        return InsightBanner(
            // Separate ids, so ticking yesterday's recap doesn't hide today's banner.
            id: isToday ? "daily.today" : "daily.yesterday",
            kind: .daily,
            tone: status == .over ? .warning : (status == .under ? .good : .info),
            symbol: "calendar.day.timeline.left",
            title: title,
            message: message
        )
    }

    // MARK: - Monthly

    /// Where the month is heading at its current pace (the hero already shows
    /// how it compares so far). Early in the month, or with no last month to
    /// compare with, the top category instead.
    static func monthly(_ inputs: InsightInputs, calendar: Calendar = .current) -> InsightBanner? {
        guard inputs.monthTotal > 0 else { return nil }

        if inputs.lastMonthTotal > 0, let projected = projectedMonthTotal(inputs) {
            let ratio = ((projected - inputs.lastMonthTotal) / inputs.lastMonthTotal * 100).doubleValue
            let percent = Int(ratio.rounded())
            var style = Date.FormatStyle.dateTime.month(.wide)
            style.timeZone = calendar.timeZone
            style.locale = Money.locale
            let month = inputs.now.formatted(style)
            let message = "At this pace \(month) ends around \(Money.formatCompact(projected, currency: inputs.currency)), "
                + "against \(Money.formatCompact(inputs.lastMonthTotal, currency: inputs.currency)) last month."
            if percent >= notableProjectionPercent {
                return InsightBanner(
                    id: "monthly", kind: .monthly, tone: .warning, symbol: "chart.line.uptrend.xyaxis",
                    title: "Heading for a bigger month", message: message
                )
            }
            if percent <= -notableProjectionPercent {
                return InsightBanner(
                    id: "monthly", kind: .monthly, tone: .good, symbol: "chart.line.downtrend.xyaxis",
                    title: "Heading for a lighter month", message: message
                )
            }
            return InsightBanner(
                id: "monthly", kind: .monthly, tone: .info, symbol: "chart.line.flattrend.xyaxis",
                title: "On course for a usual month", message: message
            )
        }

        guard let top = inputs.topCategory else { return nil }
        let share = Int((top.fraction * 100).rounded())
        return InsightBanner(
            id: "monthly", kind: .monthly, tone: .info, symbol: "chart.pie",
            title: "\(top.name) leads this month",
            message: "\(Money.format(top.total, currency: inputs.currency)) so far, \(share)% of what you've spent."
        )
    }

    /// Where the month ends at its current pace, rounded to the dollar. Nil before
    /// `projectionFromDay`, when a projection swings too much to mean anything.
    static func projectedMonthTotal(_ inputs: InsightInputs) -> Decimal? {
        guard inputs.monthTotal > 0, inputs.dayOfMonth >= projectionFromDay, inputs.daysInMonth > 0 else { return nil }
        // Today only counts as far as it has gone, or the projection runs low in the morning.
        let elapsed = max(inputs.daysElapsed ?? Double(inputs.dayOfMonth), 1)
        return (inputs.monthTotal / Decimal(elapsed) * Decimal(inputs.daysInMonth)).rounded(scale: 0)
    }

    // MARK: - Automation

    /// Nothing when capture was never set up: Home already shows a setup prompt then.
    static func automation(_ inputs: InsightInputs, calendar: Calendar = .current) -> InsightBanner? {
        guard let last = inputs.lastCapture else { return nil }
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: last), to: calendar.startOfDay(for: inputs.now)
        ).day ?? 0

        if days >= staleCaptureDays {
            return InsightBanner(
                id: "automation.stale",
                kind: .automation,
                tone: .warning,
                symbol: "exclamationmark.arrow.triangle.2.circlepath",
                title: "No payments caught for \(days) days",
                message: "If you've paid with Apple Pay since, check that the Kira automation is still on in Shortcuts.",
                action: .openSetup
            )
        }
        guard inputs.recentCaptureCount > 0 else { return nil }
        let count = inputs.recentCaptureCount
        let payments = count == 1 ? "1 payment" : "\(count) payments"
        let lastText = CaptureStatus.active(lastCapture: last).text(now: inputs.now, calendar: calendar)
        return InsightBanner(
            id: "automation.working",
            kind: .automation,
            tone: .good,
            symbol: "checkmark.circle",
            title: "Capture is working",
            message: "\(payments) logged automatically this week. \(lastText)."
        )
    }

    // MARK: - Guides

    /// One guide a day, taking turns, so the stack always has something useful
    /// without listing every tip at once.
    static let guides: [InsightBanner] = [
        InsightBanner(
            id: "guide.receipt", kind: .guide, tone: .info, symbol: "doc.text.viewfinder",
            title: "Split a bill from a receipt",
            message: "Open a payment, tap Split Bill, then Scan Receipt. Kira reads the items so you can share them out.",
            action: .openTab(.transactions)
        ),
        InsightBanner(
            id: "guide.rules", kind: .guide, tone: .info, symbol: "wand.and.stars",
            title: "Teach Kira your categories",
            message: "Change a payment's category and Kira can file that merchant the same way every time.",
            action: .openSettings(.rules)
        ),
        InsightBanner(
            id: "guide.rings", kind: .guide, tone: .info, symbol: "circle.dashed",
            title: "Reading your spend rings",
            message: "Each ring fills against your usual day. Tap a day in the calendar to see what you spent."
        ),
        InsightBanner(
            id: "guide.notifications", kind: .guide, tone: .info, symbol: "bell.badge",
            title: "Catch transfers too",
            message: "Turn on payment notifications so PayNow and PayLah! transfers are logged as well as Apple Pay.",
            action: .openSettings(.notificationSetup)
        ),
        InsightBanner(
            id: "guide.manual", kind: .guide, tone: .info, symbol: "plus.circle",
            title: "Paid in cash?",
            message: "Tap here to add a payment by hand. It takes a few seconds.",
            action: .addExpense
        ),
    ]

    static func guide(for now: Date, calendar: Calendar = .current) -> InsightBanner {
        let day = calendar.ordinality(of: .day, in: .era, for: now) ?? 0
        return guides[day % guides.count]
    }
}

/// Banners ticked off today. Stored as one string, "2026-12-07|daily,monthly";
/// anything from an earlier day is ignored, so ticked banners return tomorrow.
struct DismissedBanners: Equatable {
    var day: String
    var ids: Set<String>

    static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    init(day: String, ids: Set<String> = []) {
        self.day = day
        self.ids = ids
    }

    /// Reads the stored string, keeping it only if it's from `now`'s day.
    init(raw: String, now: Date, calendar: Calendar = .current) {
        let today = Self.dayKey(for: now, calendar: calendar)
        let parts = raw.split(separator: "|", maxSplits: 1).map(String.init)
        if parts.count == 2, parts[0] == today {
            self.init(day: today, ids: Set(parts[1].split(separator: ",").map(String.init)))
        } else {
            self.init(day: today)
        }
    }

    var raw: String { "\(day)|\(ids.sorted().joined(separator: ","))" }

    func visible(_ banners: [InsightBanner]) -> [InsightBanner] {
        banners.filter { !ids.contains($0.id) }
    }
}

extension InsightInputs {
    /// Gathers the inputs from Home's expenses (this month and last) and its summary.
    init(
        expenses: [Expense],
        summary: HomeSummary,
        lastCapture: Date?,
        now: Date = .now,
        calendar: Calendar = .current,
        homeCurrency: String = Money.homeCurrency
    ) {
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: now) ?? now
        func spent(from start: Date, to end: Date) -> Decimal {
            expenses
                .filter { $0.date >= start && $0.date < end && !$0.isReceived && $0.currencyCode == homeCurrency && $0.amount > 0 }
                .reduce(Decimal.zero) { $0 + $1.amount }
        }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? now

        let denominator = SpendCalendar.denominator(
            recentDailyTotals: SpendCalendar.dailyTotals(of: expenses, before: now, days: 30, calendar: calendar, homeCurrency: homeCurrency),
            monthDailyTotals: []
        )
        var usual: Decimal?
        if case .usualDay(let value) = denominator { usual = value }

        let dayStart = spent(from: today, to: tomorrow) > 0 ? today : yesterday
        let dayEnd = dayStart == today ? tomorrow : today
        let daySpending = expenses.filter {
            $0.date >= dayStart && $0.date < dayEnd && !$0.isReceived && $0.currencyCode == homeCurrency && $0.amount > 0
        }
        let dayTop = Dictionary(grouping: daySpending) { $0.category.displayName }
            .map { Spend(name: $0.key, amount: $0.value.reduce(Decimal.zero) { $0 + $1.amount }) }
            .max { ($0.amount, $1.name) < ($1.amount, $0.name) }

        let automatic = expenses.filter { $0.source != .manual && $0.source != .siri && $0.date >= weekAgo && $0.date <= now }

        self.init(
            now: now,
            todaySpend: spent(from: today, to: tomorrow),
            yesterdaySpend: spent(from: yesterday, to: today),
            usualDay: usual,
            dayTopCategory: dayTop,
            monthTotal: summary.total,
            lastMonthTotal: summary.lastMonthTotal,
            dayOfMonth: calendar.component(.day, from: now),
            daysInMonth: calendar.range(of: .day, in: .month, for: now)?.count ?? 30,
            daysElapsed: Double(calendar.component(.day, from: now) - 1) + now.timeIntervalSince(today) / 86_400,
            topCategory: summary.categories.first.map { TopCategory(name: $0.name, total: $0.total, fraction: $0.fraction) },
            lastCapture: lastCapture,
            recentCaptureCount: automatic.count,
            currency: homeCurrency
        )
    }
}
