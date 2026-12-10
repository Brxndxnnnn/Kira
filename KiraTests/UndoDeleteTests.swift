import Foundation
import SwiftData
import Testing
@testable import Kira

@MainActor
struct UndoDeleteTests {
    @Test func undoPutsASplitBillBackAsItWas() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        let card = Card(name: "DBS Altitude Visa", colorHex: "#112233")
        context.insert(card)
        let dinner = TestSupport.addExpense("90", merchant: "Hawker Feast", category: food, card: card,
                                            date: TestSupport.date(2026, 3, 10, hour: 19), note: "Team dinner", in: context)
        dinner.categoryIsManual = true
        let payback = Expense(amount: 30, merchant: "Alex", date: TestSupport.date(2026, 3, 11), source: .payNow, kind: .received)
        context.insert(payback)
        for (order, name) in ["", "Alex", "Sam"].enumerated() {
            let share = SplitShare(name: name, amount: 30, order: order)
            context.insert(share)
            share.expense = dinner
        }
        dinner.sortedShares[1].payment = payback
        dinner.sortedShares[2].paidInCash = true
        try context.save()

        let deleted = ExpenseEditor.delete(dinner, in: context)
        #expect(deleted.summary == "Hawker Feast · $90.00")
        #expect(try context.fetchCount(FetchDescriptor<Expense>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<SplitShare>()) == 0)

        let back = deleted.restore(in: context)
        #expect(back.amount == 90 && back.note == "Team dinner" && back.categoryIsManual)
        #expect(back.category?.name == "Food & Drink" && back.card?.name == "DBS Altitude Visa")
        #expect(back.date == TestSupport.date(2026, 3, 10, hour: 19))
        #expect(back.sortedShares.map(\.name) == ["", "Alex", "Sam"])
        #expect(back.sortedShares[1].payment?.merchant == "Alex")
        #expect(back.sortedShares[2].paidInCash)
        #expect(payback.paysBack.count == 1)
    }

    @Test func undoingMoneyReceivedLinksItsShareAgain() throws {
        let context = try TestSupport.makeContext()
        let dinner = TestSupport.addExpense("60", merchant: "Dinner", date: TestSupport.date(2026, 3, 10), in: context)
        let share = SplitShare(name: "Alex", amount: 30, order: 1)
        context.insert(share)
        share.expense = dinner
        let payback = Expense(amount: 30, merchant: "Alex", date: TestSupport.date(2026, 3, 11), source: .payNow, kind: .received)
        context.insert(payback)
        share.payment = payback
        try context.save()

        let deleted = ExpenseEditor.delete(payback, in: context)
        #expect(deleted.summary == "Alex · +$30.00")
        #expect(share.payment == nil)
        let back = deleted.restore(in: context)
        #expect(share.payment === back)
    }

    @Test func somethingDeletedSinceIsLeftOut() throws {
        let context = try TestSupport.makeContext()
        let card = Card(name: "Old card", colorHex: "#112233")
        context.insert(card)
        let lunch = TestSupport.addExpense("12", merchant: "Lunch", card: card, date: TestSupport.date(2026, 3, 10), in: context)
        try context.save()

        let deleted = ExpenseEditor.delete(lunch, in: context)
        context.delete(card)
        try context.save()
        #expect(deleted.restore(in: context).card == nil)
    }
}
