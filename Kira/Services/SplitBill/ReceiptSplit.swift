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
    }

    var items: [Item]
    /// The subtotal printed on the receipt, if Kira found one.
    var subtotal: Decimal?

    init(_ raw: RawExtraction) {
        let cleaned = raw.sanitized()
        items = cleaned.items.enumerated().map { index, item in
            Item(id: index, name: item.name, qty: item.qty, total: item.total)
        }
        subtotal = cleaned.subtotal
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
