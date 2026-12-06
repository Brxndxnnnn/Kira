import Foundation
import SwiftData

/// One person's part of a split bill. The first share is always the user's own,
/// already paid since they paid the bill; the rest are what friends owe back.
@Model
final class SplitShare {
    /// What the user calls this person. Empty shows as "Person 2", "Person 3"…
    var name: String
    var amount: Decimal
    /// Position in the split, 0 being the user.
    var order: Int
    /// Paid back in cash, so no money-received entry to show for it.
    var paidInCash: Bool = false
    /// When the share was marked paid.
    var paidAt: Date?
    /// The bill this share belongs to.
    var expense: Expense?
    /// The money-received entry that paid this share back, when linked.
    var payment: Expense?

    init(name: String = "", amount: Decimal, order: Int) {
        self.name = name
        self.amount = amount
        self.order = order
    }

    var isMine: Bool { order == 0 }

    var displayName: String {
        if isMine { return "You" }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Person \(order + 1)" : trimmed
    }

    /// Yours counts as paid: you paid the whole bill.
    var isPaid: Bool { isMine || paidInCash || payment != nil }
}

/// The arithmetic of splitting, kept pure for tests.
nonisolated enum SplitMath {
    /// `total` divided into `count` shares that add up exactly. Leftover cents go
    /// to the first shares, yours first: $10 three ways is 3.34, 3.33, 3.33.
    static func evenShares(of total: Decimal, count: Int) -> [Decimal] {
        guard count > 0 else { return [] }
        var cents = total * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &cents, 0, .plain)
        let totalCents = NSDecimalNumber(decimal: rounded).intValue
        let base = totalCents / count
        let extra = totalCents - base * count
        return (0..<count).map { Decimal(base + ($0 < extra ? 1 : 0)) / 100 }
    }

    /// How far the shares are from the total: positive means some is still to
    /// be given out, negative means the shares add up to more than the bill.
    static func remaining(of total: Decimal, after amounts: [Decimal]) -> Decimal {
        total - amounts.reduce(Decimal.zero, +)
    }

    /// Shares can be saved when every amount is real and not negative and they
    /// add up to the total exactly.
    static func isValid(total: Decimal, amounts: [Decimal?]) -> Bool {
        guard amounts.count >= 2, total > 0 else { return false }
        let values = amounts.compactMap { $0 }
        guard values.count == amounts.count, values.allSatisfy({ $0 >= 0 }) else { return false }
        return remaining(of: total, after: values) == 0
    }

    /// "12.50", "12.5", "$12.50" or "12" as money; nil for anything else.
    static func amount(from text: String) -> Decimal? {
        let cleaned = text.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: ",", with: "")
        guard !cleaned.isEmpty,
              cleaned.allSatisfy({ $0.isNumber || $0 == "." }),
              cleaned.filter({ $0 == "." }).count <= 1,
              let value = Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX"))
        else { return nil }
        // No fractions of a cent.
        if let dot = cleaned.firstIndex(of: "."), cleaned[cleaned.index(after: dot)...].count > 2 { return nil }
        return value
    }
}

extension Expense {
    var isSplit: Bool { !splitShares.isEmpty }

    /// Shares in order, yours first.
    var sortedShares: [SplitShare] { splitShares.sorted { $0.order < $1.order } }

    /// What friends still owe on this bill.
    var owedToYou: Decimal {
        splitShares.filter { !$0.isPaid }.reduce(Decimal.zero) { $0 + $1.amount }
    }

    /// Friends' shares only.
    var friendShares: [SplitShare] { sortedShares.filter { !$0.isMine } }

    /// Set when the bill's amount was changed after an uneven split, so the
    /// shares no longer add up to it.
    var splitNeedsUpdating: Bool {
        isSplit && SplitMath.remaining(of: amount, after: splitShares.map(\.amount)) != 0
    }
}
