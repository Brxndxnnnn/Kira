import Foundation

/// What an extractor read from a receipt, before anyone has checked it.
///
/// Every field is optional because a value that is not printed must stay
/// missing: extractors never infer, estimate or calculate one. All money is
/// `Decimal`.
nonisolated struct RawExtraction: Equatable, Sendable {
    nonisolated struct Item: Equatable, Sendable {
        var name: String
        var qty: Int = 1
        var unitPrice: Decimal?
        var total: Decimal
    }

    nonisolated struct Charge: Equatable, Sendable {
        var label: String
        /// 0...1, e.g. 0.09 for "GST 9%". Nil when only the amount was printed.
        var rate: Decimal?
        var amount: Decimal
        /// Printed above the subtotal and already counted in it ("Service Charge
        /// 2.90" then "Subtotal 31.90"), so it isn't added on again.
        var inSubtotal = false
    }

    var merchant: String?
    var date: Date?
    /// ISO 4217, nil when the receipt only shows a bare "$".
    var currency: String?
    /// True when the currency came from a printed code ("SGD", "EUR"), not just a
    /// symbol. Symbols are easily misread ("$" as "£"), so only a code may
    /// override the currency the payment was actually made in.
    var currencyIsExplicit = false
    var items: [Item] = []
    var subtotal: Decimal?
    var charges: [Charge] = []
    var total: Decimal?
    /// Every printed line and what it was taken to be, for the check-the-scan
    /// screen. Empty when the extractor doesn't work line by line.
    var lines: [ReceiptLine] = []
    /// Whether a price printed beside a quantity is the line's total or the price
    /// of one. Receipts disagree using the same "x2"; the reconciler picks the
    /// one that adds up. There's no control for it: if it picks wrong, the user
    /// edits the item prices on the check-the-scan screen.
    var priceConvention: PriceConvention = .lineTotal
    /// An item count printed on the receipt ("Total Qty: 5"), used as a check.
    var printedItemCount: Int?
    /// How far the chosen reading is from adding up (items vs subtotal, plus
    /// charges vs total). 0 when it reconciles; nil when nothing was printed to
    /// check against.
    var reconciliationDelta: Decimal?

    /// The part of the subtotal that is items: the printed subtotal less any
    /// charges already counted in it. Tax and charges are shared in proportion
    /// to this. Nil when no subtotal was printed.
    var itemsSubtotal: Decimal? {
        subtotal.map { $0 - charges.filter(\.inSubtotal).reduce(Decimal.zero) { $0 + $1.amount } }
    }

    /// Charges added on top of the subtotal to make the total.
    var chargesAfterSubtotal: Decimal {
        charges.filter { !$0.inSubtotal }.reduce(Decimal.zero) { $0 + $1.amount }
    }

        /// Rebuilds items, charges, subtotal and total from `lines` after the user
    /// has changed what some lines are.
    mutating func reassemble() {
        guard !lines.isEmpty else { return }
        let parts = ReceiptTextParser.assemble(lines, convention: priceConvention)
        items = parts.items
        charges = parts.charges
        subtotal = parts.subtotal
        total = parts.total
    }

    static let maxNameLength = 200
    static let maxItems = 200

    /// Text cleaned for storage: trimmed, control characters removed, names cut
    /// to 200 characters, and at most 200 items kept (the validator flags the rest).
    /// Item names are untrusted: they come from whatever was printed on the paper.
    func sanitized() -> RawExtraction {
        var copy = self
        copy.merchant = merchant.map(Self.clean).flatMap { $0.isEmpty ? nil : $0 }
        copy.items = items.prefix(Self.maxItems).map { item in
            var item = item
            item.name = Self.clean(item.name)
            return item
        }
        copy.lines = []
        copy.charges = charges.map { charge in
            var charge = charge
            charge.label = Self.clean(charge.label)
            return charge
        }
        return copy
    }

    static func clean(_ text: String) -> String {
        let visible = text.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }
        let trimmed = String(String.UnicodeScalarView(visible)).trimmingCharacters(in: .whitespacesAndNewlines)
        return String(trimmed.prefix(maxNameLength))
    }
}

nonisolated enum PriceConvention: String, Sendable, CaseIterable {
    /// "2 x Kopi  3.60": 3.60 for both.
    case lineTotal
    /// "Kopi x2  1.80": 1.80 each, 3.60 for both.
    case unitPrice
}

/// One printed line of a receipt and what it was taken to be.
nonisolated struct ReceiptLine: Identifiable, Equatable, Sendable {
    nonisolated enum Kind: String, CaseIterable, Sendable {
        case item, subtotal, charge, includedCharge, total, ignored

        var label: String {
            switch self {
            case .item: "Item"
            case .subtotal: "Subtotal"
            case .charge: "Tax / charge"
            case .includedCharge: "Tax included"
            case .total: "Total"
            case .ignored: "Ignore"
            }
        }
    }

    let id: Int
    /// The line exactly as read. Untrusted; shown with `Text(verbatim:)`.
    let text: String
    /// The text before the price: the item or charge name.
    let name: String
    /// The line's price (the last amount on it); nil for lines with no price.
    let amount: Decimal?
    /// The amount before the price, when two are printed ("2 x 1.80  3.60").
    let unitPrice: Decimal?
    var kind: Kind
    /// A quantity printed on a line of its own ("(2x)", a "− 2 +" stepper),
    /// which wins over one in the name.
    var quantity: Int? = nil
}

/// Turns a receipt photo into a `RawExtraction`.
///
/// This is the only seam between the split-bill feature and whatever reads the
/// receipt. Today that is `VisionReceiptExtractor`, on the device. A server-side
/// model (for example Gemini behind Kira's own backend, with the key kept on
/// the server) can replace it by conforming to this protocol and being passed
/// to `ReceiptScanner`; nothing else changes.
nonisolated protocol ReceiptExtractor: Sendable {
    /// `imageData` is always a JPEG that `ReceiptImagePreflight` has already
    /// checked and re-encoded.
    func extract(imageData: Data) async throws -> RawExtraction
}

nonisolated enum ReceiptExtractionError: Error, Equatable {
    /// The image could not be read at all.
    case unreadableImage
    /// The image was read but contained no text.
    case noText
}
