import Foundation
import Testing
@testable import Kira

/// A scanned receipt filling in the Split Bill sheet's amounts.
struct ReceiptSplitTests {
    /// Kopi Corner: 14.30 of items, 10% service then 9% GST, 17.15 paid.
    private func kopiCorner() -> ReceiptSplit {
        ReceiptSplit(ReceiptTextParser.parse(lines: [
            "KOPI CORNER PTE LTD", "Laksa  6.50", "2 x Kopi  1.80  3.60", "Kaya Toast Set  4.20",
            "Subtotal  14.30", "Service Charge 10%  1.43", "GST 9%  1.42", "Total  S$17.15",
        ]))
    }

    @Test func readsTheItemsAndSubtotal() {
        let receipt = kopiCorner()
        #expect(receipt.items.map(\.total) == [6.50, 3.60, 4.20])
        #expect(receipt.items[1].qty == 2)
        #expect(receipt.subtotal == 14.30)
        #expect(receipt.unassignedItemCount == 3)
    }

    @Test func itemsBecomeAmountsWithChargesInProportion() throws {
        var receipt = kopiCorner()
        receipt.toggle(0, on: 0)          // Laksa: you
        receipt.toggle(0, on: 1)          // Kopi: you and Person 2
        receipt.toggle(1, on: 1)
        receipt.toggle(1, on: 2)          // Kaya toast: Person 2
        let result = receipt.amounts(forPeople: 2, total: 17.15, currencyCode: "SGD")
        #expect(result.unassigned == 0)
        #expect(result.amounts.reduce(0, +) == 17.15)
        // You had 6.50 + 1.80 = 8.30 of 14.30, so 8.30 × 17.15 / 14.30.
        #expect(result.amounts == [9.95, 7.20])
        // The friend's rules accept it as an uneven split.
        #expect(SplitMath.isValid(total: 17.15, amounts: result.amounts))
    }

    @Test func anUnassignedItemIsNeverGivenToAnyone() {
        var receipt = kopiCorner()
        receipt.toggle(0, on: 0)
        receipt.toggle(1, on: 1)
        let result = receipt.amounts(forPeople: 2, total: 17.15, currencyCode: "SGD")
        #expect(result.unassigned > 0)
        #expect(!SplitMath.isValid(total: 17.15, amounts: result.amounts))
    }

    @Test func everyoneSharesADishEqually() {
        var receipt = kopiCorner()
        for item in receipt.items { receipt.giveToEveryone(item.id, count: 3) }
        let result = receipt.amounts(forPeople: 3, total: 17.15, currencyCode: "SGD")
        #expect(result.unassigned == 0)
        #expect(result.amounts.reduce(0, +) == 17.15)
        #expect(result.amounts.allSatisfy { $0 == 5.72 || $0 == 5.71 })
    }

    @Test func removingAPersonForgetsTheirItems() {
        var receipt = kopiCorner()
        receipt.toggle(2, on: 0)
        receipt.keepPeople(below: 2)
        #expect(receipt.items[0].people.isEmpty)
    }

    @Test func whoHadHowManyChangesTheAmounts() {
        var receipt = kopiCorner()
        receipt.toggle(0, on: 1)                      // 2 × Kopi 3.60: you and Person 2
        receipt.toggle(1, on: 1)
        #expect(receipt.items[1].canSetUnits)
        receipt.countUnits(true, on: 1)
        #expect(receipt.items[1].unitCounts == [0: 1, 1: 1])
        receipt.setUnits(2, for: 0, on: 1)            // only 1 is left for you
        #expect(receipt.items[1].unitCounts == [0: 1, 1: 1])
        receipt.setUnits(0, for: 1, on: 1)
        receipt.setUnits(2, for: 0, on: 1)            // you had both
        #expect(receipt.items[1].unitCounts == [0: 2, 1: 0])
        receipt.toggle(0, on: 0)
        receipt.toggle(1, on: 2)
        let result = receipt.amounts(forPeople: 2, total: 17.15, currencyCode: "SGD")
        #expect(result.unassigned == 0)
        #expect(result.amounts.reduce(0, +) == 17.15)
        // You had 6.50 + 3.60 = 10.10 of 14.30.
        #expect(result.amounts == [12.11, 5.04])
    }

    @Test func unitPricesAddUpExactly() {
        let receipt = ReceiptSplit(ReceiptTextParser.parse(lines: ["3 x Iced Lemon Tea  17.50", "Total  17.50"]))
        #expect(ReceiptSplit.unitPrices(of: receipt.items[0], minorUnitDigits: 2) == [5.84, 5.83, 5.83])
    }

    @Test func turningUnitsOffGoesBackToAnEvenSplit() {
        var receipt = kopiCorner()
        receipt.toggle(0, on: 1)
        receipt.toggle(1, on: 1)
        receipt.countUnits(true, on: 1)
        receipt.countUnits(false, on: 1)
        #expect(receipt.items[1].unitCounts == nil)
        // Down to one person: nothing to count.
        receipt.countUnits(true, on: 1)
        receipt.toggle(1, on: 1)
        #expect(receipt.items[1].unitCounts == nil)
    }

    @Test func withoutASubtotalTheItemsStandIn() {
        var receipt = ReceiptSplit(ReceiptTextParser.parse(lines: ["Noodles  10.00", "Rice  5.00", "Total  16.50"]))
        #expect(receipt.subtotal == nil)
        receipt.toggle(0, on: 0)
        receipt.toggle(1, on: 1)
        let result = receipt.amounts(forPeople: 2, total: 16.50, currencyCode: "SGD")
        #expect(result.amounts == [11.00, 5.50])
        #expect(result.unassigned == 0)
    }
}
