import Foundation
import SwiftData
import Testing
@testable import Kira

struct TransactionsViewModelTests {
    private let calendar = TestSupport.calendar

    private struct Fixture {
        let context: ModelContext
        let food: Category
        let transport: Category
        let visa: Card
        let expenses: [Expense]
    }

    private func makeFixture() throws -> Fixture {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        let transport = try TestSupport.category("Transport", in: context)
        let visa = Card(name: "DBS Visa", colorHex: Palette.blue)
        context.insert(visa)
        let expenses = [
            TestSupport.addExpense("4.80", merchant: "Toast Box", category: food, card: visa,
                                   date: TestSupport.date(2026, 3, 15, hour: 8), in: context),
            TestSupport.addExpense("18.20", merchant: "Grab", category: transport, card: visa,
                                   date: TestSupport.date(2026, 3, 15, hour: 19), note: "airport run", in: context),
            TestSupport.addExpense("6.50", merchant: "Koufu", category: food,
                                   date: TestSupport.date(2026, 3, 14, hour: 13), in: context),
            TestSupport.addExpense("9.99", currency: "USD", merchant: "Apple.com", card: visa,
                                   date: TestSupport.date(2026, 3, 14, hour: 9), in: context),
            TestSupport.addExpense("0", merchant: "", date: TestSupport.date(2026, 3, 12),
                                   status: .needsReview, in: context),
        ]
        try context.save()
        return Fixture(context: context, food: food, transport: transport, visa: visa, expenses: expenses)
    }

    @Test func groupsByDayNewestFirst() throws {
        let fixture = try makeFixture()
        let sections = TransactionsViewModel().sections(from: fixture.expenses, calendar: calendar)

        #expect(sections.map(\.day) == [
            TestSupport.date(2026, 3, 15, hour: 0),
            TestSupport.date(2026, 3, 14, hour: 0),
            TestSupport.date(2026, 3, 12, hour: 0),
        ])
        #expect(sections[0].expenses.map(\.merchant) == ["Grab", "Toast Box"])
    }

    @Test func dailyTotalsUseHomeCurrencyOnly() throws {
        let fixture = try makeFixture()
        let sections = TransactionsViewModel().sections(from: fixture.expenses, calendar: calendar)

        #expect(sections[0].total == Decimal(string: "23.00"))
        // The USD purchase on the 14th is listed but not added to the SGD total.
        #expect(sections[1].expenses.count == 2)
        #expect(sections[1].total == Decimal(string: "6.50"))
    }

    @Test func midnightBelongsToTheNewDay() throws {
        let context = try TestSupport.makeContext()
        let expenses = [
            TestSupport.addExpense("1", date: TestSupport.date(2026, 3, 14, hour: 23, minute: 59), in: context),
            TestSupport.addExpense("2", date: TestSupport.date(2026, 3, 15, hour: 0, minute: 0), in: context),
        ]
        let sections = TransactionsViewModel().sections(from: expenses, calendar: calendar)
        #expect(sections.map(\.total) == [2, 1])
    }

    @Test func searchesMerchantNoteCategoryCardAndAmount() throws {
        let fixture = try makeFixture()
        let model = TransactionsViewModel()

        model.searchText = "toast"
        #expect(model.filtered(fixture.expenses).map(\.merchant) == ["Toast Box"])
        model.searchText = "AIRPORT"
        #expect(model.filtered(fixture.expenses).map(\.merchant) == ["Grab"])
        model.searchText = "food"
        #expect(model.filtered(fixture.expenses).count == 2)
        model.searchText = "dbs"
        #expect(model.filtered(fixture.expenses).count == 3)
        model.searchText = "18.2"
        #expect(model.filtered(fixture.expenses).map(\.merchant) == ["Grab"])
        model.searchText = "   "
        #expect(model.filtered(fixture.expenses).count == 5)
        #expect(model.isFiltering == false)
        model.searchText = "zzz"
        #expect(model.sections(from: fixture.expenses, calendar: calendar).isEmpty)
    }

    @Test func filtersByCategoryCardAndReview() throws {
        let fixture = try makeFixture()
        let model = TransactionsViewModel()
        #expect(model.hasActiveFilters == false)

        model.category = fixture.food
        #expect(model.filtered(fixture.expenses).map(\.merchant) == ["Toast Box", "Koufu"])

        model.card = fixture.visa
        #expect(model.filtered(fixture.expenses).map(\.merchant) == ["Toast Box"])

        model.clearFilters()
        model.needsReviewOnly = true
        #expect(model.hasActiveFilters)
        #expect(model.filtered(fixture.expenses).count == 1)
        #expect(model.filtered(fixture.expenses)[0].needsReview)

        model.clearFilters()
        #expect(model.filtered(fixture.expenses).count == 5)
    }

    @Test func combinesSearchWithFilters() throws {
        let fixture = try makeFixture()
        let model = TransactionsViewModel()
        model.card = fixture.visa
        model.searchText = "grab"
        #expect(model.filtered(fixture.expenses).map(\.merchant) == ["Grab"])
        model.category = fixture.food
        #expect(model.filtered(fixture.expenses).isEmpty)
    }

    @Test func sectionTitles() {
        let now = TestSupport.date(2026, 3, 15)
        func title(_ date: Date) -> String {
            DaySection(day: calendar.startOfDay(for: date), expenses: [], total: 0).title(now: now, calendar: calendar)
        }
        #expect(title(TestSupport.date(2026, 3, 15, hour: 1)) == "Today")
        #expect(title(TestSupport.date(2026, 3, 14, hour: 23)) == "Yesterday")
        #expect(title(TestSupport.date(2026, 3, 10)) != "Today")
        #expect(title(TestSupport.date(2025, 3, 10)).contains("2025"))
    }
}
