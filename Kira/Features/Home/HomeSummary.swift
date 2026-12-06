import Foundation
import SwiftUI

/// Everything the Home screen shows, derived from a list of expenses. Totals and
/// breakdowns count money spent only; the recent list also shows money received.
/// Pure and synchronous so it can be unit tested without any UI.
///
/// Totals are in the home currency only. Kira makes no network calls, so it has
/// no exchange rates; foreign-currency spending is reported separately per currency.
struct HomeSummary {
    struct CategorySlice: Identifiable {
        let category: Category?
        let total: Decimal
        /// Share of the month's total, 0...1. Geometry only.
        let fraction: Double
        let count: Int

        var id: String { category?.name ?? "__uncategorized" }
        var name: String { category.displayName }
        var color: Color { category.displayColor }
    }

    struct CardSlice: Identifiable {
        let card: Card?
        let total: Decimal
        let fraction: Double
        let count: Int

        var id: String { card?.name ?? "__none" }
        var name: String { card?.displayName ?? "Cash & other" }
        var color: Color { card?.color ?? Color(.systemGray) }
    }

    struct ForeignTotal: Identifiable {
        let currencyCode: String
        let total: Decimal
        var id: String { currencyCode }
    }

    /// The category that grew most against the same stretch of last month.
    struct Rise: Equatable {
        let name: String
        let increase: Decimal
    }

    enum Change: Equatable {
        case up(percent: Int)
        case down(percent: Int)
        case same
    }

    let monthStart: Date
    let total: Decimal
    /// Last month's spending up to the same point in the month, for a like-for-like comparison.
    let lastMonthToDate: Decimal
    let lastMonthTotal: Decimal
    let categories: [CategorySlice]
    /// Why spending is up, when it is: the category that grew most.
    let biggestRise: Rise?
    let cards: [CardSlice]
    let foreignTotals: [ForeignTotal]
    let recent: [Expense]
    let transactionCount: Int

    /// Earliest date Home needs: the start of last month.
    static func windowStart(now: Date = .now, calendar: Calendar = .current) -> Date {
        let monthStart = calendar.dateInterval(of: .month, for: now)?.start ?? now
        return calendar.date(byAdding: .month, value: -1, to: monthStart) ?? monthStart
    }

    init(
        expenses: [Expense],
        now: Date = .now,
        calendar: Calendar = .current,
        homeCurrency: String = Money.homeCurrency,
        recentLimit: Int = 5
    ) {
        let monthStart = calendar.dateInterval(of: .month, for: now)?.start ?? now
        let lastMonthStart = calendar.date(byAdding: .month, value: -1, to: monthStart) ?? monthStart
        // Same day and time last month, clamped for shorter months (31 Mar -> 28 Feb).
        let lastMonthCutoff = min(calendar.date(byAdding: .month, value: -1, to: now) ?? monthStart, monthStart)

        // Money received is listed but never counted as spending.
        let spending = expenses.filter { !$0.isReceived }
        let thisMonth = spending.filter { $0.date >= monthStart }
        let lastMonth = spending.filter { $0.date >= lastMonthStart && $0.date < monthStart }
        let home = thisMonth.filter { $0.currencyCode == homeCurrency }

        let total = home.reduce(Decimal.zero) { $0 + $1.amount }
        let totalDouble = total.doubleValue

        self.monthStart = monthStart
        self.total = total
        self.transactionCount = thisMonth.count
        self.lastMonthTotal = lastMonth
            .filter { $0.currencyCode == homeCurrency }
            .reduce(Decimal.zero) { $0 + $1.amount }
        self.lastMonthToDate = lastMonth
            .filter { $0.currencyCode == homeCurrency && $0.date <= lastMonthCutoff }
            .reduce(Decimal.zero) { $0 + $1.amount }

        // Like for like: each category this month so far against the same stretch last month.
        let lastMonthByCategory = Dictionary(
            grouping: lastMonth.filter { $0.currencyCode == homeCurrency && $0.date <= lastMonthCutoff }
        ) { $0.category?.persistentModelID }
            .mapValues { $0.reduce(Decimal.zero) { $0 + $1.amount } }
        self.biggestRise = Dictionary(grouping: home) { $0.category?.persistentModelID }
            .compactMap { key, group -> Rise? in
                let now = group.reduce(Decimal.zero) { $0 + $1.amount }
                let increase = now - (lastMonthByCategory[key] ?? 0)
                return increase > 0 ? Rise(name: group[0].category.displayName, increase: increase) : nil
            }
            .max { ($0.increase, $1.name) < ($1.increase, $0.name) }

        func fraction(_ amount: Decimal) -> Double {
            totalDouble > 0 ? amount.doubleValue / totalDouble : 0
        }

        self.categories = Dictionary(grouping: home) { $0.category?.persistentModelID }
            .values
            .map { group in
                let sum = group.reduce(Decimal.zero) { $0 + $1.amount }
                return CategorySlice(category: group[0].category, total: sum, fraction: fraction(sum), count: group.count)
            }
            .filter { $0.total > 0 }
            .sorted { ($0.total, $1.name) > ($1.total, $0.name) }

        self.cards = Dictionary(grouping: home) { $0.card?.persistentModelID }
            .values
            .map { group in
                let sum = group.reduce(Decimal.zero) { $0 + $1.amount }
                return CardSlice(card: group[0].card, total: sum, fraction: fraction(sum), count: group.count)
            }
            .filter { $0.total > 0 }
            .sorted { ($0.total, $1.name) > ($1.total, $0.name) }

        self.foreignTotals = Dictionary(grouping: thisMonth.filter { $0.currencyCode != homeCurrency }) { $0.currencyCode }
            .map { ForeignTotal(currencyCode: $0.key, total: $0.value.reduce(Decimal.zero) { $0 + $1.amount }) }
            .sorted { $0.currencyCode < $1.currencyCode }

        self.recent = Array(expenses.sorted { $0.date > $1.date }.prefix(recentLimit))
    }

    /// This month so far against the same stretch of last month. Nil when there is nothing to compare with.
    var change: Change? {
        guard lastMonthToDate > 0 else { return nil }
        let ratio = ((total - lastMonthToDate) / lastMonthToDate * 100).rounded(scale: 0)
        let percent = NSDecimalNumber(decimal: ratio).intValue
        if percent == 0 { return .same }
        return percent > 0 ? .up(percent: percent) : .down(percent: -percent)
    }

    var isEmpty: Bool { transactionCount == 0 }
}
