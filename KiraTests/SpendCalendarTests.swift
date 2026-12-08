import Foundation
import SwiftData
import Testing
@testable import Kira

private func d(_ text: String) -> Decimal { Decimal(string: text)! }

/// The calendar's day summaries and rings: pure logic, no UI.
struct SpendCalendarTests {
    private let calendar = TestSupport.calendar
    /// "Now" for every test: 15 March 2026, noon SGT. 1 March 2026 is a Sunday.
    private let now = TestSupport.date(2026, 3, 15)

    private func month(_ expenses: [Expense]) -> SpendCalendar {
        SpendCalendar(expenses: expenses, month: now, now: now, calendar: calendar)
    }

    // MARK: What counts

    @Test func moneyReceivedAndOtherCurrenciesAreNotSpending() throws {
        let context = try TestSupport.makeContext()
        let day = TestSupport.date(2026, 3, 10)
        let spent = TestSupport.addExpense("12.00", date: day, in: context)
        let received = Expense(amount: 20, merchant: "Bern", date: day, source: .payNow, kind: .received)
        context.insert(received)
        let foreign = TestSupport.addExpense("9.00", currency: "MYR", date: day, in: context)
        let summary = try #require(month([spent, received, foreign]).summary(for: day, calendar: calendar))
        #expect(summary.totalSpend == 12)
        #expect(summary.transactionCount == 1)
        #expect(summary.receivedTotal == 20)
        #expect(summary.foreignCount == 1)
    }

    @Test func aDayWithOnlyMoneyReceivedHasNoRing() throws {
        let context = try TestSupport.makeContext()
        let day = TestSupport.date(2026, 3, 9)
        let received = Expense(amount: 20, merchant: "Bern", date: day, source: .payNow, kind: .received)
        context.insert(received)
        let summary = try #require(month([received]).summary(for: day, calendar: calendar))
        #expect(!summary.hasSpending)
        #expect(summary.segments.isEmpty)
        #expect(summary.status == nil)
    }

    // MARK: Denominator

    @Test func theUsualDayIsTheMedian() {
        let totals: [Decimal] = [10, 50, 30, 20, 40, 0, 0]
        #expect(SpendCalendar.denominator(recentDailyTotals: totals, monthDailyTotals: [99]) == .usualDay(30))
        // An even count averages the middle two.
        #expect(SpendCalendar.denominator(recentDailyTotals: [10, 20, 30, 40, 50, 60], monthDailyTotals: []) == .usualDay(35))
    }

    @Test func tooFewDaysFallsBackToTheMonthsBiggestDayThenNothing() {
        #expect(SpendCalendar.denominator(recentDailyTotals: [10, 20], monthDailyTotals: [15, 80]) == .monthMax(80))
        #expect(SpendCalendar.denominator(recentDailyTotals: [], monthDailyTotals: []) == .unavailable)
    }

    @Test func theUsualDayLeavesOutToday() throws {
        let context = try TestSupport.makeContext()
        var expenses: [Expense] = []
        for day in 9...13 { expenses.append(TestSupport.addExpense("20.00", date: TestSupport.date(2026, 3, day), in: context)) }
        expenses.append(TestSupport.addExpense("500.00", date: now, in: context))
        #expect(month(expenses).denominator == .usualDay(20))
    }

    // MARK: Status

    @Test func lowIsGoodForMoney() {
        #expect(SpendStatus(fraction: 0.7) == .under)
        #expect(SpendStatus(fraction: 0.71) == .near)
        #expect(SpendStatus(fraction: 1.0) == .near)
        #expect(SpendStatus(fraction: 1.01) == .over)
    }

    @Test func overspendIsSaidInWordsAndNotClipped() throws {
        let context = try TestSupport.makeContext()
        let day = TestSupport.date(2026, 3, 7)
        let food = try TestSupport.category("Food & Drink", in: context)
        let transport = try TestSupport.category("Transport", in: context)
        // A usual day of $40: five days at $40 and this one.
        var expenses = (1...5).map { TestSupport.addExpense("40.00", date: TestSupport.date(2026, 3, $0), in: context) }
        expenses += [
            TestSupport.addExpense("35.00", category: food, date: day, in: context),
            TestSupport.addExpense("12.20", category: transport, date: day, in: context),
        ]
        let data = month(expenses)
        #expect(data.denominator == .usualDay(40))
        let summary = try #require(data.summary(for: day, calendar: calendar))
        #expect(summary.status == .over)
        #expect(summary.fillFraction > 1)
        #expect(summary.statusPhrase == "18% over your usual day")
        #expect(summary.accessibilityLabel(calendar: calendar).contains("mostly Food & Drink and Transport"))
    }

    @Test func aDayPastDoubleSaysHowManyTimes() throws {
        let context = try TestSupport.makeContext()
        let day = TestSupport.date(2026, 3, 10)
        var expenses = (1...5).map { TestSupport.addExpense("40.00", date: TestSupport.date(2026, 3, $0), in: context) }
        expenses.append(TestSupport.addExpense("109.20", date: day, in: context))
        let summary = try #require(month(expenses).summary(for: day, calendar: calendar))
        #expect(summary.statusPhrase == "2.7× your usual day")
    }

    @Test func noVerdictUntilThereIsAUsualDay() throws {
        // Two days of history: the rings measure against the month's biggest day,
        // and the biggest day isn't called "right on this month's biggest day".
        let context = try TestSupport.makeContext()
        let day = TestSupport.date(2026, 3, 8)
        let expenses = [
            TestSupport.addExpense("10.00", date: TestSupport.date(2026, 3, 7), in: context),
            TestSupport.addExpense("40.00", date: day, in: context),
        ]
        let summary = try #require(month(expenses).summary(for: day, calendar: calendar))
        #expect(summary.denominator == .monthMax(40))
        #expect(summary.fillFraction == 1)
        #expect(summary.status == nil)
        #expect(summary.statusPhrase == nil)
    }

    @Test func onlyALightDayIsColoured() {
        // Spending more isn't a warning, the same rule as Home's comparison.
        #expect(SpendStatus.under.color == .green)
        #expect(SpendStatus.near.color == .primary)
        #expect(SpendStatus.over.color == .primary)
    }

    // MARK: Segments

    @Test func sevenCategoriesBecomeFourSegments() throws {
        let context = try TestSupport.makeContext()
        let names = ["Food & Drink", "Groceries", "Transport", "Shopping", "Health", "Entertainment", "Travel"]
        let amounts = ["30.00", "25.00", "20.00", "10.00", "7.00", "5.00", "3.00"]
        let expenses = try zip(names, amounts).map { name, amount in
            TestSupport.addExpense(amount, category: try TestSupport.category(name, in: context), date: now, in: context)
        }
        let segments = SpendCalendar.segments(for: expenses)
        #expect(segments.count == 4)
        #expect(segments.map(\.name) == ["Food & Drink", "Groceries", "Transport", "Other"])
        #expect(segments.last?.isOther == true)
        #expect(segments.last?.amount == 25)
        #expect(segments.reduce(Decimal.zero) { $0 + $1.fraction } == 1)
    }

    @Test func anArcUnderEightDegreesIsFoldedIntoOther() throws {
        let context = try TestSupport.makeContext()
        let expenses = [
            TestSupport.addExpense("97.00", category: try TestSupport.category("Food & Drink", in: context), date: now, in: context),
            // 2% of the day: 7.2°, too thin to see.
            TestSupport.addExpense("2.00", category: try TestSupport.category("Transport", in: context), date: now, in: context),
            TestSupport.addExpense("1.00", category: try TestSupport.category("Health", in: context), date: now, in: context),
        ]
        let segments = SpendCalendar.segments(for: expenses)
        #expect(segments.map(\.name) == ["Food & Drink", "Other"])
        #expect(segments.reduce(Decimal.zero) { $0 + $1.fraction } == 1)
    }

    @Test func fractionsAddUpExactlyEvenWhenThirds() throws {
        let context = try TestSupport.makeContext()
        let expenses = try ["Food & Drink", "Transport", "Health"].map {
            TestSupport.addExpense("10.00", category: try TestSupport.category($0, in: context), date: now, in: context)
        }
        let segments = SpendCalendar.segments(for: expenses)
        #expect(segments.count == 3)
        #expect(segments.reduce(Decimal.zero) { $0 + $1.fraction } == 1)
    }

    @Test func oneTransactionFillsTheWholeRing() throws {
        let context = try TestSupport.makeContext()
        let segments = SpendCalendar.segments(for: [TestSupport.addExpense("4.50", date: now, in: context)])
        #expect(segments.count == 1)
        #expect(segments[0].fraction == 1)
        #expect(segments[0].name == "Uncategorised")
    }

    // MARK: Grid

    @Test func weeksStartOnTheCalendarsFirstWeekday() {
        var sunday = calendar
        sunday.firstWeekday = 1
        var monday = calendar
        monday.firstWeekday = 2
        // 1 March 2026 is a Sunday.
        #expect(SpendCalendar.grid(for: now, calendar: sunday).prefix(1) == [TestSupport.date(2026, 3, 1, hour: 0)])
        #expect(SpendCalendar.grid(for: now, calendar: monday).prefix(7).filter { $0 == nil }.count == 6)
        #expect(SpendCalendar.weekdaySymbols(calendar: monday).first == "MON")
        #expect(SpendCalendar.weekdaySymbols(calendar: sunday).first == "SUN")
    }

    @Test func leapYearsAndMonthLengths() {
        #expect(SpendCalendar.grid(for: TestSupport.date(2028, 2, 10), calendar: calendar).compactMap { $0 }.count == 29)
        #expect(SpendCalendar.grid(for: TestSupport.date(2026, 2, 10), calendar: calendar).compactMap { $0 }.count == 28)
        #expect(SpendCalendar.grid(for: TestSupport.date(2026, 4, 10), calendar: calendar).compactMap { $0 }.count == 30)
    }

    @Test func onlyTheVisibleMonthIsSummarised() throws {
        let context = try TestSupport.makeContext()
        let expenses = [
            TestSupport.addExpense("5.00", date: TestSupport.date(2026, 2, 28), in: context),
            TestSupport.addExpense("6.00", date: TestSupport.date(2026, 3, 1), in: context),
        ]
        let data = month(expenses)
        #expect(data.days.count == 1)
        #expect(data.summary(for: TestSupport.date(2026, 2, 28), calendar: calendar) == nil)
    }
}

/// Categorisation added with the calendar: cleaner descriptors, and corrections
/// that carry to past payments without overriding the user's own choices.
struct CategorisationTests {
    @Test(arguments: [
        ("NETSQR 8821 KOPITIAM", "Kopitiam"),
        ("NTUC FP 1234 SG", "NTUC FairPrice"),
        ("GRAB*TRIP 8821 SG", "Grab"),
        ("PAYNOW-OUT TAN WEI MING REF 88213", "Tan Wei Ming"),
        ("GIRO COLLECTION AIA 0021", "AIA"),
        ("SQ *COFFEE BAR", "Coffee Bar"),
        ("TOAST BOX 0123 SINGAPORE SG", "Toast Box"),
    ])
    func descriptorsAreNormalised(raw: String, expected: String) {
        #expect(MerchantCleaner.clean(raw) == expected)
    }

    @Test func aCorrectionCanUpdatePastPaymentsButNeverOnesSortedByHand() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        let shopping = try TestSupport.category("Shopping", in: context)
        let day = TestSupport.date(2026, 3, 10)
        let old1 = TestSupport.addExpense("4.00", merchant: "Ah Seng Stall", date: day, in: context)
        let old2 = TestSupport.addExpense("5.00", merchant: "Ah Seng Stall", category: shopping, date: day, in: context)
        let mine = TestSupport.addExpense("6.00", merchant: "Ah Seng Stall", date: day, in: context)
        ExpenseEditor.setCategory(shopping, for: mine, in: context)
        let other = TestSupport.addExpense("7.00", merchant: "Somewhere Else", date: day, in: context)
        let current = TestSupport.addExpense("3.50", merchant: "Ah Seng Stall", date: day, in: context)

        ExpenseEditor.setCategory(food, for: current, in: context)
        #expect(ExpenseEditor.pastMatches(for: current, in: context).map(\.amount) == [4])
        #expect(ExpenseEditor.alwaysCategorise(like: current, in: context) == 1)
        #expect(old1.category?.name == "Food & Drink")
        // Sorted by hand: left alone, whether flagged (mine) or from before the
        // flag existed (old2, in a category Kira wouldn't have picked itself).
        #expect(old2.category?.name == "Shopping")
        #expect(mine.category?.name == "Shopping")
        #expect(other.category == nil)
    }

    @Test func transfersFollowOnlyAnExplicitAlwaysRule() throws {
        let context = try TestSupport.makeContext()
        let pipeline = CapturePipeline()
        let first = try pipeline.ingest(RawCapture(source: .payNow, merchant: "TAN WEI MING", amount: "4.50", date: TestSupport.date(2026, 3, 10)), in: context)
        #expect(first.expense.needsCategory)

        // Sorting one transfer by hand doesn't make a rule for that person…
        let food = try TestSupport.category("Food & Drink", in: context)
        ExpenseEditor.setCategory(food, for: first.expense, in: context)
        let second = try pipeline.ingest(RawCapture(source: .payNow, merchant: "TAN WEI MING", amount: "5.00", date: TestSupport.date(2026, 3, 11)), in: context)
        #expect(second.expense.needsCategory)
        #expect(second.expense.category == nil)

        // …"Always" does, and sorts the one still waiting.
        #expect(ExpenseEditor.alwaysCategorise(like: first.expense, in: context) == 1)
        #expect(second.expense.category?.name == "Food & Drink")
        #expect(!second.expense.needsCategory)
        let third = try pipeline.ingest(RawCapture(source: .payNow, merchant: "TAN WEI MING", amount: "6.00", date: TestSupport.date(2026, 3, 12)), in: context)
        #expect(third.expense.category?.name == "Food & Drink")
        #expect(!third.expense.needsCategory)
    }

    @Test func pastMatchesUpdateBuiltInGuessesAndOldNames() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        let groceries = try TestSupport.category("Groceries", in: context)
        let day = TestSupport.date(2026, 3, 10)
        // Stored before the cleaner knew the NETSQR prefix, guessed by the built-in list.
        let old = TestSupport.addExpense("4.00", merchant: "Netsqr 8821 Kopitiam", category: food, date: day, in: context)
        let current = TestSupport.addExpense("3.50", merchant: "Kopitiam", date: day, in: context)
        ExpenseEditor.setCategory(groceries, for: current, in: context)
        #expect(ExpenseEditor.pastMatches(for: current, in: context).map(\.amount) == [4])
        ExpenseEditor.alwaysCategorise(like: current, in: context)
        #expect(old.category?.name == "Groceries")
    }

    @Test func pastMatchesKeepCardPaymentsAndTransfersApart() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        let day = TestSupport.date(2026, 3, 10)
        let transfer = TestSupport.addExpense("4.00", merchant: "Ah Seng", date: day, in: context)
        transfer.source = .payNow
        transfer.needsCategory = true
        let card = TestSupport.addExpense("3.50", merchant: "Ah Seng", date: day, in: context)
        ExpenseEditor.setCategory(food, for: card, in: context)
        #expect(ExpenseEditor.pastMatches(for: card, in: context).isEmpty)
        ExpenseEditor.alwaysCategorise(like: card, in: context)
        #expect(transfer.category == nil)
        #expect(transfer.needsCategory)
    }

    @Test func clearingATransfersCategoryUndoesItsAlwaysRule() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        let transfer = TestSupport.addExpense("4.00", merchant: "Tan Wei Ming", date: TestSupport.date(2026, 3, 10), in: context)
        transfer.source = .payNow
        ExpenseEditor.setCategory(food, for: transfer, in: context)
        ExpenseEditor.alwaysCategorise(like: transfer, in: context)
        #expect(try Categorizer.transferRule(for: "Tan Wei Ming", in: context)?.name == "Food & Drink")
        ExpenseEditor.setCategory(nil, for: transfer, in: context)
        #expect(try Categorizer.transferRule(for: "Tan Wei Ming", in: context) == nil)
    }

    @Test func settingsRulesDontTouchTransferRules() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        let shopping = try TestSupport.category("Shopping", in: context)
        Categorizer.learnTransferRule(person: "Ah Seng", category: food, in: context)
        let saved = try #require(MerchantRuleManager.save(pattern: "Ah Seng", category: shopping, editing: nil, in: context))
        #expect(!saved.forTransfers)
        // The transfer rule is still there, unchanged, beside the new merchant rule.
        #expect(try Categorizer.transferRule(for: "Ah Seng", in: context)?.name == "Food & Drink")
        #expect(try Categorizer.category(for: "Ah Seng", in: context)?.name == "Shopping")
    }

    @Test func rulePatternsAreMigratedToCleanedNamesOnce() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        let defaults = try #require(UserDefaults(suiteName: "rule-migration-\(UUID().uuidString)"))
        context.insert(MerchantRule(pattern: "netsqr 8821 kopitiam", category: food))
        context.insert(MerchantRule(pattern: "ntuc fp", category: food))
        Categorizer.migrateRulePatterns(in: context, defaults: defaults)
        let patterns = try context.fetch(FetchDescriptor<MerchantRule>()).map(\.pattern).sorted()
        #expect(patterns == ["kopitiam", "ntuc fairprice"])
        #expect(try Categorizer.category(for: MerchantCleaner.clean("NETSQR 9921 KOPITIAM"), in: context)?.name == "Food & Drink")
    }

    @Test func referenceWordsOnlyGoWithTheirCode() {
        #expect(MerchantCleaner.clean("HALLMARK CARD") == "Hallmark Card")
        #expect(MerchantCleaner.clean("BOOKSHOP CARD 1234") == "Bookshop")
    }
}
