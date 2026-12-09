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
        /// Positions of the people who had it. Shared items are divided equally.
        var people: Set<Int> = []
        /// Set on the pieces of an item split by its quantity: which piece this
        /// is (1-based), out of how many, and the item it came from.
        var unit: Unit?

        nonisolated struct Unit: Equatable, Sendable {
            let number: Int
            let of: Int
            let groupID: Int
        }

        /// A quantity above 1 that hasn't been split yet.
        var canSplit: Bool { qty > 1 && unit == nil }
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
        } else {
            items[index].people.insert(person)
        }
    }

    /// Gives an item to everyone, for a shared dish.
    mutating func giveToEveryone(_ itemID: Int, count: Int) {
        guard let index = items.firstIndex(where: { $0.id == itemID }) else { return }
        items[index].people = Set(0..<count)
    }

    /// Turns "2 × Plain Prata $2.00" into two items of $1.00, so each can go to a
    /// different person. The pieces add up to the item exactly: leftover cents go
    /// to the first pieces ($17.50 in three is 5.84, 5.83, 5.83). Whoever had
    /// the whole item has each piece.
    mutating func splitByQuantity(_ itemID: Int, currencyCode: String) {
        guard let index = items.firstIndex(where: { $0.id == itemID }), items[index].canSplit else { return }
        let item = items[index]
        let digits = Money.minorUnitDigits(for: currencyCode)
        let minor = Decimal(sign: .plus, exponent: -digits, significand: 1)
        var exact = item.total / Decimal(item.qty) / minor
        var whole = Decimal()
        NSDecimalRound(&whole, &exact, 0, .down)
        let base = whole * minor
        let leftover = NSDecimalNumber(decimal: (item.total - base * Decimal(item.qty)) / minor).intValue
        var nextID = (items.map(\.id).max() ?? 0) + 1
        let pieces = (0..<item.qty).map { number -> Item in
            defer { nextID += 1 }
            return Item(id: nextID, name: item.name, qty: 1, total: base + (number < leftover ? minor : 0),
                        people: item.people, unit: .init(number: number + 1, of: item.qty, groupID: item.id))
        }
        items.replaceSubrange(index...index, with: pieces)
    }

    /// Puts the pieces of a split item back together. Everyone who had any piece
    /// shares the whole item.
    mutating func joinPieces(of groupID: Int) {
        let pieces = items.filter { $0.unit?.groupID == groupID }
        guard let first = pieces.first, let index = items.firstIndex(where: { $0.unit?.groupID == groupID }) else { return }
        let joined = Item(id: groupID, name: first.name, qty: pieces.count,
                          total: pieces.reduce(Decimal.zero) { $0 + $1.total },
                          people: pieces.reduce(into: Set<Int>()) { $0.formUnion($1.people) })
        items.removeAll { $0.unit?.groupID == groupID }
        items.insert(joined, at: index)
    }

    /// After people are removed from the sheet, forgets them on every item.
    mutating func keepPeople(below count: Int) {
        for index in items.indices { items[index].people = items[index].people.filter { $0 < count } }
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
        let allocation = SplitAllocator.allocate(
            items: items.map { SplitAllocator.Item(total: $0.total, assignees: Array($0.people)) },
            participants: people,
            creator: 0,
            subtotal: subtotal ?? (itemsTotal > 0 ? itemsTotal : nil),
            total: total,
            minorUnitDigits: Money.minorUnitDigits(for: currencyCode)
        )
        return Amounts(amounts: people.map { allocation.shares[$0] ?? 0 }, unassigned: allocation.unassigned)
    }
}
