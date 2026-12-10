import Foundation

/// One problem found in a receipt's figures.
nonisolated struct ReceiptWarning: Hashable, Sendable {
    nonisolated enum Code: String, Sendable, CaseIterable {
        // Arithmetic: the figures don't add up. Shown, and the user must confirm.
        case itemsSumMismatch = "items_sum_mismatch"
        case totalMismatch = "total_mismatch"
        case paymentMismatch = "payment_mismatch"
        case currencyMismatch = "currency_mismatch"
        case missingSubtotal = "missing_subtotal"
        case missingTotal = "missing_total"
        case noItems = "no_items"
        case itemExceedsTotal = "item_exceeds_total"
        case itemCountMismatch = "item_count_mismatch"
        case lineMathMismatch = "line_math_mismatch"
        // Bounds: the figures can't be right. Must be fixed before the bill is ready.
        case negativeValue = "negative_value"
        case totalAboveCeiling = "total_above_ceiling"
        case rateOutOfRange = "rate_out_of_range"
        case tooManyItems = "too_many_items"

        /// Errors block the bill from being marked ready until they are fixed.
        /// Everything else can be confirmed as it is.
        var isError: Bool {
            switch self {
            case .negativeValue, .totalAboveCeiling, .rateOutOfRange, .tooManyItems: true
            default: false
            }
        }

        var message: String {
            switch self {
            case .itemsSumMismatch: "The items don't add up to the subtotal."
            case .totalMismatch: "The subtotal and charges don't add up to the total."
            case .paymentMismatch: "The receipt total is different from the amount you paid."
            case .currencyMismatch: "The receipt's currency is different from the one you paid in."
            case .missingSubtotal: "No subtotal was found, so the items' sum is used to share the charges."
            case .missingTotal: "No total was found."
            case .noItems: "No items were found. Add them by hand."
            case .itemExceedsTotal: "An item costs more than the whole bill."
            case .itemCountMismatch: "The receipt prints a different number of items from the ones found."
            case .lineMathMismatch: "An item's quantity times its price isn't its line total. Check it against the receipt."
            case .negativeValue: "A price is negative. Discounts aren't supported yet, so fix or remove it."
            case .totalAboveCeiling: "The total is unrealistically large."
            case .rateOutOfRange: "A charge has a rate outside 0–100%."
            case .tooManyItems: "The receipt has more than 200 items; only the first 200 were kept."
            }
        }
    }

    let code: Code
    let detail: String
}

/// Checks a receipt's figures before anyone relies on them.
///
/// The same check runs on fresh extractions and on bills the user has edited.
/// It catches ordinary misreads and tampered receipts alike (a receipt printed
/// to make one person's share bigger still has to add up). Pure: no I/O.
nonisolated enum ReceiptValidator {
    /// Totals above this (in the currency's major unit) are rejected as implausible.
    static let defaultCeiling: Decimal = 100_000

    /// - Parameters:
    ///   - itemCountBeforeSanitising: how many items the extractor returned, so a
    ///     list cut to 200 is still flagged.
    ///   - paidAmount: what the user actually paid, when the receipt is attached
    ///     to a payment in the same currency. A receipt that disagrees is flagged.
    ///   - paidCurrency: the currency the user paid in. A receipt in another one is flagged.
    static func validate(
        _ extraction: RawExtraction,
        currency: String,
        itemCountBeforeSanitising: Int? = nil,
        paidAmount: Decimal? = nil,
        paidCurrency: String? = nil,
        ceiling: Decimal = defaultCeiling
    ) -> [ReceiptWarning] {
        var warnings: [ReceiptWarning] = []
        func flag(_ code: Code, _ detail: String) { warnings.append(ReceiptWarning(code: code, detail: detail)) }
        typealias Code = ReceiptWarning.Code

        let minor = Money.minorUnit(for: currency)
        let items = extraction.items
        let chargesSum = extraction.charges.reduce(Decimal.zero) { $0 + $1.amount }
        let chargesAfterSubtotal = extraction.chargesAfterSubtotal
        let itemsSum = items.reduce(Decimal.zero) { $0 + $1.total }

        // Bounds.
        let count = itemCountBeforeSanitising ?? items.count
        if count > RawExtraction.maxItems {
            flag(.tooManyItems, "\(count) items")
        }
        let negativeItems = items.indices.filter { items[$0].total < 0 || (items[$0].unitPrice ?? 0) < 0 || items[$0].qty < 0 }
        let negativeCharges = extraction.charges.indices.filter { extraction.charges[$0].amount < 0 }
        let negativeTotals = [extraction.subtotal, extraction.total].contains { ($0 ?? 0) < 0 }
        if !negativeItems.isEmpty || !negativeCharges.isEmpty || negativeTotals {
            flag(.negativeValue, "items \(negativeItems.map { $0 + 1 }), charges \(negativeCharges.map { $0 + 1 })")
        }
        if let total = extraction.total, total > ceiling {
            flag(.totalAboveCeiling, "total \(total) above \(ceiling)")
        }
        let badRates = extraction.charges.indices.filter { index in
            guard let rate = extraction.charges[index].rate else { return false }
            return rate < 0 || rate > 1
        }
        if !badRates.isEmpty {
            flag(.rateOutOfRange, "charges \(badRates.map { $0 + 1 })")
        }
        if let total = extraction.total {
            let oversized = items.indices.filter { items[$0].total > total }
            if !oversized.isEmpty { flag(.itemExceedsTotal, "items \(oversized.map { $0 + 1 })") }
        }

        // Presence.
        if items.isEmpty { flag(.noItems, "") }
        // A subtotal only matters when there are charges to share out.
        if (extraction.subtotal == nil || extraction.subtotal == 0) && !extraction.charges.isEmpty { flag(.missingSubtotal, "") }
        if extraction.total == nil { flag(.missingTotal, "") }

        // Arithmetic, with two minor units of slack per item for printed rounding.
        if let subtotal = extraction.subtotal, subtotal != 0, !items.isEmpty, let itemsSubtotal = extraction.itemsSubtotal {
            // Charges printed above the subtotal and counted in it aren't items.
            let gap = abs(itemsSum - itemsSubtotal)
            if gap > minor * 2 * Decimal(items.count) {
                flag(.itemsSumMismatch, "items \(itemsSum) vs subtotal \(subtotal)")
            }
        }
        if let subtotal = extraction.subtotal, subtotal != 0, let total = extraction.total {
            let gap = abs(subtotal + chargesAfterSubtotal - total)
            if gap > minor * 2 {
                flag(.totalMismatch, "subtotal \(subtotal) + charges \(chargesAfterSubtotal) vs total \(total)")
            }
        }
        if (extraction.subtotal == nil || extraction.subtotal == 0), !items.isEmpty, let total = extraction.total {
            let gap = abs(itemsSum + chargesSum - total)
            if gap > minor * 2 * Decimal(items.count) {
                flag(.totalMismatch, "items \(itemsSum) + charges \(chargesSum) vs total \(total)")
            }
        }
        // "2 x 3.50  7.50": both prices printed, and they disagree.
        let lineMath = items.indices.filter { index in
            guard let unit = items[index].unitPrice, items[index].qty > 1 else { return false }
            return abs(unit * Decimal(items[index].qty) - items[index].total) > minor
        }
        if !lineMath.isEmpty {
            flag(.lineMathMismatch, "items \(lineMath.map { $0 + 1 })")
        }
                if let printed = extraction.printedItemCount, !items.isEmpty {
            let found = items.reduce(0) { $0 + $1.qty }
            if printed != found { flag(.itemCountMismatch, "printed \(printed) vs found \(found)") }
        }
        if let paidAmount, let total = extraction.total, abs(paidAmount - total) > minor * 2 {
            flag(.paymentMismatch, "receipt \(total) vs paid \(paidAmount)")
        }
        if let paidCurrency, paidCurrency != currency {
            flag(.currencyMismatch, "receipt \(currency) vs paid \(paidCurrency)")
        }

        return warnings
    }
}
