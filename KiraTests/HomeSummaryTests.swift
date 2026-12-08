import Foundation
import SwiftData
import Testing
@testable import Kira

struct HomeSummaryTests {
    private let calendar = TestSupport.calendar
    /// "Now" for every test: 15 March 2026, noon SGT.
    private let now = TestSupport.date(2026, 3, 15)

    private func summary(_ expenses: [Expense]) -> HomeSummary {
        HomeSummary(expenses: expenses, now: now, calendar: calendar)
    }

    @Test func emptyInput() {
        let result = summary([])
        #expect(result.isEmpty)
        #expect(result.total == 0)
        #expect(result.change == nil)
        #expect(result.categories.isEmpty)
        #expect(result.cards.isEmpty)
        #expect(result.recent.isEmpty)
    }

    @Test func totalsOnlyThisMonth() throws {
        let context = try TestSupport.makeContext()
        let expenses = [
            TestSupport.addExpense("10.10", date: TestSupport.date(2026, 3, 1, hour: 0), in: context),
            TestSupport.addExpense("20.20", date: TestSupport.date(2026, 3, 14), in: context),
            TestSupport.addExpense("99.00", date: TestSupport.date(2026, 2, 28, hour: 23, minute: 59), in: context),
        ]
        let result = summary(expenses)
        #expect(result.total == Decimal(string: "30.30"))
        #expect(result.transactionCount == 2)
        #expect(result.lastMonthTotal == 99)
        #expect(result.monthStart == TestSupport.date(2026, 3, 1, hour: 0))
    }

    @Test func windowStartIsStartOfLastMonth() {
        #expect(HomeSummary.windowStart(now: now, calendar: calendar) == TestSupport.date(2026, 2, 1, hour: 0))
        // January looks back into the previous year.
        #expect(HomeSummary.windowStart(now: TestSupport.date(2026, 1, 9), calendar: calendar)
            == TestSupport.date(2025, 12, 1, hour: 0))
    }

    @Test func comparesLikeForLikeWithLastMonth() throws {
        let context = try TestSupport.makeContext()
        let expenses = [
            TestSupport.addExpense("150", date: TestSupport.date(2026, 3, 10), in: context),
            // Before the same point last month: counted.
            TestSupport.addExpense("100", date: TestSupport.date(2026, 2, 10), in: context),
            // After the 15th of last month: in the month total but not the to-date figure.
            TestSupport.addExpense("400", date: TestSupport.date(2026, 2, 20), in: context),
        ]
        let result = summary(expenses)
        #expect(result.lastMonthToDate == 100)
        #expect(result.lastMonthTotal == 500)
        #expect(result.change == .up(percent: 50))
    }

    @Test func reportsDecreaseAndNoChange() throws {
        let context = try TestSupport.makeContext()
        let less = summary([
            TestSupport.addExpense("75", date: TestSupport.date(2026, 3, 2), in: context),
            TestSupport.addExpense("100", date: TestSupport.date(2026, 2, 2), in: context),
        ])
        #expect(less.change == .down(percent: 25))

        let same = summary([
            TestSupport.addExpense("100", date: TestSupport.date(2026, 3, 2), in: context),
            TestSupport.addExpense("100", date: TestSupport.date(2026, 2, 2), in: context),
        ])
        #expect(same.change == .same)
    }

    @Test func noComparisonWithoutLastMonthSpending() throws {
        let context = try TestSupport.makeContext()
        let result = summary([TestSupport.addExpense("10", date: TestSupport.date(2026, 3, 2), in: context)])
        #expect(result.change == nil)
    }

    /// 31 March has no counterpart in February; the cutoff clamps to the end of February.
    @Test func comparisonClampsForShorterMonths() throws {
        let context = try TestSupport.makeContext()
        let endOfMarch = TestSupport.date(2026, 3, 31, hour: 18)
        let expenses = [
            TestSupport.addExpense("50", date: TestSupport.date(2026, 3, 30), in: context),
            TestSupport.addExpense("40", date: TestSupport.date(2026, 2, 28, hour: 9), in: context),
        ]
        let result = HomeSummary(expenses: expenses, now: endOfMarch, calendar: calendar)
        #expect(result.lastMonthToDate == 40)
    }

    /// "18% more" says nothing on its own; Home names the category behind it.
    @Test func namesTheCategoryThatGrewMost() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        let transport = try TestSupport.category("Transport", in: context)
        let expenses = [
            TestSupport.addExpense("80", category: transport, date: TestSupport.date(2026, 3, 2), in: context),
            TestSupport.addExpense("70", category: food, date: TestSupport.date(2026, 3, 3), in: context),
            // Transport was 70 at this point last month, so it rose by only 10.
            TestSupport.addExpense("70", category: transport, date: TestSupport.date(2026, 2, 3), in: context),
            // After the same point last month: not part of the comparison.
            TestSupport.addExpense("500", category: food, date: TestSupport.date(2026, 2, 25), in: context),
        ]
        try context.save()
        #expect(summary(expenses).biggestRise == HomeSummary.Rise(name: "Food & Drink", increase: 70))
    }

    @Test func noRiseWhenEveryCategoryFell() throws {
        let context = try TestSupport.makeContext()
        let expenses = [
            TestSupport.addExpense("10", date: TestSupport.date(2026, 3, 2), in: context),
            TestSupport.addExpense("50", date: TestSupport.date(2026, 2, 2), in: context),
        ]
        #expect(summary(expenses).biggestRise == nil)
    }

    @Test func groupsByCategoryLargestFirst() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        let transport = try TestSupport.category("Transport", in: context)
        let expenses = [
            TestSupport.addExpense("10", category: food, date: TestSupport.date(2026, 3, 2), in: context),
            TestSupport.addExpense("20", category: food, date: TestSupport.date(2026, 3, 3), in: context),
            TestSupport.addExpense("60", category: transport, date: TestSupport.date(2026, 3, 4), in: context),
            TestSupport.addExpense("10", category: nil, date: TestSupport.date(2026, 3, 5), in: context),
        ]
        try context.save()
        let result = summary(expenses)

        #expect(result.categories.map(\.name) == ["Transport", "Food & Drink", "Uncategorised"])
        #expect(result.categories.map(\.total) == [60, 30, 10])
        #expect(result.categories.map(\.count) == [1, 2, 1])
        #expect(abs(result.categories[0].fraction - 0.6) < 0.0001)
        #expect(abs(result.categories.reduce(0) { $0 + $1.fraction } - 1) < 0.0001)
    }

    @Test func groupsByCardIncludingCash() throws {
        let context = try TestSupport.makeContext()
        let visa = Card(name: "DBS Visa", nickname: "Daily", colorHex: Palette.blue)
        context.insert(visa)
        let expenses = [
            TestSupport.addExpense("70", card: visa, date: TestSupport.date(2026, 3, 2), in: context),
            TestSupport.addExpense("30", card: nil, date: TestSupport.date(2026, 3, 3), in: context),
        ]
        try context.save()
        let result = summary(expenses)

        #expect(result.cards.map(\.name) == ["Daily", "Cash & other"])
        #expect(result.cards.map(\.total) == [70, 30])
    }

    @Test func keepsForeignCurrencyOutOfTheTotal() throws {
        let context = try TestSupport.makeContext()
        let expenses = [
            TestSupport.addExpense("25", date: TestSupport.date(2026, 3, 2), in: context),
            TestSupport.addExpense("19.99", currency: "USD", date: TestSupport.date(2026, 3, 3), in: context),
            TestSupport.addExpense("5.01", currency: "USD", date: TestSupport.date(2026, 3, 4), in: context),
            TestSupport.addExpense("1000", currency: "JPY", date: TestSupport.date(2026, 3, 5), in: context),
        ]
        let result = summary(expenses)

        #expect(result.total == 25)
        #expect(result.transactionCount == 4)
        #expect(result.foreignTotals.map(\.currencyCode) == ["JPY", "USD"])
        #expect(result.foreignTotals.map(\.total) == [1000, 25])
        #expect(result.categories.reduce(Decimal.zero) { $0 + $1.total } == 25)
    }

    @Test func zeroAmountEntriesDoNotCreateSlices() throws {
        let context = try TestSupport.makeContext()
        let result = summary([
            TestSupport.addExpense("0", date: TestSupport.date(2026, 3, 2), status: .needsReview, in: context),
        ])
        #expect(result.isEmpty == false)
        #expect(result.total == 0)
        #expect(result.categories.isEmpty)
        #expect(result.cards.isEmpty)
    }

    @Test func recentIsNewestFirstAndLimited() throws {
        let context = try TestSupport.makeContext()
        let expenses = (1...8).map {
            TestSupport.addExpense("\($0)", merchant: "M\($0)", date: TestSupport.date(2026, 3, $0), in: context)
        }
        let result = summary(expenses.shuffled())
        #expect(result.recent.map(\.merchant) == ["M8", "M7", "M6", "M5", "M4"])
    }

    /// Summing many cent amounts must be exact, which would fail with binary floating point.
    @Test func totalsAreExact() throws {
        let context = try TestSupport.makeContext()
        let expenses = (0..<100).map { _ in
            TestSupport.addExpense("0.10", date: TestSupport.date(2026, 3, 2), in: context)
        }
        #expect(summary(expenses).total == 10)
    }

    @Test func breakdownKeepsFiveRowsAndSumsTheRestAsOther() {
        func row(_ name: String, _ total: Decimal, _ fraction: Double) -> SpendingBreakdownCard.Row {
            .init(id: name, name: name, total: total, fraction: fraction, icon: .symbol("circle"), color: .gray)
        }
        let five = (1...5).map { row("R\($0)", 10, 0.2) }
        #expect(SpendingBreakdownCard.capped(five).map(\.name) == ["R1", "R2", "R3", "R4", "R5"])

        let seven = (1...7).map { row("R\($0)", Decimal($0), 1.0 / 7) }
        let capped = SpendingBreakdownCard.capped(seven)
        #expect(capped.map(\.name) == ["R1", "R2", "R3", "R4", "Other"])
        #expect(capped.last?.total == 18)
        #expect(abs((capped.last?.fraction ?? 0) - 3.0 / 7) < 0.0001)
    }
}
