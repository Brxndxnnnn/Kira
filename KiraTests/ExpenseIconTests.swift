import Foundation
import SwiftData
import Testing
@testable import Kira

struct MonogramTests {
    @Test(arguments: [
        ("Tan Ah Kow", true, "TA"),
        ("lim mei ling", true, "LM"),
        ("Madonna", true, "M"),
        ("Hawker Chan", false, "H"),
        ("7-Eleven", false, "E"),
        ("  ", false, nil),
        ("1234", true, nil),
    ] as [(String, Bool, String?)])
    func letters(_ name: String, _ isPerson: Bool, _ expected: String?) {
        #expect(Monogram.letters(for: name, isPerson: isPerson) == expected)
    }

    @Test func aNameKeepsItsColour() {
        #expect(Monogram.colorHex(for: "Tan Ah Kow") == Monogram.colorHex(for: "TAN AH KOW"))
        #expect(Monogram.colorHex(for: "Tan Ah Kow") != Palette.slate)
    }
}

@MainActor
struct ExpenseIconTests {
    @Test func iconForEachKindOfEntry() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)

        let categorised = Expense(amount: 5, merchant: "Toast Box", category: food, source: .applePay)
        #expect(ExpenseIcon.style(for: categorised) == .category)

        let person = Expense(amount: 45, merchant: "Tan Ah Kow", source: .payNow)
        #expect(ExpenseIcon.style(for: person) == .letters("TA", colorHex: Monogram.colorHex(for: "Tan Ah Kow")))

        let merchant = Expense(amount: 0, merchant: "Hawker Chan", source: .applePay)
        #expect(ExpenseIcon.style(for: merchant) == .letters("H", colorHex: Monogram.colorHex(for: "Hawker Chan")))

        // Kira's own placeholder name gives no letters; the payment method stands in.
        let payLah = Expense(amount: 0, merchant: RawCapture.payLahTransferName, source: .payLah)
        #expect(ExpenseIcon.style(for: payLah) == .symbol(ExpenseSource.payLah.symbol))

        let unknown = Expense(amount: 42.8, merchant: "", source: .applePay)
        #expect(ExpenseIcon.style(for: unknown) == .symbol(ExpenseSource.applePay.symbol))

        let received = Expense(amount: 15, merchant: "Lim Mei Ling", source: .payNow, kind: .received)
        #expect(ExpenseIcon.style(for: received) == .received)
    }
}
