import Foundation

/// Picks between readings of the same receipt lines by checking which one adds up.
///
/// Receipt layouts vary without end, but none of them breaks arithmetic: the
/// items make the subtotal, and the subtotal and the charges make the total.
/// So rather than guessing a receipt's format, every plausible reading is tried
/// and the one closest to adding up wins. Each new way of reading a line (a
/// candidate) helps every future receipt; a rule for one layout helps only that one.
///
/// Readings tried today:
/// - the price beside a quantity is the line's total, or the price of one;
/// - each tax line (GST, VAT) is added on, or already inside the prices, which
///   receipts print the same way, even with a "+" in front.
///
/// Pure: no I/O.
nonisolated enum ReceiptReconciler {
    struct Choice: Equatable, Sendable {
        var convention: PriceConvention
        /// Tax lines taken to be already inside the prices.
        var includedChargeIDs: Set<Int>
        /// How far this reading is from adding up; nil when nothing was printed
        /// to check it against.
        var delta: Decimal?
    }

    /// At most this many tax lines are tried both ways (2^n readings each).
    static let maxTaxLinesTried = 3

    static func choose(lines: [ReceiptLine], printedItemCount: Int?) -> Choice {
        let conventions: [PriceConvention] = lines.contains(where: needsConvention) ? [.lineTotal, .unitPrice] : [.lineTotal]
        let taxLines = lines.filter { $0.kind == .charge && ReceiptTextParser.isTax($0.name) }
            .prefix(maxTaxLinesTried).map(\.id)
        let subsets = (0..<(1 << taxLines.count)).map { mask in
            Set(taxLines.enumerated().filter { mask & (1 << $0.offset) != 0 }.map(\.element))
        }

        var best: (choice: Choice, rank: (Decimal, Int, Int))?
        var bestLineTotal: Choice?
        var bestLineTotalRank: (Decimal, Int, Int)?
        for (conventionIndex, convention) in conventions.enumerated() {
            for included in subsets {
                let reading = lines.map { line -> ReceiptLine in
                    var line = line
                    if included.contains(line.id) { line.kind = .includedCharge }
                    return line
                }
                let score = self.score(reading, convention: convention, printedItemCount: printedItemCount)
                // Closest to adding up first; then a matching item count; then the
                // plainer reading (line totals, charges added on), as most receipts print.
                let rank = (score.error ?? 0, score.countMismatch ? 1 : 0, conventionIndex * 10 + included.count)
                let choice = Choice(convention: convention, includedChargeIDs: included, delta: score.error)
                if best == nil || rank < best!.rank {
                    best = (choice, rank)
                }
                if convention == .lineTotal, bestLineTotalRank == nil || rank < bestLineTotalRank! {
                    bestLineTotal = choice
                    bestLineTotalRank = rank
                }
            }
        }
        // Reading prices as each is only worth it when it actually adds up. When
        // nothing does, line totals (as most receipts print) win, and the gap is
        // left for the check screen to show.
        if let chosen = best?.choice, chosen.convention == .unitPrice, let lineTotal = bestLineTotal,
           (chosen.delta ?? 0) > addsUpSlack(lines) {
            return lineTotal
        }
        return best?.choice ?? Choice(convention: .lineTotal, includedChargeIDs: [], delta: nil)
    }

    /// Two cents per item, as the validator allows for printed rounding.
    private static func addsUpSlack(_ lines: [ReceiptLine]) -> Decimal {
        Decimal(string: "0.02")! * Decimal(max(lines.filter { $0.kind == .item }.count, 1))
    }

    /// Of two readings of the same receipt (say, from two recognisers), the one
    /// closer to adding up. A reading with nothing to check against loses to one
    /// that can be checked; on a tie the first wins.
    static func closerToAddingUp(_ first: RawExtraction, _ second: RawExtraction) -> RawExtraction {
        switch (first.reconciliationDelta, second.reconciliationDelta) {
        case let (a?, b?): return b < a ? second : first
        case (nil, _?): return second
        default: return first
        }
    }

    /// An item whose price could be read either way: a quantity above 1 and a
    /// single price printed.
    private static func needsConvention(_ line: ReceiptLine) -> Bool {
        guard line.kind == .item, line.unitPrice == nil else { return false }
        return (line.quantity ?? ReceiptTextParser.quantity(in: line.name).0) > 1
    }

    struct Score {
        /// |items − subtotal| + |subtotal + charges − total|, over what was printed.
        var error: Decimal?
        var countMismatch: Bool
    }

    static func score(_ lines: [ReceiptLine], convention: PriceConvention, printedItemCount: Int?) -> Score {
        let parts = ReceiptTextParser.assemble(lines, convention: convention)
        let itemsSum = parts.items.reduce(Decimal.zero) { $0 + $1.total }
        let inSubtotal = parts.charges.filter(\.inSubtotal).reduce(Decimal.zero) { $0 + $1.amount }
        let added = parts.charges.filter { !$0.inSubtotal }.reduce(Decimal.zero) { $0 + $1.amount }
        var error: Decimal?
        if let subtotal = parts.subtotal {
            error = abs(itemsSum + inSubtotal - subtotal)
        }
        if let total = parts.total {
            error = (error ?? 0) + abs((parts.subtotal ?? itemsSum + inSubtotal) + added - total)
        }
        let countMismatch = printedItemCount.map { $0 != parts.items.reduce(0) { $0 + $1.qty } } ?? false
        return Score(error: error, countMismatch: countMismatch)
    }
}
