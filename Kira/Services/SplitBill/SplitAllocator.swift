import Foundation

/// Works out what each person owes. Pure functions, no I/O.
///
/// One rule for every country, with no tax tables:
///
///     ratio       = total / subtotal
///     person owes = (sum of their item shares) × ratio
///
/// An item shared by N people gives each of them `item.total / N` first. The
/// ratio carries every charge in proportion: Singapore's service charge then
/// GST (about 1.199), a US sales tax (1 + rate), or nothing at all where VAT
/// is already inside the prices (1.0).
///
/// Known limitation, accepted for v1: an item that is tax-exempt or discounted
/// on its own breaks strict proportionality, because the ratio spreads charges
/// evenly across every item.
nonisolated enum SplitAllocator {
    nonisolated struct Item<ID: Hashable>: Sendable where ID: Sendable {
        let total: Decimal
        /// Empty when nobody has been given the item yet.
        let assignees: [ID]
    }

    nonisolated struct Allocation<ID: Hashable>: Sendable where ID: Sendable {
        /// Every participant, including those with nothing assigned (0).
        let shares: [ID: Decimal]
        /// The part of the total no one has been given: unassigned items, or money
        /// that no item accounts for (the items don't add up to the bill). Zero once
        /// every item is assigned and the items match the bill.
        let unassigned: Decimal
        let ratio: Decimal
        /// True when there was no usable subtotal, so the ratio fell back to 1.0
        /// and the bill needs review.
        let usedFallbackRatio: Bool

        var assignedTotal: Decimal { shares.values.reduce(0, +) }
    }

    /// - Parameters:
    ///   - creator: the person who paid. Rounding leaves at most a few minor units
    ///     over or under the total; they go to the creator so the shares always
    ///     add up to exactly `total`. Anything larger is left in `unassigned`,
    ///     never given to the creator or anyone else. The one exception: if the creator had no
    ///     items and the shares rounded up past the total, taking the excess off
    ///     the creator would leave them owing less than nothing, so the largest
    ///     share gives it up instead.
    ///   - minorUnitDigits: decimal places of the currency (2 for SGD).
    static func allocate<ID>(
        items: [Item<ID>],
        participants: [ID],
        creator: ID,
        subtotal: Decimal?,
        total: Decimal,
        minorUnitDigits: Int
    ) -> Allocation<ID> {
        let hasSubtotal = (subtotal ?? 0) > 0
        // Never divide by zero; flag the bill instead.
        let usedFallback = !hasSubtotal
        let ratio: Decimal = hasSubtotal ? total / subtotal! : 1

        var raw: [ID: Decimal] = Dictionary(uniqueKeysWithValues: participants.map { ($0, 0) })
        raw[creator, default: 0] += 0
        var anyUnassigned = false
        for item in items {
            let people = Array(Set(item.assignees))
            guard !people.isEmpty else {
                anyUnassigned = true
                continue
            }
            let each = item.total / Decimal(people.count)
            for person in people { raw[person, default: 0] += each }
        }

        // Round each share half-up to the currency's minor unit.
        var shares = raw.mapValues { ($0 * ratio).rounded(scale: minorUnitDigits) }
        let roundedSum = shares.values.reduce(0, +)

        // Rounding each share moves it by at most half a minor unit, so a remainder
        // bigger than one minor unit per person isn't rounding: it's money no item
        // explains (a missed item, a wrong total). It is never handed to anyone.
        let remainder = total - roundedSum
        let minorUnit = Decimal(sign: .plus, exponent: -minorUnitDigits, significand: 1)
        let roundingLimit = minorUnit * Decimal(max(shares.count, 1))

        let unassigned: Decimal
        if anyUnassigned || items.isEmpty || abs(remainder) > roundingLimit {
            unassigned = remainder
        } else {
            // The payer takes the remainder, unless they had nothing and the remainder is
            // negative: nobody can owe less than zero, so the largest share absorbs it.
            if (shares[creator] ?? 0) + remainder >= 0 {
                shares[creator, default: 0] += remainder
            } else if let largest = shares.max(by: { $0.value < $1.value })?.key {
                shares[largest, default: 0] += remainder
            }
            unassigned = 0
        }

        let allocation = Allocation(shares: shares, unassigned: unassigned, ratio: ratio, usedFallbackRatio: usedFallback)
        assert(allocation.assignedTotal + allocation.unassigned == total, "Shares must add up to the total exactly")
        return allocation
    }
}
