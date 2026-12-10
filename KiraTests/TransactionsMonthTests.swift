import Foundation
import SwiftData
import Testing
@testable import Kira

/// The month header and the Spent / Received bar on Transactions.
struct TransactionsMonthTests {
    private func fixture() throws -> (ModelContext, [Expense]) {
        let context = try TestSupport.makeContext()
        let received = TestSupport.addExpense("50.00", merchant: "Mei Ling", date: TestSupport.date(2026, 12, 3), in: context)
        received.kind = .received
        let expenses = [
            TestSupport.addExpense("10.80", merchant: "Sport Singapore", date: TestSupport.date(2026, 12, 10), in: context),
            TestSupport.addExpense("8.30", merchant: "Qlub", date: TestSupport.date(2026, 12, 2), in: context),
            TestSupport.addExpense("19.99", currency: "USD", merchant: "Apple.com", date: TestSupport.date(2026, 12, 5), in: context),
            received,
            TestSupport.addExpense("99.00", merchant: "November shop", date: TestSupport.date(2026, 11, 20), in: context),
        ]
        try context.save()
        return (context, expenses)
    }

    @Test func showsOnlyTheChosenMonth() throws {
        let (_, expenses) = try fixture()
        let model = TransactionsViewModel()
        model.month = TestSupport.date(2026, 12, 1)
        #expect(!model.filtered(expenses).contains { $0.merchant == "November shop" })
        model.month = TestSupport.date(2026, 11, 15)
        #expect(model.filtered(expenses).map(\.merchant) == ["November shop"])
        model.month = nil
        #expect(model.filtered(expenses).count == expenses.count)
    }

    @Test func searchLooksThroughEveryMonth() throws {
        let (_, expenses) = try fixture()
        let model = TransactionsViewModel()
        model.month = TestSupport.date(2026, 12, 1)
        model.searchText = "november"
        #expect(model.filtered(expenses).map(\.merchant) == ["November shop"])
    }

    @Test func spentAndReceivedInTheHomeCurrency() throws {
        let (_, expenses) = try fixture()
        let model = TransactionsViewModel()
        model.month = TestSupport.date(2026, 12, 1)
        let totals = model.totals(from: expenses, homeCurrency: "SGD")
        #expect(totals.spent == Decimal(string: "19.10"))     // 10.80 + 8.30; the USD one can't be added
        #expect(totals.received == Decimal(string: "50.00"))
    }

    @Test func stepsByMonthButNotIntoTheFuture() {
        let model = TransactionsViewModel()
        let now = TestSupport.date(2026, 12, 11)
        model.month = now
        model.stepMonth(by: -1, now: now)
        #expect(Calendar.current.component(.month, from: model.month!) == 11)
        model.stepMonth(by: 5, now: now)
        #expect(model.month == now)
    }

    @Test func monthsWithEntriesNewestFirst() throws {
        let (_, expenses) = try fixture()
        let months = TransactionsViewModel.months(in: expenses)
        #expect(months.map { Calendar.current.component(.month, from: $0) } == [12, 11])
    }
}
