import Foundation

/// How Check the Scan arranges a receipt's lines: the items people share out,
/// the charges and total with whether they add up, and everything else folded
/// away with the reason it isn't counted.
///
/// Folding is only about display: every amount comes from the extraction, so
/// opening or closing the list never changes a figure. Pure: no I/O.
nonisolated struct ReceiptReviewLayout: Equatable, Sendable {
    nonisolated enum Check: Equatable, Sendable {
        /// The items and charges make the printed total.
        case matches
        /// They don't: `counted` is items plus charges, `printed` the receipt's total.
        case mismatch(counted: Decimal, printed: Decimal)
        /// No total was read to check against.
        case noTotal
    }

    nonisolated struct Excluded: Equatable, Sendable, Identifiable {
        let line: ReceiptLine
        let reason: ReceiptTextParser.ExclusionReason
        var id: Int { line.id }
    }

    /// Lines counted as items, in printed order.
    var items: [ReceiptLine]
    /// Tax and charge lines, added on or already in the prices.
    var charges: [ReceiptLine]
    /// The line read as the receipt's total, if any.
    var total: ReceiptLine?
    /// Priced lines that aren't counted, with why.
    var excluded: [Excluded]
    /// Lines without a price (the shop's name, address, notes), shown faintly.
    var otherText: [ReceiptLine]
    var check: Check

    init(_ extraction: RawExtraction, currency: String) {
        let lines = extraction.lines
        items = lines.filter { $0.amount != nil && $0.kind == .item }
        charges = lines.filter { $0.amount != nil && ($0.kind == .charge || $0.kind == .includedCharge) }
        total = lines.first { $0.amount != nil && $0.kind == .total }
        excluded = lines.compactMap { line in
            guard line.amount != nil, let reason = ReceiptTextParser.exclusionReason(for: line, in: lines) else { return nil }
            return Excluded(line: line, reason: reason)
        }
        otherText = lines.filter { $0.amount == nil }

        let counted = extraction.items.reduce(Decimal.zero) { $0 + $1.total }
            + extraction.charges.reduce(Decimal.zero) { $0 + $1.amount }
        if let printed = extraction.total {
            // The validator's slack: two minor units per item for printed rounding.
            let slack = Money.minorUnit(for: currency) * 2 * Decimal(max(extraction.items.count, 1))
            check = abs(counted - printed) <= slack ? .matches : .mismatch(counted: counted, printed: printed)
        } else {
            check = .noTotal
        }
    }

    /// Nothing was taken for an item: show every line so the user can pick them.
    var noItemsFound: Bool { items.isEmpty }

    /// The folded lines start open when something is wrong. A hidden line is
    /// usually the cause of a mismatch, so a mismatch is never shown with them shut.
    var startsOpen: Bool { check != .matches || noItemsFound }

    /// With nothing left out there is nothing to fold, so no "0 other lines".
    var hasFoldedLines: Bool { !excluded.isEmpty }

    /// "4 other lines not counted".
    var foldedTitle: String {
        "\(excluded.count) other \(excluded.count == 1 ? "line" : "lines") not counted"
    }
}
