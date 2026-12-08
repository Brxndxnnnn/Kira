import Foundation
import SwiftData
import Testing
@testable import Kira

struct SplitMathTests {
    @Test(arguments: [
        ("60", 4, ["15", "15", "15", "15"]),
        ("10", 3, ["3.34", "3.33", "3.33"]),
        ("0.05", 2, ["0.03", "0.02"]),
        ("100.01", 2, ["50.01", "50"]),
    ])
    func evenSharesAddUpExactly(_ total: String, _ count: Int, _ expected: [String]) {
        let shares = SplitMath.evenShares(of: Decimal(string: total)!, count: count)
        #expect(shares == expected.map { Decimal(string: $0)! })
        #expect(shares.reduce(0, +) == Decimal(string: total)!)
    }

    @Test func unevenSharesMustAddUpToTheBill() {
        #expect(SplitMath.isValid(total: 20, amounts: [8, 12]))
        #expect(!SplitMath.isValid(total: 20, amounts: [8, 11]), "a dollar short")
        #expect(!SplitMath.isValid(total: 20, amounts: [8, 13]), "a dollar over")
        #expect(!SplitMath.isValid(total: 20, amounts: [8, nil]), "an amount not entered")
        #expect(!SplitMath.isValid(total: 20, amounts: [28, -8]), "nobody owes a negative amount")
        #expect(!SplitMath.isValid(total: 20, amounts: [20]), "a split needs two people")
        #expect(SplitMath.isValid(total: 20, amounts: [20, 0]), "a friend who owes nothing is allowed")
        #expect(SplitMath.remaining(of: 20, after: [8, 10]) == 2)
    }

    @Test(arguments: [
        ("12.50", Decimal(string: "12.50")), ("12.5", Decimal(string: "12.5")), ("$12", Decimal(12)),
        ("1,200.00", Decimal(1200)), ("", nil), ("abc", nil), ("1.234", nil), ("1.2.3", nil), ("-5", nil),
    ] as [(String, Decimal?)])
    func typedAmounts(_ text: String, _ expected: Decimal?) {
        #expect(SplitMath.amount(from: text) == expected)
    }
}

@MainActor
struct SplitBillTests {
    private func bill(_ amount: Decimal, in context: ModelContext) -> Expense {
        let expense = Expense(amount: amount, merchant: "Jumbo Seafood", date: TestSupport.date(2026, 12, 5, hour: 20))
        context.insert(expense)
        return expense
    }

    private func received(_ amount: Decimal, from name: String, at date: Date, in context: ModelContext) -> Expense {
        let expense = Expense(amount: amount, merchant: name, date: date, source: .payNow, kind: .received)
        context.insert(expense)
        return expense
    }

    @Test func splittingEvenly() throws {
        let context = try TestSupport.makeContext()
        let dinner = bill(60, in: context)
        ExpenseEditor.split(dinner, into: SplitMath.evenShares(of: 60, count: 4).map { SplitDraft(name: "", amount: $0) }, evenly: true, in: context)

        #expect(dinner.isSplit)
        #expect(dinner.sortedShares.map(\.displayName) == ["You", "Person 2", "Person 3", "Person 4"])
        #expect(dinner.owedToYou == 45, "your own share isn't owed")
        #expect(dinner.sortedShares[0].isPaid)
        #expect(!dinner.splitNeedsUpdating)
    }

    @Test func splittingUnevenly() throws {
        let context = try TestSupport.makeContext()
        let dinner = bill(30, in: context)
        ExpenseEditor.split(dinner, into: [
            SplitDraft(name: "", amount: 10), SplitDraft(name: "Mei Ling", amount: 8), SplitDraft(name: "Wei Jie", amount: 12),
        ], evenly: false, in: context)
        #expect(dinner.friendShares.map(\.displayName) == ["Mei Ling", "Wei Jie"])
        #expect(dinner.owedToYou == 20)
    }

    @Test func payingBackByCashOrByLinkingMoneyReceived() throws {
        let context = try TestSupport.makeContext()
        let dinner = bill(45, in: context)
        ExpenseEditor.split(dinner, into: SplitMath.evenShares(of: 45, count: 3).map { SplitDraft(name: "", amount: $0) }, evenly: true, in: context)
        let (second, third) = (dinner.sortedShares[1], dinner.sortedShares[2])

        ExpenseEditor.markPaidInCash(second, in: context)
        #expect(second.isPaid && second.paidInCash)
        #expect(dinner.owedToYou == 15)

        let payNow = received(15, from: "Lim Mei Ling", at: TestSupport.date(2026, 12, 6), in: context)
        ExpenseEditor.link(third, to: payNow, in: context)
        #expect(third.payment === payNow)
        #expect(payNow.paysBack.map(\.persistentModelID) == [third.persistentModelID])
        #expect(dinner.owedToYou == 0)

        ExpenseEditor.markUnpaid(third, in: context)
        #expect(!third.isPaid)
        #expect(payNow.paysBack.isEmpty)
        #expect(dinner.owedToYou == 15)
    }

    @Test func deletingTheMoneyReceivedMakesTheShareUnpaidAgain() throws {
        let context = try TestSupport.makeContext()
        let dinner = bill(20, in: context)
        ExpenseEditor.split(dinner, into: [SplitDraft(name: "", amount: 10), SplitDraft(name: "", amount: 10)], evenly: true, in: context)
        let payNow = received(10, from: "Lim Mei Ling", at: TestSupport.date(2026, 12, 6), in: context)
        ExpenseEditor.link(dinner.sortedShares[1], to: payNow, in: context)

        ExpenseEditor.delete(payNow, in: context)
        #expect(dinner.sortedShares[1].payment == nil)
        #expect(dinner.owedToYou == 10)
    }

    @Test func deletingTheBillDeletesItsSplitButNotTheMoneyReceived() throws {
        let context = try TestSupport.makeContext()
        let dinner = bill(20, in: context)
        ExpenseEditor.split(dinner, into: [SplitDraft(name: "", amount: 10), SplitDraft(name: "", amount: 10)], evenly: true, in: context)
        let payNow = received(10, from: "Lim Mei Ling", at: TestSupport.date(2026, 12, 6), in: context)
        ExpenseEditor.link(dinner.sortedShares[1], to: payNow, in: context)

        ExpenseEditor.delete(dinner, in: context)
        #expect(try context.fetchCount(FetchDescriptor<SplitShare>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Expense>()) == 1)
        #expect(payNow.paysBack.isEmpty)
    }

    /// Changing the number of people or the amounts keeps who has paid.
    @Test func editingASplitKeepsWhoPaid() throws {
        let context = try TestSupport.makeContext()
        let dinner = bill(60, in: context)
        ExpenseEditor.split(dinner, into: SplitMath.evenShares(of: 60, count: 4).map { SplitDraft(name: "", amount: $0) }, evenly: true, in: context)
        ExpenseEditor.markPaidInCash(dinner.sortedShares[1], in: context)

        ExpenseEditor.split(dinner, into: SplitMath.evenShares(of: 60, count: 3).map { SplitDraft(name: "", amount: $0) }, evenly: true, in: context)
        #expect(dinner.splitShares.count == 3)
        #expect(try context.fetchCount(FetchDescriptor<SplitShare>()) == 3, "the removed person is deleted")
        #expect(dinner.sortedShares[1].paidInCash)
        #expect(dinner.owedToYou == 20)

        ExpenseEditor.removeSplit(from: dinner, in: context)
        #expect(!dinner.isSplit)
        #expect(try context.fetchCount(FetchDescriptor<SplitShare>()) == 0)
    }

    @Test func changingTheBillAmountRedividesAnEvenSplit() throws {
        let context = try TestSupport.makeContext()
        let dinner = bill(60, in: context)
        ExpenseEditor.split(dinner, into: SplitMath.evenShares(of: 60, count: 3).map { SplitDraft(name: "", amount: $0) }, evenly: true, in: context)

        let editor = ExpenseEditorViewModel(editing: dinner)
        editor.entry.append(digit: 0)   // 60 -> 600
        _ = editor.save(in: context)
        #expect(dinner.amount == 600)
        #expect(dinner.sortedShares.map(\.amount) == [200, 200, 200])
        #expect(!dinner.splitNeedsUpdating)
    }

    @Test func changingTheBillAmountFlagsAnUnevenSplit() throws {
        let context = try TestSupport.makeContext()
        let dinner = bill(20, in: context)
        ExpenseEditor.split(dinner, into: [SplitDraft(name: "", amount: 8), SplitDraft(name: "", amount: 12)], evenly: false, in: context)
        dinner.amount = 25
        #expect(dinner.splitNeedsUpdating)
    }

    /// Money received in the same amount comes first; money already tied to
    /// another share, received long before the bill, or in another currency doesn't show.
    @Test func paymentsOfferedForAShare() throws {
        let context = try TestSupport.makeContext()
        let dinner = bill(45, in: context)
        ExpenseEditor.split(dinner, into: SplitMath.evenShares(of: 45, count: 3).map { SplitDraft(name: "", amount: $0) }, evenly: true, in: context)
        let (second, third) = (dinner.sortedShares[1], dinner.sortedShares[2])

        let nearOdd = received(20, from: "A", at: TestSupport.date(2026, 12, 5, hour: 21), in: context)
        let laterMatch = received(15, from: "B", at: TestSupport.date(2026, 12, 7), in: context)
        let taken = received(15, from: "C", at: TestSupport.date(2026, 12, 6), in: context)
        let tooEarly = received(15, from: "D", at: TestSupport.date(2026, 11, 20), in: context)
        let foreign = received(15, from: "E", at: TestSupport.date(2026, 12, 6), in: context)
        foreign.currencyCode = "USD"
        let spent = Expense(amount: 15, merchant: "F", date: TestSupport.date(2026, 12, 6))
        context.insert(spent)
        ExpenseEditor.link(third, to: taken, in: context)

        let all = [nearOdd, laterMatch, taken, tooEarly, foreign, spent]
        #expect(ExpenseEditor.paymentCandidates(for: second, among: all).map(\.merchant) == ["B", "A"])
        #expect(ExpenseEditor.paymentCandidates(for: third, among: all).map(\.merchant).contains("C"), "a share's own payment still shows")
    }

    @Test func amountsKeepTheCurrencysDecimals() {
        #expect(SplitBillSheet.text(Decimal(string: "3.333")!, currency: "KWD") == "3.333")
        #expect(SplitBillSheet.text(Decimal(string: "3.3")!, currency: "KWD") == "3.30")
        #expect(SplitBillSheet.text(Decimal(string: "3.33")!, currency: "SGD") == "3.33")
        #expect(SplitBillSheet.text(Decimal(string: "333.33")!, currency: "JPY") == "333.33")
    }
}
