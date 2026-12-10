import Foundation

/// The items of a checked receipt, with who had each one, turned into an
/// amount per person for the Split Bill sheet. Lives only while the sheet is
/// open: what gets saved is the shares (`SplitShare`), as for any other split.
///
/// People are the sheet's positions: 0 is you, then Person 2, Person 3…
nonisolated struct ReceiptSplit: Equatable, Sendable {
    nonisolated struct Item: Equatable, Sendable, Identifiable {
        let id: Int
        var name: String
        var qty: Int
        var total: Decimal
        /// Positions of the people who had it. Unless `unitCounts` says otherwise,
        /// they share the item's price equally.
        var people: Set<Int> = []
        /// How many of the item each person had ("Greg had 3 of 4"), when it was
        /// set; nil for an even split of the money. Units nobody claimed fall to
        /// the payer.
        var unitCounts: [Int: Int]?

        /// Who had how many only changes the answer for an item with a quantity
        /// shared by several people. One person has it all; a single item can
        /// only be shared evenly.
        var canSetUnits: Bool { qty > 1 && people.count > 1 }

        var claimedUnits: Int { unitCounts?.values.reduce(0, +) ?? 0 }
        var unclaimedUnits: Int { unitCounts == nil ? 0 : max(qty - claimedUnits, 0) }
    }

    var items: [Item]
    /// The items' part of the subtotal printed on the receipt (any charge
    /// already counted in it taken out), if Kira found one.
    var subtotal: Decimal?
    /// The total printed on the receipt, if Kira found one. The split always
    /// shares out what was paid; this is only shown when the two differ.
    var printedTotal: Decimal?
    /// The receipt's currency as confirmed on the check-the-scan screen.
    var currency: String?

    init(_ raw: RawExtraction) {
        let cleaned = raw.sanitized()
        items = cleaned.items.enumerated().map { index, item in
            Item(id: index, name: item.name, qty: item.qty, total: item.total)
        }
        subtotal = cleaned.itemsSubtotal
        printedTotal = cleaned.total
        currency = cleaned.currency
    }

    var itemsTotal: Decimal { items.reduce(0) { $0 + $1.total } }
    var unassignedItemCount: Int { items.filter(\.people.isEmpty).count }

    mutating func toggle(_ person: Int, on itemID: Int) {
        guard let index = items.firstIndex(where: { $0.id == itemID }) else { return }
        if items[index].people.contains(person) {
            items[index].people.remove(person)
            items[index].unitCounts?[person] = nil
        } else {
            items[index].people.insert(person)
            if items[index].unitCounts != nil { items[index].unitCounts?[person] = 0 }
        }
        if !items[index].canSetUnits { items[index].unitCounts = nil }
    }

    /// Gives an item to everyone, for a shared dish, split evenly.
    mutating func giveToEveryone(_ itemID: Int, count: Int) {
        guard let index = items.firstIndex(where: { $0.id == itemID }) else { return }
        items[index].people = Set(0..<count)
        items[index].unitCounts = nil
    }

    /// Turns "who had how many" on, starting from whole units shared as evenly as
    /// they go (4 between 3 is 2, 1, 1), or off, back to an even split of the money.
    mutating func countUnits(_ on: Bool, on itemID: Int) {
        guard let index = items.firstIndex(where: { $0.id == itemID }) else { return }
        guard on, items[index].canSetUnits else {
            items[index].unitCounts = nil
            return
        }
        let people = items[index].people.sorted()
        let each = items[index].qty / people.count
        let extra = items[index].qty % people.count
        items[index].unitCounts = Dictionary(uniqueKeysWithValues: people.enumerated().map { offset, person in
            (person, each + (offset < extra ? 1 : 0))
        })
    }

    /// Sets how many of an item one person had. Never more than are left: the
    /// claims can't add up to more than the quantity.
    mutating func setUnits(_ units: Int, for person: Int, on itemID: Int) {
        guard let index = items.firstIndex(where: { $0.id == itemID }), items[index].unitCounts != nil,
              items[index].people.contains(person) else { return }
        let item = items[index]
        let others = item.claimedUnits - (item.unitCounts?[person] ?? 0)
        items[index].unitCounts?[person] = min(max(units, 0), item.qty - others)
    }

    /// After people are removed from the sheet, forgets them on every item.
    mutating func keepPeople(below count: Int) {
        for index in items.indices {
            items[index].people = items[index].people.filter { $0 < count }
            items[index].unitCounts = items[index].unitCounts?.filter { $0.key < count }
            if !items[index].canSetUnits { items[index].unitCounts = nil }
        }
    }

    /// The price of each unit of an item, adding up to its total exactly: leftover
    /// cents go to the first units ($17.50 for three is 5.84, 5.83, 5.83).
    static func unitPrices(of item: Item, minorUnitDigits digits: Int) -> [Decimal] {
        let qty = max(item.qty, 1)
        let minor = Decimal(sign: .plus, exponent: -digits, significand: 1)
        var exact = item.total / Decimal(qty) / minor
        var whole = Decimal()
        NSDecimalRound(&whole, &exact, 0, .down)
        let base = whole * minor
        let leftover = NSDecimalNumber(decimal: (item.total - base * Decimal(qty)) / minor).intValue
        return (0..<qty).map { base + ($0 < leftover ? minor : 0) }
    }

    /// One allocator item per person for an item split by units, plus one for the
    /// payer holding any units nobody claimed. Units go to people in position order.
    private static func unitItems(_ item: Item, counts: [Int: Int], digits: Int, payer: Int) -> [SplitAllocator.Item<Int>] {
        var prices = unitPrices(of: item, minorUnitDigits: digits)[...]
        var result: [SplitAllocator.Item<Int>] = []
        for person in counts.keys.sorted() {
            let units = min(counts[person] ?? 0, prices.count)
            guard units > 0 else { continue }
            result.append(.init(total: prices.prefix(units).reduce(0, +), assignees: [person]))
            prices = prices.dropFirst(units)
        }
        if !prices.isEmpty {
            result.append(.init(total: prices.reduce(0, +), assignees: [payer]))
        }
        return result
    }

    struct Amounts: Equatable {
        /// One per person, yours first.
        var amounts: [Decimal]
        /// What nobody has been given yet: unassigned items, or money no item
        /// explains. Never handed to anyone; the sheet can't save until it is 0.
        var unassigned: Decimal
    }

    /// Each person's items, with tax and service charge shared in proportion
    /// (`total / subtotal`), so the amounts add up to `total`, the bill as paid.
    /// Without a printed subtotal, the items' sum stands in for it.
    func amounts(forPeople count: Int, total: Decimal, currencyCode: String) -> Amounts {
        let people = Array(0..<max(count, 1))
        let digits = Money.minorUnitDigits(for: currencyCode)
        let allocatorItems = items.flatMap { item -> [SplitAllocator.Item<Int>] in
            if let counts = item.unitCounts, !item.people.isEmpty {
                return Self.unitItems(item, counts: counts, digits: digits, payer: 0)
            }
            return [SplitAllocator.Item(total: item.total, assignees: Array(item.people))]
        }
        let allocation = SplitAllocator.allocate(
            items: allocatorItems,
            participants: people,
            creator: 0,
            subtotal: subtotal ?? (itemsTotal > 0 ? itemsTotal : nil),
            total: total,
            minorUnitDigits: digits
        )
        return Amounts(amounts: people.map { allocation.shares[$0] ?? 0 }, unassigned: allocation.unassigned)
    }
}
