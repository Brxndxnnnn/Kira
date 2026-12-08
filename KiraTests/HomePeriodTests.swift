import Foundation
import Testing
@testable import Kira

struct HomePeriodTests {
    private let calendar = TestSupport.calendar
    /// Tuesday 8 December 2026, noon SGT.
    private let today = TestSupport.date(2026, 12, 8)

    private func day(_ month: Int, _ day: Int, year: Int = 2026) -> Date {
        calendar.startOfDay(for: TestSupport.date(year, month, day))
    }

    // MARK: - Stepping

    @Test func daysStepButNeverPastToday() {
        #expect(HomePeriod.step(day(12, 8), by: -1, scope: .day, today: today, calendar: calendar) == day(12, 7))
        #expect(HomePeriod.step(day(12, 8), by: 1, scope: .day, today: today, calendar: calendar) == day(12, 8))
        #expect(HomePeriod.canStepForward(day(12, 7), scope: .day, today: today, calendar: calendar))
        #expect(!HomePeriod.canStepForward(day(12, 8), scope: .day, today: today, calendar: calendar))
    }

    @Test func monthsKeepTheDayWhereTheyCan() {
        #expect(HomePeriod.step(day(12, 8), by: -1, scope: .month, today: today, calendar: calendar) == day(11, 8))
        // 31 March back a month is 28 February.
        #expect(HomePeriod.step(day(3, 31), by: -1, scope: .month, today: today, calendar: calendar) == day(2, 28))
        // 30 November forward a month would be 30 December: clamped to today.
        #expect(HomePeriod.step(day(11, 30), by: 1, scope: .month, today: today, calendar: calendar) == day(12, 8))
        #expect(HomePeriod.canStepForward(day(11, 30), scope: .month, today: today, calendar: calendar))
        #expect(!HomePeriod.canStepForward(day(12, 1), scope: .month, today: today, calendar: calendar))
    }

    @Test func goingBackStopsAtTheOldestEntry() {
        let earliest = TestSupport.date(2026, 11, 20, hour: 9)
        // By month: November has entries, October doesn't.
        #expect(HomePeriod.canStepBack(day(12, 8), scope: .month, earliest: earliest, calendar: calendar))
        #expect(!HomePeriod.canStepBack(day(11, 25), scope: .month, earliest: earliest, calendar: calendar))
        // By day: back to the 20th, no further.
        #expect(HomePeriod.canStepBack(day(11, 21), scope: .day, earliest: earliest, calendar: calendar))
        #expect(!HomePeriod.canStepBack(day(11, 20), scope: .day, earliest: earliest, calendar: calendar))
        // Nothing recorded at all.
        #expect(!HomePeriod.canStepBack(day(12, 8), scope: .month, earliest: nil, calendar: calendar))
    }

    // MARK: - Labels

    @Test func labels() {
        #expect(HomePeriod.label(day(12, 8), scope: .day, today: today, calendar: calendar) == "TODAY")
        #expect(HomePeriod.label(day(12, 7), scope: .day, today: today, calendar: calendar) == "YESTERDAY")
        #expect(HomePeriod.label(day(12, 1), scope: .day, today: today, calendar: calendar) == "TUE 1 DEC")
        #expect(HomePeriod.label(day(12, 1), scope: .month, today: today, calendar: calendar) == "DECEMBER")
        #expect(HomePeriod.label(day(11, 3, year: 2025), scope: .month, today: today, calendar: calendar) == "NOVEMBER 2025")
    }

    @Test func weekStartsOnTheCalendarsFirstDay() {
        let week = HomePeriod.week(containing: day(12, 8), calendar: calendar)
        #expect(week.count == 7)
        #expect(week.first == day(12, 6))
        #expect(week.last == day(12, 12))
    }

    @Test func theCalendarSplitsIntoFullWeeks() {
        // December 2026 starts on a Tuesday: two blanks, then 31 days.
        let cells: [Date?] = [nil, nil] + (1...31).map { day(12, $0) }
        let rows = OverviewCard.rows(cells)
        #expect(rows.count == 5)
        #expect(rows.allSatisfy { $0.count == 7 })
        #expect(rows[0][2] == day(12, 1))
        #expect(rows[4].compactMap { $0 } == [day(12, 27), day(12, 28), day(12, 29), day(12, 30), day(12, 31)])
    }

    @Test func aPastMonthIsComparedWhole() {
        #expect(HomePeriod.change(total: 1120, previous: 1000) == .up(percent: 12))
        #expect(HomePeriod.change(total: 900, previous: 1000) == .down(percent: 10))
        #expect(HomePeriod.change(total: 1000, previous: 1000) == .same)
        #expect(HomePeriod.change(total: 1000, previous: 0) == nil)
    }

    // MARK: - Period data

    @Test func dayAndMonthDescribeTheSameStretchAsTheirNumbers() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        let transport = try TestSupport.category("Transport", in: context)
        let expenses = [
            TestSupport.addExpense("30.00", category: food, date: TestSupport.date(2026, 12, 5), in: context),
            TestSupport.addExpense("12.00", category: transport, date: TestSupport.date(2026, 12, 5, hour: 18), in: context),
            TestSupport.addExpense("50.00", category: food, date: TestSupport.date(2026, 12, 7), in: context),
            TestSupport.addExpense("80.00", category: food, date: TestSupport.date(2026, 11, 20), in: context),
        ]
        let data = PeriodData(expenses: expenses, selectedDate: day(12, 5), now: today, calendar: calendar)

        #expect(data.isCurrentMonth)
        #expect(data.month.total == 92)
        #expect(data.day.total == 42)
        #expect(data.day.categories.map(\.name) == ["Food & Drink", "Transport"])
        #expect(data.dayEntries.map(\.amount) == [12, 30])
        #expect(data.daySummary?.totalSpend == 42)
    }

    @Test func aPastMonthIsComparedWithTheWholeMonthBefore() throws {
        let context = try TestSupport.makeContext()
        let expenses = [
            TestSupport.addExpense("80.00", date: TestSupport.date(2026, 11, 20), in: context),
            TestSupport.addExpense("100.00", date: TestSupport.date(2026, 10, 2), in: context),
        ]
        let data = PeriodData(expenses: expenses, selectedDate: day(11, 20), now: today, calendar: calendar)
        #expect(!data.isCurrentMonth)
        #expect(data.month.total == 80)
        #expect(data.monthChange == .down(percent: 20))
    }
}
