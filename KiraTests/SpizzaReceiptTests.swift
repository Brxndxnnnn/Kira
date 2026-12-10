import Foundation
import Testing
@testable import Kira

/// The Spizza Jalan Kayu receipt from the bug report: a service charge above the
/// subtotal, a "Total Tax" line before the real total, a 1-for-1 pizza, and
/// combo-budget lines that aren't part of the bill. Paid $31.12 by card, because
/// a $3.65 combo budget covered the rest of the $34.77.
struct SpizzaReceiptTests {
    static let lines = [
        "SPIZZA JALAN KAYU",
        "1-FOR-1 PIZZA",
        "Large 12ịḷỏiPizza $29.00",
        "Regular Thin Crust",
        "Tara (Meat)",
        "Service Charge $2.90",
        "Subtotal $31.90",
        "Total Tax (9% GST) $2.87",
        "Total: $34.77",
        "Customer Paid Combo Budget $3.65",
        "Total Paid $3.65",
    ]

    private func d(_ text: String) -> Decimal { Decimal(string: text)! }

    @Test func readsEveryLineAsWhatItIs() {
        let raw = ReceiptTextParser.parse(lines: Self.lines)
        var kinds: [String: ReceiptLine.Kind] = [:]
        for line in raw.lines where line.amount != nil { kinds[line.name] = line.kind }
        #expect(kinds["Service Charge"] == .charge)
        #expect(kinds["Subtotal"] == .subtotal)
        #expect(kinds["Total Tax (9% GST)"] == .charge)
        #expect(kinds["Total"] == .total)
        #expect(kinds["Customer Paid Combo Budget"] == .ignored)
        #expect(kinds["Total Paid"] == .ignored)
    }

    @Test func figuresAddUp() {
        let raw = ReceiptTextParser.parse(lines: Self.lines)
        #expect(raw.total == d("34.77"))
        #expect(raw.subtotal == d("31.90"))
        #expect(raw.charges.map(\.amount) == [d("2.90"), d("2.87")])
        #expect(raw.charges.map(\.inSubtotal) == [true, false])
        #expect(raw.itemsSubtotal == d("29.00"))
        let arithmetic = ReceiptValidator.validate(raw, currency: "SGD").map(\.code)
            .filter { [.itemsSumMismatch, .totalMismatch, .itemExceedsTotal, .missingTotal].contains($0) }
        #expect(arithmetic.isEmpty)
    }

    @Test func pizzaIsTwoPizzasWithAReadableName() {
        let raw = ReceiptTextParser.parse(lines: Self.lines)
        #expect(raw.items.count == 1)
        #expect(raw.items[0].qty == 2)
        #expect(raw.items[0].total == d("29.00"))
        #expect(raw.items[0].name.hasPrefix("Large 12\" Pizza"))

        // One pizza each.
        var split = ReceiptSplit(raw)
        split.toggle(0, on: split.items[0].id)
        split.toggle(1, on: split.items[0].id)
        split.countUnits(true, on: split.items[0].id)
        #expect(split.items[0].unitCounts == [0: 1, 1: 1])
        #expect(ReceiptSplit.unitPrices(of: split.items[0], minorUnitDigits: 2) == [d("14.50"), d("14.50")])
    }

    @Test func receiptTotalDifferentFromWhatWasPaidIsFlagged() {
        let raw = ReceiptTextParser.parse(lines: Self.lines)
        let paidLess = ReceiptValidator.validate(raw, currency: "SGD", paidAmount: d("31.12"), paidCurrency: "SGD")
        #expect(paidLess.contains { $0.code == .paymentMismatch })
        let paidAll = ReceiptValidator.validate(raw, currency: "SGD", paidAmount: d("34.77"), paidCurrency: "SGD")
        #expect(!paidAll.contains { $0.code == .paymentMismatch })
    }

    @Test func splitSharesOutWhatWasPaidWithNothingLeftOver() {
        var split = ReceiptSplit(ReceiptTextParser.parse(lines: Self.lines))
        split.giveToEveryone(split.items[0].id, count: 2)
        #expect(split.printedTotal == d("34.77"))

        let paid = split.amounts(forPeople: 2, total: d("31.12"), currencyCode: "SGD")
        #expect(paid.amounts == [d("15.56"), d("15.56")])
        #expect(paid.unassigned == 0)

        let full = split.amounts(forPeople: 2, total: d("34.77"), currencyCode: "SGD")
        #expect(full.amounts.sorted() == [d("17.38"), d("17.39")])
        #expect(full.amounts.reduce(0, +) == d("34.77"))
        #expect(full.unassigned == 0)
    }

    @Test func ignoredLinesChangeNothing() {
        let with = ReceiptTextParser.parse(lines: Self.lines)
        let without = ReceiptTextParser.parse(lines: Self.lines.filter { !$0.contains("Paid") })
        #expect(with.items == without.items)
        #expect(with.charges == without.charges)
        #expect(with.subtotal == without.subtotal)
        #expect(with.total == without.total)
    }
}

struct ReceiptTotalAndTaxLineTests {
    @Test(arguments: ["Total Tax (9% GST)", "Total GST", "TOTAL TAX", "GST 9%"])
    func taxLinesAreCharges(_ label: String) {
        #expect(ReceiptTextParser.classify(label) == .charge)
    }

    @Test(arguments: ["Total", "Grand Total", "Total (incl. GST)", "Total Inclusive GST", "Amount Due"])
    func totalLinesAreTotals(_ label: String) {
        #expect(ReceiptTextParser.classify(label) == .total)
    }

    @Test func aChargeAboveTheSubtotalThatIsntInItIsAddedOn() {
        let raw = ReceiptTextParser.parse(lines: ["Kopi $10.00", "Service Charge $1.00", "Subtotal $10.00", "Total $11.00"])
        #expect(raw.charges.map(\.inSubtotal) == [false])
        #expect(raw.itemsSubtotal == 10)
        let arithmetic = ReceiptValidator.validate(raw, currency: "SGD").map(\.code)
            .filter { [.itemsSumMismatch, .totalMismatch].contains($0) }
        #expect(arithmetic.isEmpty)
    }

    @Test func buyOneGetOneIsTwo() {
        let raw = ReceiptTextParser.parse(lines: ["Buy 1 Get 1 Iced Latte $6.40", "Total $6.40"])
        #expect(raw.items.map(\.qty) == [2])
    }

    @Test func inchMarkMisreadAsAccentsIsRepaired() {
        #expect(ReceiptTextParser.repairInchMarks("Large 12ịḷỏiPizza") == "Large 12\" Pizza")
    }

    @Test(arguments: ["Phở bò 2 tô", "Cà phê sữa đá", "Crème brûlée 2pcs", "Large 12\" Pizza"])
    func ordinaryTextIsLeftAlone(_ text: String) {
        #expect(ReceiptTextParser.repairInchMarks(text) == text)
    }
}
