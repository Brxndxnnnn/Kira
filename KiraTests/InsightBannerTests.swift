import Foundation
import Testing
@testable import Kira

struct InsightBannerTests {
    private let calendar = TestSupport.calendar
    /// 15 March 2026, noon SGT.
    private let now = TestSupport.date(2026, 3, 15)

    private func inputs(_ change: (inout InsightInputs) -> Void = { _ in }) -> InsightInputs {
        var value = InsightInputs(now: now, currency: "SGD")
        change(&value)
        return value
    }

    private func make(_ value: InsightInputs) -> [InsightBanner] {
        InsightBanners.make(value, calendar: calendar)
    }

    // MARK: - Daily

    @Test func dailyNeedsAUsualDay() {
        #expect(InsightBanners.daily(inputs { $0.todaySpend = 50 }) == nil)
    }

    @Test func dailySaysWhatDroveTheDay() throws {
        let over = try #require(InsightBanners.daily(inputs {
            $0.todaySpend = 120; $0.usualDay = 50
            $0.dayTopCategory = .init(name: "Food & Drink", amount: 80)
        }))
        #expect(over.title == "Bigger day than usual")
        #expect(over.message == "Food & Drink was $80.00 of today's $120.00.")
        #expect(over.tone == .warning)

        let single = try #require(InsightBanners.daily(inputs {
            $0.todaySpend = 20; $0.usualDay = 50
            $0.dayTopCategory = .init(name: "Transport", amount: 20)
        }))
        #expect(single.title == "Light day so far")
        #expect(single.message == "All $20.00 of today's spending went on Transport.")
        #expect(single.tone == .good)

        let plain = try #require(InsightBanners.daily(inputs { $0.todaySpend = 50; $0.usualDay = 50 }))
        #expect(plain.title == "About a usual day")
        #expect(plain.message == "$50.00 spent today, against a usual $50.00.")
    }

    @Test func dailyFallsBackToYesterdayBeforeTodaysFirstPayment() throws {
        let banner = try #require(InsightBanners.daily(inputs {
            $0.yesterdaySpend = 120; $0.usualDay = 40
            $0.dayTopCategory = .init(name: "Shopping", amount: 90)
        }))
        #expect(banner.title == "Yesterday was a big day")
        #expect(banner.id == "daily.yesterday")
        // Ticking yesterday's recap doesn't hide today's banner later on.
        let today = try #require(InsightBanners.daily(inputs { $0.todaySpend = 30; $0.usualDay = 40 }))
        #expect(today.id == "daily.today")
        #expect(banner.message == "Shopping was $90.00 of yesterday's $120.00.")
        #expect(InsightBanners.daily(inputs { $0.usualDay = 40 }) == nil)
    }

    // MARK: - Monthly

    private func monthly(_ change: (inout InsightInputs) -> Void) -> InsightBanner? {
        InsightBanners.monthly(inputs(change), calendar: calendar)
    }

    @Test func monthlyProjectsTheMonthsEnd() throws {
        // $600 by 15 March is $40 a day: about $1,240 over 31 days.
        let bigger = try #require(monthly {
            $0.monthTotal = 600; $0.lastMonthTotal = 1000; $0.dayOfMonth = 15; $0.daysInMonth = 31
        })
        #expect(bigger.title == "Heading for a bigger month")
        #expect(bigger.message == "At this pace March ends around $1,240, against $1,000 last month.")
        #expect(bigger.tone == .warning)

        let lighter = try #require(monthly {
            $0.monthTotal = 300; $0.lastMonthTotal = 1000; $0.dayOfMonth = 15; $0.daysInMonth = 31
        })
        #expect(lighter.title == "Heading for a lighter month")
        #expect(lighter.tone == .good)

        let usual = try #require(monthly {
            $0.monthTotal = 500; $0.lastMonthTotal = 1000; $0.dayOfMonth = 15; $0.daysInMonth = 31
        })
        #expect(usual.title == "On course for a usual month")
    }

    @Test func projectionOnlyCountsThePartOfTodayThatHasPassed() throws {
        // 7am on the 5th: 4 full days and 0.29 of today. $400 so far.
        let banner = try #require(monthly {
            $0.monthTotal = 400; $0.lastMonthTotal = 1000
            $0.dayOfMonth = 5; $0.daysElapsed = 4 + 7.0 / 24; $0.daysInMonth = 30
        })
        // 400 / 4.29 × 30 ≈ 2,796, not 400 / 5 × 30 = 2,400.
        #expect(banner.message.contains("around $2,796"))
    }

    @Test func projectionNeedsNoLastMonthButWaitsForTheFifth() {
        // Home's total shows the projection even in a first month of use.
        let first = inputs { $0.monthTotal = 600; $0.dayOfMonth = 15; $0.daysInMonth = 31 }
        #expect(InsightBanners.projectedMonthTotal(first) == 1240)

        let early = inputs { $0.monthTotal = 100; $0.dayOfMonth = 4; $0.daysInMonth = 31 }
        #expect(InsightBanners.projectedMonthTotal(early) == nil)

        let nothing = inputs { $0.dayOfMonth = 15; $0.daysInMonth = 31 }
        #expect(InsightBanners.projectedMonthTotal(nothing) == nil)
    }

    @Test func monthlyEarlyOrWithoutLastMonthNamesTheTopCategory() throws {
        let top = InsightInputs.TopCategory(name: "Transport", total: 126, fraction: 0.42)
        let noHistory = try #require(monthly { $0.monthTotal = 300; $0.dayOfMonth = 15; $0.topCategory = top })
        #expect(noHistory.title == "Transport leads this month")
        #expect(noHistory.message == "$126.00 so far, 42% of what you've spent.")

        let early = try #require(monthly {
            $0.monthTotal = 300; $0.lastMonthTotal = 1000; $0.dayOfMonth = 3; $0.topCategory = top
        })
        #expect(early.title == "Transport leads this month")
        #expect(monthly { _ in } == nil)
    }

    // MARK: - Automation

    @Test func automationSaysNothingBeforeSetup() {
        #expect(InsightBanners.automation(inputs(), calendar: calendar) == nil)
    }

    @Test func automationWarnsAfterThreeQuietDays() throws {
        let quiet = inputs { $0.lastCapture = TestSupport.date(2026, 3, 12, hour: 23) }
        let banner = try #require(InsightBanners.automation(quiet, calendar: calendar))
        #expect(banner.id == "automation.stale")
        #expect(banner.title == "No payments caught for 3 days")
        #expect(banner.action == .openSetup)
        // A warning goes to the front of the stack.
        #expect(make(quiet).first?.id == "automation.stale")
    }

    @Test func automationConfirmsItIsWorking() throws {
        let working = inputs {
            $0.lastCapture = TestSupport.date(2026, 3, 15, hour: 10)
            $0.recentCaptureCount = 12
        }
        let banner = try #require(InsightBanners.automation(working, calendar: calendar))
        #expect(banner.title == "Capture is working")
        #expect(banner.message == "12 payments logged automatically this week. Last captured 2h ago.")
        #expect(InsightBanners.automation(inputs { $0.lastCapture = TestSupport.date(2026, 3, 14) }, calendar: calendar) == nil)
    }

    // MARK: - Order and guides

    @Test func stackOrder() {
        let all = make(inputs {
            $0.todaySpend = 30; $0.usualDay = 50
            $0.monthTotal = 300; $0.topCategory = .init(name: "Food", total: 300, fraction: 1)
            $0.lastCapture = TestSupport.date(2026, 3, 15, hour: 9); $0.recentCaptureCount = 3
        })
        #expect(all.map(\.kind) == [.daily, .monthly, .automation, .guide])
    }

    @Test func oneGuideADayTakingTurns() {
        let today = InsightBanners.guide(for: now, calendar: calendar)
        let tomorrow = InsightBanners.guide(for: TestSupport.date(2026, 3, 16), calendar: calendar)
        #expect(today.kind == .guide)
        #expect(today.id != tomorrow.id)
        #expect(make(inputs()).map(\.id) == [today.id])
        #expect(Set(InsightBanners.guides.map(\.id)).count == InsightBanners.guides.count)
    }

    // MARK: - Dismissal

    @Test func tickedBannersStayHiddenForTheDayOnly() {
        var dismissed = DismissedBanners(raw: "", now: now, calendar: calendar)
        #expect(dismissed.day == "2026-03-15")
        dismissed.ids.insert("monthly")
        dismissed.ids.insert("daily.today")
        #expect(dismissed.raw == "2026-03-15|daily.today,monthly")

        let banners = make(inputs { $0.todaySpend = 30; $0.usualDay = 50; $0.monthTotal = 300; $0.topCategory = .init(name: "Food", total: 300, fraction: 1) })
        let laterToday = DismissedBanners(raw: dismissed.raw, now: TestSupport.date(2026, 3, 15, hour: 23), calendar: calendar)
        #expect(laterToday.visible(banners).map(\.kind) == [.guide])

        let tomorrow = DismissedBanners(raw: dismissed.raw, now: TestSupport.date(2026, 3, 16, hour: 0, minute: 1), calendar: calendar)
        #expect(tomorrow.ids.isEmpty)
        #expect(tomorrow.visible(banners).count == banners.count)
    }

    // MARK: - From expenses

    @Test func inputsFromExpenses() throws {
        let context = try TestSupport.makeContext()
        var expenses: [Expense] = []
        // Five earlier days at $40 make the usual day $40.
        for day in 5...9 {
            expenses.append(TestSupport.addExpense("40", date: TestSupport.date(2026, 3, day), in: context))
        }
        expenses.append(TestSupport.addExpense("25", date: TestSupport.date(2026, 3, 14, hour: 20), in: context))
        expenses.append(TestSupport.addExpense("12.50", date: TestSupport.date(2026, 3, 15, hour: 8), in: context))
        expenses.append(TestSupport.addExpense("9", date: TestSupport.date(2026, 3, 15, hour: 9), in: context))

        let summary = HomeSummary(expenses: expenses, now: now, calendar: calendar, homeCurrency: "SGD")
        let value = InsightInputs(expenses: expenses, summary: summary, lastCapture: nil, now: now, calendar: calendar, homeCurrency: "SGD")
        #expect(value.todaySpend == Decimal(string: "21.5"))
        #expect(value.yesterdaySpend == 25)
        #expect(value.usualDay == 40)
        #expect(value.monthTotal == Decimal(string: "246.5"))
        #expect(value.dayTopCategory?.amount == Decimal(string: "21.5"))
        #expect(value.dayOfMonth == 15)
        #expect(value.daysElapsed == 14.5) // noon on the 15th
        #expect(value.daysInMonth == 31)
        #expect(value.recentCaptureCount == 0) // added by hand
    }
}
