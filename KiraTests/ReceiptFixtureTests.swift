import CoreGraphics
import Foundation
import Testing
@testable import Kira

/// One recognised fragment as stored in a fixture: text and box (Vision's
/// normalised coordinates, origin bottom left).
private struct StoredFragment: Decodable {
    let t: String
    let x, y, w, h: Double
}

private func fragments(_ json: String) throws -> [RecognizedFragment] {
    try JSONDecoder().decode([StoredFragment].self, from: Data(json.utf8)).map {
        RecognizedFragment(text: $0.t, box: CGRect(x: $0.x, y: $0.y, width: $0.w, height: $0.h))
    }
}

private func read(_ json: String) throws -> RawExtraction {
    ReceiptTextParser.parse(lines: ReceiptLineBuilder.lines(from: try fragments(json)))
}

private struct Expected: Equatable, CustomStringConvertible {
    let name: String
    let qty: Int
    let total: Decimal
    var description: String { "\(qty) × \(name) \(total)" }
}

private func items(_ raw: RawExtraction) -> [Expected] {
    raw.items.map { Expected(name: $0.name, qty: $0.qty, total: $0.total) }
}

private func arithmeticWarnings(_ raw: RawExtraction) -> [ReceiptWarning.Code] {
    ReceiptValidator.validate(raw, currency: "SGD").map(\.code)
        .filter { [.itemsSumMismatch, .totalMismatch, .itemCountMismatch].contains($0) }
}

/// The four analysed receipts, read from stored observations. Every receipt
/// that fails in real use should become one more of these.
struct ReceiptFixtureTests {
    /// Prices printed a little higher than their names, a "Date & Time" line,
    /// an orphan "(1x)" and dashed rules. The reader used to bind each price to
    /// the line above and lose the $2.00 Teh Tarik.
    @Test func mufiz() throws {
        let raw = try read(ReceiptFixtureData.mufiz)
        #expect(items(raw) == [
            Expected(name: "Nasi Briyani Ayam", qty: 1, total: 9.50),
            Expected(name: "Teh Tarik", qty: 1, total: 2.00),
            Expected(name: "Roti Prata", qty: 2, total: 3.00),
            Expected(name: "Milo Ais", qty: 1, total: 2.30),
        ])
        #expect(raw.subtotal == 16.80)
        #expect(raw.total == 16.80)
        #expect(raw.printedItemCount == 5)
        #expect(raw.reconciliationDelta == 0)
        #expect(arithmeticWarnings(raw).isEmpty)
    }

    /// The real Mufiz receipt (photo, 7 Dec 2026), read by both recognisers. Each
    /// price is printed at the top of its box, nearly a row above its name; the
    /// document reader's own table paired $2.00 with "Date & Time" and merged
    /// Plain and Egg Prata. "Total Items: 8" counts the pieces.
    @Test(arguments: [ReceiptFixtureData.mufizPhotoVision, ReceiptFixtureData.mufizPhotoDocument])
    func mufizPhoto(observations: String) throws {
        let raw = try read(observations)
        #expect(items(raw) == [
            Expected(name: "Plain Prata", qty: 2, total: 2.00),
            Expected(name: "Egg Prata", qty: 2, total: 4.00),
            Expected(name: "Plaster Prata", qty: 1, total: 2.00),
            Expected(name: "Bomb Prata (2 pcs)", qty: 1, total: 4.00),
            Expected(name: "Ice Teh Cino", qty: 1, total: 3.00),
            Expected(name: "Plain Dosai", qty: 1, total: 1.80),
        ])
        #expect(raw.subtotal == Decimal(string: "16.80"))
        #expect(raw.total == Decimal(string: "16.80"))
        #expect(raw.printedItemCount == 8)
        #expect(raw.priceConvention == .lineTotal)
        #expect(raw.reconciliationDelta == 0)
        #expect(arithmeticWarnings(raw).isEmpty)
    }

    /// Chinese on its own line under the English name, "x2" priced for the line,
    /// "10串" a pack size, service charge then GST on top.
    @Test func maLa() throws {
        let raw = try read(ReceiptFixtureData.mala)
        #expect(items(raw) == [
            Expected(name: "Mala Xiang Guo", qty: 1, total: 58.80),
            Expected(name: "Rice", qty: 2, total: 2.00),
            Expected(name: "羊肉串 10串", qty: 1, total: 18.00),
            Expected(name: "Cucumber Salad", qty: 1, total: 8.50),
            Expected(name: "Wang Lao Ji", qty: 2, total: 5.60),
            Expected(name: "Fried Rice", qty: 1, total: 12.00),
            Expected(name: "Kung Pao Chicken 宫保鸡丁", qty: 1, total: 18.80),
            Expected(name: "Tea", qty: 4, total: 7.60),
        ])
        #expect(raw.priceConvention == .lineTotal)
        #expect(raw.charges.map(\.amount) == [13.13, 13.00])
        #expect(raw.charges.map(\.rate) == [0.10, 0.09])
        #expect(raw.total == Decimal(string: "157.43"))
        #expect(raw.reconciliationDelta == 0)
        #expect(arithmeticWarnings(raw).isEmpty)
    }

    /// An app screenshot: no rules, each quantity on a "− 2 +" stepper under its item.
    @Test func oddle() throws {
        let raw = try read(ReceiptFixtureData.oddle)
        #expect(items(raw) == [
            Expected(name: "Truffle Fries", qty: 2, total: 25.00),
            Expected(name: "Chicken Wings", qty: 1, total: 16.00),
            Expected(name: "Iced Lemon Tea", qty: 3, total: 17.50),
        ])
        #expect(raw.total == 58.50)
        #expect(raw.reconciliationDelta == 0)
        #expect(arithmeticWarnings(raw).isEmpty)
    }

    /// The same "x2" as Ma La, but the price is for one cup. "+GST" is printed
    /// with a plus yet already inside the prices: adding it would overcharge.
    @Test func chagee() throws {
        let raw = try read(ReceiptFixtureData.chagee)
        #expect(raw.priceConvention == .unitPrice)
        #expect(items(raw) == [
            Expected(name: "Jasmine Milk Tea", qty: 2, total: 13.80),
            Expected(name: "Peach Oolong", qty: 1, total: 8.40),
        ])
        #expect(raw.items.first?.unitPrice == 6.90)
        #expect(raw.charges.map(\.label) == ["Packaging Fee"])
        #expect(raw.lines.first { $0.name.contains("GST") }?.kind == .includedCharge)
        #expect(raw.total == 22.30)
        #expect(raw.reconciliationDelta == 0)
        #expect(arithmeticWarnings(raw).isEmpty)
    }

    /// The scanned receipts carry straight through to the split amounts.
    @Test func chageeSplitsToTheCent() throws {
        var split = ReceiptSplit(try read(ReceiptFixtureData.chagee))
        split.toggle(0, on: 0)
        split.toggle(1, on: 1)
        let result = split.amounts(forPeople: 2, total: 22.30, currencyCode: "SGD")
        #expect(result.unassigned == 0)
        #expect(result.amounts.reduce(0, +) == 22.30)
    }
}

/// The individual readings the fixtures rely on.
struct ReceiptReadingTests {
    @Test func decimalCommasAreRead() {
        #expect(ReceiptTextParser.amounts(in: "Laksa  $16,80").map(\.value) == [16.80])
        #expect(ReceiptTextParser.amounts(in: "Total  1.204,00").map(\.value) == [1204.00])
        #expect(ReceiptTextParser.amounts(in: "Total  1,204.00").map(\.value) == [1204.00])
        // A thousands comma without decimals is not money.
        #expect(ReceiptTextParser.amounts(in: "Points 1,204").isEmpty)
    }

    @Test func lookalikeLettersAreFoldedOnlyInLatinWords() {
        #expect(ReceiptTextParser.foldLookalikes("Kopі  1.80") == "Kopi  1.80")
        // Real Cyrillic stays as it is.
        #expect(ReceiptTextParser.foldLookalikes("Борщ  8.00") == "Борщ  8.00")
    }

    @Test(arguments: [
        ("3x Kopi", 3, "Kopi"), ("3 x Kopi", 3, "Kopi"), ("Kopi x2", 2, "Kopi"), ("Kopi (2x)", 2, "Kopi"),
        ("Kopi (x2)", 2, "Kopi"), ("2 Kopi", 2, "Kopi"), ("100 Plus", 1, "100 Plus"),
        ("6 pcs Gyoza", 1, "6 pcs Gyoza"), ("6pcs Gyoza", 1, "6pcs Gyoza"), ("Gyoza 6 pcs", 1, "Gyoza 6 pcs"),
        ("羊肉串 10串", 1, "羊肉串 10串"), ("Coke 330ml", 1, "Coke 330ml"),
    ])
    func quantities(label: String, qty: Int, name: String) {
        let (found, rest) = ReceiptTextParser.quantity(in: label)
        #expect(found == qty)
        #expect(rest == name)
    }

    @Test func quantitiesOnTheirOwnLine() {
        #expect(ReceiptTextParser.standaloneQuantity(in: "(1x)") == 1)
        #expect(ReceiptTextParser.standaloneQuantity(in: "x 2") == 2)
        #expect(ReceiptTextParser.standaloneQuantity(in: "−  3  +") == 3)
        #expect(ReceiptTextParser.standaloneQuantity(in: "Qty: 4") == 4)
        #expect(ReceiptTextParser.standaloneQuantity(in: "Teh Tarik") == nil)
    }

    @Test func aQuantityLineAboveAnItemIsKeptForIt() {
        let raw = ReceiptTextParser.parse(lines: ["(2x)", "Kopi  3.60", "Total  3.60"])
        #expect(raw.items.map(\.qty) == [2])
    }

    @Test func aNameAboveItsPriceLine() {
        let raw = ReceiptTextParser.parse(lines: ["Chicken Rice", "2 x 4.50  9.00", "Total  9.00"])
        #expect(raw.items.map(\.name) == ["Chicken Rice"])
        #expect(raw.items.map(\.qty) == [2])
        #expect(raw.items.map(\.total) == [9.00])
    }

    @Test func labelsWithoutAPriceAreNotJoinedToAnItem() {
        let raw = ReceiptTextParser.parse(lines: ["Laksa  6.50", "Table 12", "Total  6.50"])
        #expect(raw.items.map(\.name) == ["Laksa"])
    }

    @Test func printedItemCounts() {
        #expect(ReceiptTextParser.printedItemCount(in: ["Total Qty: 5"]) == 5)
        #expect(ReceiptTextParser.printedItemCount(in: ["No. of Items 3"]) == 3)
        #expect(ReceiptTextParser.printedItemCount(in: ["4 Items"]) == 4)
        #expect(ReceiptTextParser.printedItemCount(in: ["Total  4.50"]) == nil)
    }

    @Test func taxSaidToBeIncludedIsNotAddedOn() {
        let raw = ReceiptTextParser.parse(lines: ["Laksa  10.90", "Total  10.90", "Incl. GST 9%  0.90"])
        #expect(raw.charges.isEmpty)
        #expect(raw.lines.last?.kind == .includedCharge)
    }

    @Test func taxThatAddsUpOnTopStaysACharge() {
        let raw = ReceiptTextParser.parse(lines: ["Laksa  10.00", "Subtotal  10.00", "GST 9%  0.90", "Total  10.90"])
        #expect(raw.charges.map(\.amount) == [0.90])
        #expect(raw.reconciliationDelta == 0)
    }

    @Test func decimalsSplitByAGapAreJoined() {
        #expect(ReceiptTextParser.joinSplitDecimals("Total Amount  $16. 80") == "Total Amount  $16.80")
        #expect(ReceiptTextParser.joinSplitDecimals("Sub Total  $16, 80") == "Sub Total  $16,80")
        #expect(ReceiptTextParser.joinSplitDecimals("Table 3. 15 people") == "Table 3. 15 people")
    }

    @Test func theReadingCloserToAddingUpWins() {
        var off = RawExtraction(); off.reconciliationDelta = 2
        var exact = RawExtraction(); exact.reconciliationDelta = 0
        let unchecked = RawExtraction()
        #expect(ReceiptReconciler.closerToAddingUp(off, exact).reconciliationDelta == 0)
        #expect(ReceiptReconciler.closerToAddingUp(unchecked, off).reconciliationDelta == 2)
        #expect(ReceiptReconciler.closerToAddingUp(exact, off).reconciliationDelta == 0)
    }

    @Test func rulesAndLonePrices() {
        #expect(ReceiptLineBuilder.isRule("------------"))
        #expect(ReceiptLineBuilder.isRule("= = = = = ="))
        #expect(!ReceiptLineBuilder.isRule("Total"))
        #expect(ReceiptLineBuilder.isLonePrice(RecognizedFragment(text: "$16.80", box: .zero)))
        #expect(!ReceiptLineBuilder.isLonePrice(RecognizedFragment(text: "Laksa 6.50", box: .zero)))
    }

    /// A price never binds across a dashed rule, even when it is closest to the line beyond it.
    @Test func pricesStayInsideTheirBand() {
        let rows: [RecognizedFragment] = [
            RecognizedFragment(text: "Laksa", box: CGRect(x: 0.1, y: 0.80, width: 0.3, height: 0.02)),
            RecognizedFragment(text: "------------", box: CGRect(x: 0.05, y: 0.7975, width: 0.9, height: 0.005)),
            // Nearer Laksa (0.013 away) than Subtotal (0.021), but below the rule.
            RecognizedFragment(text: "6.50", box: CGRect(x: 0.75, y: 0.787, width: 0.1, height: 0.02)),
            RecognizedFragment(text: "Subtotal", box: CGRect(x: 0.1, y: 0.766, width: 0.3, height: 0.02)),
        ]
        #expect(ReceiptLineBuilder.lines(from: rows) == ["Laksa", "Subtotal  6.50"])
    }
}
