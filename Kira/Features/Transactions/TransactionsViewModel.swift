import Foundation
import SwiftData

/// One calendar day of expenses with its total.
struct DaySection: Identifiable {
    let day: Date
    let expenses: [Expense]
    /// Home-currency spending for the day (foreign amounts cannot be summed without
    /// rates, and money received isn't spending).
    let total: Decimal

    var id: Date { day }

    func title(now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDate(day, inSameDayAs: now) { return "Today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(day, inSameDayAs: yesterday) { return "Yesterday" }
        if calendar.isDate(day, equalTo: now, toGranularity: .year) {
            return day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        }
        return day.formatted(.dateTime.day().month(.abbreviated).year())
    }
}

/// Search and filter state for the Transactions list, plus the grouping logic.
@Observable
final class TransactionsViewModel {
    var searchText = ""
    var category: Category?
    var card: Card?
    var needsReviewOnly = false
    /// The month the list shows (any day in it), or nil for every month. A
    /// search always looks through every month.
    var month: Date?

    var hasActiveFilters: Bool { category != nil || card != nil || needsReviewOnly }
    var isSearching: Bool { !trimmedSearch.isEmpty }
    var isFiltering: Bool { hasActiveFilters || !trimmedSearch.isEmpty }

    private var trimmedSearch: String { searchText.trimmingCharacters(in: .whitespacesAndNewlines) }

    func clearFilters() {
        category = nil
        card = nil
        needsReviewOnly = false
    }

    func filtered(_ expenses: [Expense], calendar: Calendar = .current) -> [Expense] {
        let query = trimmedSearch
        return expenses.filter { expense in
            if query.isEmpty, let month, !calendar.isDate(expense.date, equalTo: month, toGranularity: .month) { return false }
            if needsReviewOnly, !expense.needsReview { return false }
            if let category, expense.category?.persistentModelID != category.persistentModelID { return false }
            if let card, expense.card?.persistentModelID != card.persistentModelID { return false }
            guard !query.isEmpty else { return true }
            let haystack = [
                expense.merchant,
                expense.rawMerchant ?? "",
                expense.note,
                expense.category?.name ?? "",
                expense.card?.displayName ?? "",
                "\(expense.amount)",
            ]
            return haystack.contains { $0.localizedStandardContains(query) }
        }
    }

    /// Filters, then groups by day, newest first.
    func sections(
        from expenses: [Expense],
        calendar: Calendar = .current,
        homeCurrency: String = Money.homeCurrency
    ) -> [DaySection] {
        Dictionary(grouping: filtered(expenses, calendar: calendar)) { calendar.startOfDay(for: $0.date) }
            .map { day, items in
                DaySection(
                    day: day,
                    expenses: items.sorted { $0.date > $1.date },
                    total: items
                        .filter { $0.currencyCode == homeCurrency && !$0.isReceived }
                        .reduce(Decimal.zero) { $0 + $1.amount }
                )
            }
            .sorted { $0.day > $1.day }
    }

    /// Money out and money in across what the list shows, in the home currency
    /// (other currencies can't be added without rates).
    struct Totals: Equatable {
        var spent: Decimal = 0
        var received: Decimal = 0
    }

    func totals(
        from expenses: [Expense],
        calendar: Calendar = .current,
        homeCurrency: String = Money.homeCurrency
    ) -> Totals {
        filtered(expenses, calendar: calendar).reduce(into: Totals()) { totals, expense in
            guard expense.currencyCode == homeCurrency else { return }
            if expense.isReceived {
                totals.received += expense.amount
            } else {
                totals.spent += expense.amount
            }
        }
    }

    /// Moves the month shown by `months`, never past the month of `now`.
    func stepMonth(by months: Int, now: Date = .now, calendar: Calendar = .current) {
        let current = month ?? now
        guard let next = calendar.date(byAdding: .month, value: months, to: current) else { return }
        month = min(next, now)
    }

    /// The months that have entries, newest first, to choose from.
    static func months(in expenses: [Expense], calendar: Calendar = .current) -> [Date] {
        Set(expenses.compactMap { calendar.dateInterval(of: .month, for: $0.date)?.start }).sorted(by: >)
    }
}
