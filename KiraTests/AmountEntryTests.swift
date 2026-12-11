import Foundation
import Testing
@testable import Kira

struct AmountEntryTests {
    private func typed(_ keys: String) -> AmountEntry {
        var entry = AmountEntry()
        for key in keys {
            switch key {
            case ".": entry.appendDecimalSeparator()
            case "<": entry.deleteLast()
            default: entry.append(digit: key.wholeNumberValue!)
            }
        }
        return entry
    }

    @Test func startsEmpty() {
        let entry = AmountEntry()
        #expect(entry.isEmpty)
        #expect(entry.value == 0)
        #expect(entry.display() == "$0")
    }

    @Test func typesDollarsAndCents() {
        let entry = typed("12.50")
        #expect(entry.value == Decimal(string: "12.50"))
        #expect(entry.display() == "$12.50")
    }

    @Test func keepsTrailingSeparatorAndZerosAsTyped() {
        #expect(typed("12.").display() == "$12.")
        #expect(typed("12.5").display() == "$12.5")
        #expect(typed("12.0").display() == "$12.0")
        #expect(typed("12.").value == 12)
    }

    @Test func separatorFirstBecomesZeroPoint() {
        let entry = typed(".5")
        #expect(entry.text == "0.5")
        #expect(entry.value == Decimal(string: "0.5"))
    }

    @Test func dropsLeadingZeros() {
        #expect(typed("007").text == "7")
        #expect(typed("0").text == "0")
        #expect(typed("0.07").value == Decimal(string: "0.07"))
    }

    @Test func rejectsSecondSeparator() {
        var entry = typed("1.2")
        let accepted = entry.appendDecimalSeparator()
        #expect(accepted == false)
        #expect(entry.text == "1.2")
    }

    @Test func limitsFractionToTwoDigits() {
        var entry = typed("1.23")
        let accepted = entry.append(digit: 4)
        #expect(accepted == false)
        #expect(entry.value == Decimal(string: "1.23"))
    }

    @Test func limitsIntegerDigits() {
        var entry = typed("1234567")
        let eighthDigit = entry.append(digit: 8)
        #expect(eighthDigit == false)
        #expect(entry.value == 1_234_567)
        // The fraction can still be typed at the integer limit.
        let separator = entry.appendDecimalSeparator()
        let fractionDigit = entry.append(digit: 9)
        #expect(separator && fractionDigit)
        #expect(entry.value == Decimal(string: "1234567.9"))
    }

    @Test func rejectsOutOfRangeDigits() {
        var entry = AmountEntry()
        let tooHigh = entry.append(digit: 10)
        let negative = entry.append(digit: -1)
        #expect(tooHigh == false)
        #expect(negative == false)
        #expect(entry.isEmpty)
    }

    @Test func deletesBackToEmpty() {
        #expect(typed("12.5<").text == "12.")
        #expect(typed("12.5<<").text == "12")
        #expect(typed("0.<").isEmpty)
        #expect(typed("5<<<").isEmpty)
    }

    @Test func groupsThousandsInDisplay() {
        #expect(typed("1234567.89").display() == "$1,234,567.89")
    }

    @Test func showsForeignCurrencySymbol() {
        #expect(typed("5").display(currency: "USD") == "US$5")
    }

    @Test func initialisesFromExistingAmount() {
        #expect(AmountEntry(amount: Decimal(string: "12.50")!).text == "12.50")
        #expect(AmountEntry(amount: Decimal(string: "10.9")!).text == "10.90")
        #expect(AmountEntry(amount: 40).text == "40")
        #expect(AmountEntry(amount: Decimal(string: "100.00")!).text == "100")
        #expect(AmountEntry(amount: Decimal(string: "3.456")!).text == "3.46")
        #expect(AmountEntry(amount: 0).isEmpty)
    }

    /// 0.1 + 0.2 style inputs must stay exact: the keypad never touches floating point.
    @Test func valueIsExactDecimal() {
        #expect(typed("0.1").value + typed("0.2").value == Decimal(string: "0.3"))
        #expect(typed("19.99").value * 3 == Decimal(string: "59.97"))
    }

    /// The system number pad hands over the whole field each time.
    @Test(arguments: [
        ("12.50", "12.50"), ("05", "5"), (".5", "0.5"), ("12,5", "12.5"), ("", ""), ("1234567", "1234567"),
    ])
    func acceptsWhatTheKeyboardTypes(_ typed: String, _ kept: String) {
        var entry = AmountEntry()
        let accepted = entry.replace(with: typed)
        #expect(accepted)
        #expect(entry.text == kept)
    }

    @Test(arguments: ["12.505", "1.2.3", "12a", "$12", "-5", "12345678", "１２"])
    func rejectsWhatBreaksTheRulesAndKeepsTheAmount(_ typed: String) {
        var entry = AmountEntry()
        entry.replace(with: "12.5")
        let accepted = entry.replace(with: typed)
        #expect(!accepted)
        #expect(entry.text == "12.5", "a rejected edit changes nothing")
    }
}
