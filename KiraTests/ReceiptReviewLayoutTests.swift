import Foundation
import Testing
@testable import Kira

struct ReceiptReviewLayoutTests {
    private func layout(_ lines: [String]) -> (RawExtraction, ReceiptReviewLayout) {
        let raw = ReceiptTextParser.parse(lines: lines)
        return (raw, ReceiptReviewLayout(raw, currency: "SGD"))
    }

    @Test func spizzaOpensCleanWithOnlyTheItemShowing() {
        let (_, layout) = layout(SpizzaReceiptTests.lines)
        #expect(layout.items.map(\.name).first?.hasPrefix("Large 12\" Pizza") == true)
        #expect(layout.charges.map(\.name) == ["Service Charge", "Total Tax (9% GST)"])
        #expect(layout.total?.amount == Decimal(string: "34.77"))
        #expect(layout.check == .matches)
        #expect(!layout.startsOpen)
        #expect(layout.foldedTitle == "3 other lines not counted")
        #expect(layout.excluded.map(\.reason) == [.subtotal, .payment, .payment])
    }

    @Test func aMismatchOpensTheFoldedLines() {
        // The Total line left out by hand: the folded lines must open.
        var (raw, _) = layout(SpizzaReceiptTests.lines)
        let totalID = raw.lines.first { $0.kind == .total }!.id
        raw.lines[raw.lines.firstIndex { $0.id == totalID }!].kind = .ignored
        raw.lines[raw.lines.firstIndex { $0.name == "Customer Paid Combo Budget" }!].kind = .total
        raw.reassemble()
        let layout = ReceiptReviewLayout(raw, currency: "SGD")
        #expect(layout.check == .mismatch(counted: Decimal(string: "34.77")!, printed: Decimal(string: "3.65")!))
        #expect(layout.startsOpen)
    }

    @Test func noTotalOpensTheFoldedLines() {
        let (_, layout) = layout(["Kopi $1.80", "Cash $2.00"])
        #expect(layout.check == .noTotal)
        #expect(layout.startsOpen)
    }

    @Test func noItemsShowsEverything() {
        let (_, layout) = layout(["Cash $10.00", "Change $2.00", "Total $8.00"])
        #expect(layout.noItemsFound)
        #expect(layout.startsOpen)
    }

    @Test func nothingLeftOutMeansNoFoldedRow() {
        let (_, layout) = layout(["Kopi $1.80", "Kaya Toast $2.40", "Total $4.20"])
        #expect(!layout.hasFoldedLines)
        #expect(layout.check == .matches)
    }

    @Test func countingALineMovesItAndUpdatesTheCheck() {
        var (raw, before) = layout(["Kopi $1.80", "Kaya Toast $2.40", "Voucher $2.40", "Total $6.60"])
        #expect(before.check == .mismatch(counted: Decimal(string: "4.20")!, printed: Decimal(string: "6.60")!))
        let voucher = raw.lines.firstIndex { $0.name == "Voucher" }!
        raw.lines[voucher].kind = .item
        raw.reassemble()
        let after = ReceiptReviewLayout(raw, currency: "SGD")
        #expect(after.items.count == 3)
        #expect(!after.hasFoldedLines)
        #expect(after.check == .matches)
    }

    @Test func foldingNeverChangesAnAmount() {
        // The layout only reads the extraction; both orders give the same figures.
        let (raw, layout) = layout(SpizzaReceiptTests.lines)
        let sum = raw.items.reduce(Decimal.zero) { $0 + $1.total } + raw.charges.reduce(Decimal.zero) { $0 + $1.amount }
        #expect(layout.check == .matches)
        #expect(sum == raw.total)
    }
}

struct ReceiptClassifierSpecTests {
    @Test(arguments: ["Sub-Total", "SUB TOTAL", "Subtotal:", "Subtotal"])
    func subtotalSpellings(_ label: String) {
        let trimmed = label.trimmingCharacters(in: CharacterSet(charactersIn: ":"))
        #expect(ReceiptTextParser.classify(trimmed) == .subtotal)
    }

    @Test(arguments: ["Total Recall DVD", "Total Gym Pass"])
    func namesStartingWithTotalAreItems(_ label: String) {
        #expect(ReceiptTextParser.classify(label) == .item)
    }

    @Test(arguments: ["Total", "TOTAL SGD", "Total Amount Due", "Total (incl. GST)", "Total Items", "Grand Total", "Nett Total"])
    func totalLines(_ label: String) {
        #expect(ReceiptTextParser.classify(label) == .total)
    }

    @Test func itemNamedTotalIsCountedOnAReceipt() {
        let raw = ReceiptTextParser.parse(lines: ["Total Recall DVD $19.90", "Total $19.90"])
        #expect(raw.items.map(\.name) == ["Total Recall DVD"])
        #expect(raw.total == Decimal(string: "19.90"))
    }

    @Test func priceAndKeywordlessLineIsLeftOut() {
        let raw = ReceiptTextParser.parse(lines: ["Thank you, see you again", "Kopi $1.80", "Total $1.80"])
        #expect(raw.lines.first?.kind == .ignored)
    }

    @Test func reasons() {
        let raw = ReceiptTextParser.parse(lines: [
            "Kopi $1.80", "Subtotal $1.80", "Total $1.80", "Visa $1.80", "Voucher $0.50", "Rounding $0.00", "Table 12 $0.00", "Total $1.80",
        ])
        let reasons = raw.lines.compactMap { ReceiptTextParser.exclusionReason(for: $0, in: raw.lines) }
        #expect(reasons == [.subtotal, .payment, .promotion, .rounding, .receiptInfo, .repeated])
    }
}
