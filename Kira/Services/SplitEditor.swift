import Foundation
import SwiftData

/// A person's part as entered in the split sheet.
nonisolated struct SplitDraft: Equatable, Sendable {
    var name: String
    var amount: Decimal
}

extension ExpenseEditor {
    /// Splits `expense` into `drafts`, yours first. Splitting again keeps each
    /// person's paid status by position, so changing amounts never forgets who paid.
    static func split(_ expense: Expense, into drafts: [SplitDraft], evenly: Bool, in context: ModelContext) {
        let existing = expense.sortedShares
        for (index, draft) in drafts.enumerated() {
            if index < existing.count {
                existing[index].name = draft.name
                existing[index].amount = draft.amount
            } else {
                let share = SplitShare(name: draft.name, amount: draft.amount, order: index)
                context.insert(share)
                share.expense = expense
            }
        }
        // Fewer people than before: the last ones go, along with any links.
        existing.dropFirst(drafts.count).forEach(context.delete)
        expense.splitIsEven = evenly
        save(context)
    }

    static func removeSplit(from expense: Expense, in context: ModelContext) {
        expense.splitShares.forEach(context.delete)
        expense.splitShares = []
        save(context)
    }

    /// Re-divides an even split after the bill's amount changed. Doesn't save.
    static func redivideEvenly(_ expense: Expense) {
        let shares = expense.sortedShares
        for (share, amount) in zip(shares, SplitMath.evenShares(of: expense.amount, count: shares.count)) {
            share.amount = amount
        }
    }

    static func markPaidInCash(_ share: SplitShare, in context: ModelContext, now: Date = .now) {
        share.payment = nil
        share.paidInCash = true
        share.paidAt = now
        save(context)
    }

    /// Ties a money-received entry to a share: that person has paid.
    static func link(_ share: SplitShare, to payment: Expense, in context: ModelContext) {
        share.paidInCash = false
        share.payment = payment
        share.paidAt = payment.date
        save(context)
    }

    static func markUnpaid(_ share: SplitShare, in context: ModelContext) {
        share.paidInCash = false
        share.payment = nil
        share.paidAt = nil
        save(context)
    }

    /// Money received that could pay back `share`: not yet tied to another
    /// share, in the same currency, and no earlier than the day before the bill.
    /// Amounts that match the share come first, then the nearest in time.
    static func paymentCandidates(for share: SplitShare, among received: [Expense]) -> [Expense] {
        guard let bill = share.expense else { return [] }
        let earliest = bill.date.addingTimeInterval(-86_400)
        return received
            .filter { $0.isReceived && $0.currencyCode == bill.currencyCode && $0.date >= earliest }
            .filter { $0.paysBack.isEmpty || $0.paysBack.contains { $0 === share } }
            .sorted {
                let lhsMatch = $0.amount == share.amount, rhsMatch = $1.amount == share.amount
                if lhsMatch != rhsMatch { return lhsMatch }
                return abs($0.date.timeIntervalSince(bill.date)) < abs($1.date.timeIntervalSince(bill.date))
            }
    }
}
