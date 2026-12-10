import Foundation
import Testing
@testable import Kira

/// The quantity notations, number normalisation and unit splitting from the
/// OCR rows and quantity spec, on top of the Mufiz fixture tests.
struct QuantityNotationTests {
    @Test(arguments: [
        ("Plain Prata (2x)", "Plain Prata", 2), ("Plain Prata (2X)", "Plain Prata", 2),
        ("Plain Prata x2", "Plain Prata", 2), ("Plain Prata ×2", "Plain Prata", 2),
        ("Plain Prata *2", "Plain Prata", 2), ("Plain Prata ✕2", "Plain Prata", 2),
        ("Plain Prata 2x", "Plain Prata", 2), ("Plain Prata (2)", "Plain Prata", 2),
        ("Plain Prata ( 2x )", "Plain Prata", 2), ("2x Plain Prata", "Plain Prata", 2),
        ("2 × Plain Prata", "Plain Prata", 2), ("2 Plain Prata", "Plain Prata", 2),
        ("Bomb Prata (2 pcs) (1x)", "Bomb Prata (2 pcs)", 1), ("Coke 500ml (2x)", "Coke 500ml", 2),
        ("Beer 6 pack", "Beer 6 pack", 1), ("Pizza 12 inch", "Pizza 12 inch", 1),
    ])
    func quantity(_ label: String, _ name: String, _ qty: Int) {
        let parsed = ReceiptTextParser.quantity(in: label)
        #expect(parsed.0 == qty)
        #expect(parsed.1 == name)
    }

    @Test func bothPricesPrinted() {
        let raw = ReceiptTextParser.parse(lines: ["Espresso 2 x 3.50 7.00", "Total 7.00"])
        #expect(raw.items.map(\.qty) == [2])
        #expect(raw.items.map(\.unitPrice) == [3.50])
        #expect(raw.items.map(\.total) == [7.00])
        #expect(!ReceiptValidator.validate(raw, currency: "SGD").contains { $0.code == .lineMathMismatch })
    }

    @Test func bothPricesPrintedButDisagreeIsFlagged() {
        let raw = ReceiptTextParser.parse(lines: ["Espresso 2 x 3.50 7.50", "Total 7.50"])
        #expect(ReceiptValidator.validate(raw, currency: "SGD").contains { $0.code == .lineMathMismatch })
    }

    @Test func atPriceIsThePriceOfOne() {
        let raw = ReceiptTextParser.parse(lines: ["Coffee 3 @ 1.20", "Total 3.60"])
        #expect(raw.items.map(\.name) == ["Coffee"])
        #expect(raw.items.map(\.qty) == [3])
        #expect(raw.items.map(\.unitPrice) == [1.20])
        #expect(raw.items.map(\.total) == [Decimal(string: "3.60")!])
        #expect(raw.reconciliationDelta == 0)
    }

    @Test func atPriceEach() {
        let raw = ReceiptTextParser.parse(lines: ["Coffee @ 3.50 each", "Total 3.50"])
        #expect(raw.items.map(\.name) == ["Coffee"])
        #expect(raw.items.map(\.total) == [3.50])
    }

    @Test func quantityOnTheNextLine() {
        let raw = ReceiptTextParser.parse(lines: ["Milk 1L", "2 @ 2.95", "Total 5.90"])
        #expect(raw.items.map(\.qty) == [2])
        #expect(raw.items.map(\.total) == [5.90])
    }
}

struct NumberNormalisationTests {
    @Test(arguments: [
        (["Kopi $16,80", "Total $16.80"], "16.80"),
        (["Kopi $1 6.80", "Total $16.80"], "16.80"),
        (["Kopi $1.234,56", "Total $1.234,56"], "1234.56"),
        (["Kopi $1,234.56", "Total $1,234.56"], "1234.56"),
    ])
    func amounts(_ lines: [String], _ expected: String) {
        let raw = ReceiptTextParser.parse(lines: lines)
        #expect(raw.items.map(\.total) == [Decimal(string: expected)!])
        #expect(raw.items.map(\.name) == ["Kopi"])
    }
}

struct PriceConventionTests {
    @Test func unitPricesWhenThatAddsUp() {
        let raw = ReceiptTextParser.parse(lines: ["Kopi x2 1.80", "Teh x2 2.00", "Subtotal 7.60", "Total 7.60"])
        #expect(raw.priceConvention == .unitPrice)
        #expect(raw.reconciliationDelta == 0)
    }

    @Test func lineTotalsWhenNothingAddsUp() {
        let raw = ReceiptTextParser.parse(lines: ["Kopi x2 1.80", "Teh x2 2.00", "Subtotal 9.99", "Total 9.99"])
        #expect(raw.priceConvention == .lineTotal)
        #expect(raw.items.map(\.total) == [1.80, 2.00])
        #expect(ReceiptValidator.validate(raw, currency: "SGD").contains { $0.code == .itemsSumMismatch })
    }
}

struct UnitSplitTests {
    private func prata(_ lines: [String] = ["Plain Prata (2x) 2.00", "Total 2.00"]) -> ReceiptSplit {
        var split = ReceiptSplit(ReceiptTextParser.parse(lines: lines))
        split.toggle(0, on: split.items[0].id)
        split.toggle(1, on: split.items[0].id)
        return split
    }

    @Test func oneEach() {
        var split = prata()
        split.countUnits(true, on: split.items[0].id)
        #expect(split.amounts(forPeople: 2, total: 2.00, currencyCode: "SGD").amounts == [1.00, 1.00])
    }

    @Test func bothToOnePerson() {
        var split = prata()
        split.countUnits(true, on: split.items[0].id)
        split.setUnits(0, for: 1, on: split.items[0].id)
        split.setUnits(2, for: 0, on: split.items[0].id)
        #expect(split.amounts(forPeople: 2, total: 2.00, currencyCode: "SGD").amounts == [2.00, 0])
    }

    @Test func claimsNeverExceedTheQuantity() {
        var split = prata()
        split.countUnits(true, on: split.items[0].id)
        split.setUnits(5, for: 0, on: split.items[0].id)
        #expect(split.items[0].claimedUnits == 2)
    }

    @Test func unclaimedUnitsFallToThePayer() {
        var split = prata(["Plain Prata (4x) 8.00", "Total 8.00"])
        split.countUnits(true, on: split.items[0].id)
        split.setUnits(0, for: 0, on: split.items[0].id)
        split.setUnits(1, for: 1, on: split.items[0].id)
        #expect(split.items[0].unclaimedUnits == 3)
        let result = split.amounts(forPeople: 2, total: 8.00, currencyCode: "SGD")
        #expect(result.amounts == [6.00, 2.00])
        #expect(result.unassigned == 0)
    }

    @Test func gregAteThreeOfFour() {
        var split = prata(["Plain Prata (4x) 8.00", "Total 8.00"])
        // Default: an even split of the money.
        #expect(split.amounts(forPeople: 2, total: 8.00, currencyCode: "SGD").amounts == [4.00, 4.00])
        split.countUnits(true, on: split.items[0].id)
        split.setUnits(1, for: 1, on: split.items[0].id)
        split.setUnits(3, for: 0, on: split.items[0].id)
        #expect(split.amounts(forPeople: 2, total: 8.00, currencyCode: "SGD").amounts == [6.00, 2.00])
    }

    @Test func threeSkewersBetweenTwoDefaultToEvenMoney() {
        let split = prata(["Beef Skewer x3 4.50", "Total 4.50"])
        #expect(split.amounts(forPeople: 2, total: 4.50, currencyCode: "SGD").amounts == [2.25, 2.25])
    }

    @Test func tenDollarsBetweenThree() {
        var split = ReceiptSplit(ReceiptTextParser.parse(lines: ["Pizza 10.00", "Total 10.00"]))
        split.giveToEveryone(split.items[0].id, count: 3)
        let amounts = split.amounts(forPeople: 3, total: 10.00, currencyCode: "SGD").amounts
        #expect(amounts == [3.34, 3.33, 3.33])
    }
}

/// Σ shares == total, always: random items, quantities, prices, people,
/// and units counted or not.
struct SplitInvariantTests {
    @Test func sharesAlwaysAddUpExactly() {
        var rng = SplitMix64(seed: 2026)
        for _ in 0..<10_000 {
            let people = Int.random(in: 1...6, using: &rng)
            var raw = RawExtraction()
            raw.items = (0..<Int.random(in: 1...6, using: &rng)).map { index in
                RawExtraction.Item(name: "Dish \(index)", qty: Int.random(in: 1...5, using: &rng),
                                   total: Decimal(Int.random(in: 1...9_999, using: &rng)) / 100)
            }
            var split = ReceiptSplit(raw)
            for item in split.items {
                for person in 0..<people where Bool.random(using: &rng) { split.toggle(person, on: item.id) }
                if split.items.first(where: { $0.id == item.id })!.people.isEmpty { split.toggle(0, on: item.id) }
                if Bool.random(using: &rng) {
                    split.countUnits(true, on: item.id)
                    for person in 0..<people { split.setUnits(Int.random(in: 0...5, using: &rng), for: person, on: item.id) }
                }
            }
            let itemsTotal = split.itemsTotal
            let extra = Decimal(Int.random(in: 0...300, using: &rng)) / 100
            let total = itemsTotal + extra
            let result = split.amounts(forPeople: people, total: total, currencyCode: "SGD")
            #expect(result.unassigned == 0)
            #expect(result.amounts.reduce(0, +) == total)
            #expect(result.amounts.allSatisfy { $0 >= 0 })
        }
    }

    @Test func sameSplitInAnyOrderGivesTheSameAmounts() {
        let lines = ["Plain Prata (4x) 8.00", "Teh x3 4.50", "Total 12.50"]
        var forwards = ReceiptSplit(ReceiptTextParser.parse(lines: lines))
        var backwards = forwards
        for person in [0, 1, 2] { forwards.toggle(person, on: 0); forwards.toggle(person, on: 1) }
        for person in [2, 1, 0] { backwards.toggle(person, on: 1); backwards.toggle(person, on: 0) }
        forwards.countUnits(true, on: 0)
        backwards.countUnits(true, on: 0)
        #expect(forwards.amounts(forPeople: 3, total: 12.50, currencyCode: "SGD")
            == backwards.amounts(forPeople: 3, total: 12.50, currencyCode: "SGD"))
    }
}

/// A small seeded generator so the property test is the same every run.
struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
