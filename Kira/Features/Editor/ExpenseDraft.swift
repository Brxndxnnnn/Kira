import Foundation

/// What a new expense starts with when it comes from somewhere other than a
/// blank form, such as a receipt scanned after paying in cash. Nothing is saved
/// from it: it only fills in the Add Expense form for the user to check.
nonisolated struct ExpenseDraft: Identifiable, Equatable, Sendable {
    let id = UUID()
    var amount: Decimal?
    var merchant: String
    /// When it was paid, or nil for now.
    var date: Date?
    /// The receipt's currency when it printed a code ("SGD", "EUR"); nil for the home currency.
    var currencyCode: String?
    var note: String

    init(amount: Decimal? = nil, merchant: String = "", date: Date? = nil, currencyCode: String? = nil, note: String = "") {
        self.amount = amount
        self.merchant = merchant
        self.date = date
        self.currencyCode = currencyCode
        self.note = note
    }

    /// A checked receipt as a payment: its printed total (or, without one, the
    /// items and charges), the shop, the day it was printed, and the items in
    /// the note so the payment can be recognised later.
    init(receipt raw: RawExtraction, now: Date = .now, calendar: Calendar = .current) {
        let clean = raw.sanitized()
        let counted = clean.items.reduce(Decimal.zero) { $0 + $1.total } + clean.charges.reduce(Decimal.zero) { $0 + $1.amount }
        self.init(
            amount: clean.total ?? (counted > 0 ? counted : nil),
            // As captured payments are named: "KOPI CORNER PTE LTD" as "Kopi Corner".
            merchant: clean.merchant.map { MerchantCleaner.clean($0) } ?? "",
            date: clean.date.map { Self.paymentDate(printed: $0, now: now, calendar: calendar) },
            currencyCode: clean.currencyIsExplicit ? clean.currency : nil,
            note: Self.itemsNote(clean.items)
        )
    }

    /// Today's receipt is paid now. An earlier one keeps its printed time, or
    /// noon when only the day was printed. A future date is a misread: now.
    static func paymentDate(printed: Date, now: Date, calendar: Calendar) -> Date {
        if printed > now || calendar.isDate(printed, inSameDayAs: now) { return now }
        let start = calendar.startOfDay(for: printed)
        guard printed == start else { return printed }
        return calendar.date(byAdding: .hour, value: 12, to: start) ?? start
    }

    /// "Kopi, Kaya Toast, Teh Tarik and 2 more".
    static func itemsNote(_ items: [RawExtraction.Item], shown: Int = 4) -> String {
        let names = items.map { $0.qty > 1 ? "\($0.qty) × \($0.name)" : $0.name }.filter { !$0.isEmpty }
        guard !names.isEmpty else { return "" }
        let listed = names.prefix(shown).joined(separator: ", ")
        return names.count > shown ? "\(listed) and \(names.count - shown) more" : listed
    }
}
