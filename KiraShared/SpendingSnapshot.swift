import Foundation

/// This month's spending, reduced to what the home-screen widget shows.
///
/// The app writes it to the App Group whenever spending changes; the widget
/// only ever reads it, so the widget never opens the data store.
nonisolated struct SpendingSnapshot: Codable, Equatable, Sendable {
    struct CategoryLine: Codable, Equatable, Sendable, Identifiable {
        var name: String
        var symbol: String
        var colorHex: String
        /// Plain decimal text ("12.50"), so no precision is lost in JSON.
        var totalText: String
        /// Share of the month's total, 0...1. Geometry only.
        var fraction: Double

        var id: String { name }
        var total: Decimal { SpendingSnapshot.decimal(totalText) }

        init(name: String, symbol: String, colorHex: String, total: Decimal, fraction: Double) {
            self.name = name
            self.symbol = symbol
            self.colorHex = colorHex
            self.totalText = SpendingSnapshot.text(total)
            self.fraction = fraction
        }
    }

    var monthStart: Date
    var totalText: String
    var currencyCode: String
    var transactionCount: Int
    /// Largest categories first.
    var categories: [CategoryLine]
    /// Change against the same stretch of last month, in percent. Nil when there is nothing to compare with.
    var changePercent: Int?
    var reviewCount: Int
    var updatedAt: Date

    var total: Decimal { Self.decimal(totalText) }

    init(
        monthStart: Date,
        total: Decimal,
        currencyCode: String = Money.homeCurrency,
        transactionCount: Int,
        categories: [CategoryLine],
        changePercent: Int?,
        reviewCount: Int,
        updatedAt: Date
    ) {
        self.monthStart = monthStart
        self.totalText = Self.text(total)
        self.currencyCode = currencyCode
        self.transactionCount = transactionCount
        self.categories = categories
        self.changePercent = changePercent
        self.reviewCount = reviewCount
        self.updatedAt = updatedAt
    }

    /// A month with nothing spent yet.
    static func empty(now: Date = .now, calendar: Calendar = .current, reviewCount: Int = 0) -> SpendingSnapshot {
        SpendingSnapshot(
            monthStart: calendar.dateInterval(of: .month, for: now)?.start ?? now,
            total: 0,
            transactionCount: 0,
            categories: [],
            changePercent: nil,
            reviewCount: reviewCount,
            updatedAt: now
        )
    }

    /// The snapshot to show at `now`: itself while its month lasts, and an empty
    /// month afterwards, so the widget resets on the 1st without the app running.
    func current(now: Date = .now, calendar: Calendar = .current) -> SpendingSnapshot {
        let thisMonth = calendar.dateInterval(of: .month, for: now)?.start ?? now
        return monthStart == thisMonth ? self : .empty(now: now, calendar: calendar, reviewCount: reviewCount)
    }

    /// When the month this snapshot describes ends.
    func nextMonthStart(calendar: Calendar = .current) -> Date? {
        calendar.date(byAdding: .month, value: 1, to: monthStart)
    }

    static let posix = Locale(identifier: "en_US_POSIX")

    static func text(_ value: Decimal) -> String {
        NSDecimalNumber(decimal: value).description(withLocale: posix)
    }

    static func decimal(_ text: String) -> Decimal {
        Decimal(string: text, locale: posix) ?? 0
    }
}

/// Reads and writes the snapshot in the shared preferences.
nonisolated enum SpendingSnapshotStore {
    static let key = "spendingSnapshot"
    /// Kind identifier of the home-screen widget, for reloading its timeline.
    static let widgetKind = "SpendingWidget"

    static func read(from defaults: UserDefaults = KiraShared.defaults) -> SpendingSnapshot? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(SpendingSnapshot.self, from: data)
    }

    static func write(_ snapshot: SpendingSnapshot, to defaults: UserDefaults = KiraShared.defaults) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: key)
    }

    static func clear(in defaults: UserDefaults = KiraShared.defaults) {
        defaults.removeObject(forKey: key)
    }
}
