import SwiftData
import SwiftUI

/// Home's content for the selected day or month: the overview card, anything
/// waiting on the user, the spending breakdown and the payments. It reads the
/// selected month (and the month before, to compare), the week shown in the
/// strip, and the 31 days before today for the usual day.
struct HomePeriodView<Attention: View>: View {
    @Binding var scope: HomeScope
    @Binding var selectedDate: Date
    @Binding var isExpanded: Bool
    let now: Date
    let earliest: Date?
    let zoom: Namespace.ID
    /// Side by side, for a wide screen: the month's calendar on the left, the
    /// rest on the right, each scrolling on its own. Otherwise one column.
    var isWide = false
    @ViewBuilder var attention: Attention

    @Environment(AppRouter.self) private var router
    @Query private var expenses: [Expense]
    @Query private var recent: [Expense]

    private var calendar: Calendar { .current }

    init(
        scope: Binding<HomeScope>, selectedDate: Binding<Date>, isExpanded: Binding<Bool>,
        now: Date, earliest: Date?, zoom: Namespace.ID, isWide: Bool = false, @ViewBuilder attention: () -> Attention
    ) {
        _scope = scope
        _selectedDate = selectedDate
        _isExpanded = isExpanded
        self.now = now
        self.earliest = earliest
        self.zoom = zoom
        self.isWide = isWide
        self.attention = attention()

        let calendar = Calendar.current
        let date = selectedDate.wrappedValue
        let monthStart = HomePeriod.monthStart(date, calendar)
        let previousStart = calendar.date(byAdding: .month, value: -1, to: monthStart) ?? monthStart
        let monthEnd = calendar.date(byAdding: .month, value: 1, to: monthStart) ?? monthStart
        let week = HomePeriod.week(containing: date, calendar: calendar)
        let start = min(previousStart, week.first ?? previousStart)
        let end = max(monthEnd, week.last.flatMap { calendar.date(byAdding: .day, value: 1, to: $0) } ?? monthEnd)
        _expenses = Query(filter: #Predicate<Expense> { $0.date >= start && $0.date < end }, sort: \Expense.date, order: .reverse)
        // The usual day looks at the 30 days before today, which a past month doesn't cover.
        let recentStart = calendar.date(byAdding: .day, value: -31, to: calendar.startOfDay(for: now)) ?? now
        let recentEnd = now
        _recent = Query(filter: #Predicate<Expense> { $0.date >= recentStart && $0.date < recentEnd })
    }

    var body: some View {
        let data = PeriodData(expenses: allExpenses, selectedDate: selectedDate, now: now, calendar: calendar)
        if isWide {
            HStack(alignment: .top, spacing: Theme.Spacing.xl) {
                ScrollView {
                    overview(data, layout: .calendar)
                        .padding(.vertical, Theme.Spacing.s)
                        .padding(.bottom, Theme.Spacing.xxl)
                }
                .frame(maxWidth: .infinity)
                ScrollView {
                    VStack(spacing: Theme.Spacing.xl) {
                        attention
                        overview(data, layout: .summary)
                        details(data)
                    }
                    .padding(.vertical, Theme.Spacing.s)
                    .padding(.bottom, Theme.Spacing.xxl)
                }
                .frame(maxWidth: .infinity)
            }
        } else {
            VStack(spacing: Theme.Spacing.xl) {
                // Anything waiting on the user comes first, so it can't sit unseen
                // under the calendar. With nothing waiting, it takes no space.
                attention
                overview(data, layout: .full)
                details(data)
            }
        }
    }

    private func overview(_ data: PeriodData, layout: OverviewCard.Layout) -> some View {
        OverviewCard(scope: $scope, selectedDate: $selectedDate, isExpanded: $isExpanded,
                     data: data, earliest: earliest, now: now, layout: layout)
    }

    /// What follows the overview: the breakdown and the payments, or a fresh month's welcome.
    @ViewBuilder
    private func details(_ data: PeriodData) -> some View {
        if scope == .month, data.isCurrentMonth, data.month.isEmpty {
            EmptyStateView(
                symbol: "sparkles",
                title: "A fresh month",
                message: "Nothing spent yet this month. Apple Pay payments appear here once capture is set up, or you can add one yourself.",
                actionTitle: "Add Expense"
            ) { router.isAddingExpense = true }
        } else {
            let summary = scope == .day ? data.day : data.month
            if !summary.categories.isEmpty {
                SpendingBreakdownCard(summary: summary)
                    .transition(.opacity)
            }
            paymentsSection(data)
        }
    }

    /// Both queries together, each entry once.
    private var allExpenses: [Expense] {
        var seen = Set(expenses.map(\.persistentModelID))
        return expenses + recent.filter { seen.insert($0.persistentModelID).inserted }
    }

    // MARK: - Payments

    @ViewBuilder
    private func paymentsSection(_ data: PeriodData) -> some View {
        let list = scope == .day ? data.dayEntries : data.month.recent
        VStack(spacing: Theme.Spacing.m) {
            SectionHeader(title: paymentsTitle(data)) {
                Button("See All") { router.tab = .transactions }
                    .font(.subheadline.weight(.medium))
            }
            if list.isEmpty {
                Text(scope == .day ? "Nothing on this day." : "Nothing this month.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                KiraCard(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(list) { expense in
                            NavigationLink(value: expense) {
                                ExpenseRow(expense: expense, isCompact: true)
                                    .padding(.horizontal, Theme.Spacing.l)
                                    .padding(.vertical, Theme.Spacing.m)
                            }
                            .buttonStyle(PressableStyle())
                            .matchedTransitionSource(id: expense.persistentModelID, in: zoom)
                            .transition(.opacity)

                            if expense.persistentModelID != list.last?.persistentModelID {
                                Divider().padding(.leading, 68)
                            }
                        }
                    }
                }
            }
        }
    }

    private func paymentsTitle(_ data: PeriodData) -> String {
        switch scope {
        case .day:
            let label = HomePeriod.label(selectedDate, scope: .day, today: now, calendar: calendar)
            return label == "TODAY" ? "Today" : label == "YESTERDAY" ? "Yesterday"
                : selectedDate.formatted(.dateTime.weekday(.wide).day().month(.wide))
        case .month:
            return data.isCurrentMonth ? "Recent" : "Latest in \(selectedDate.formatted(.dateTime.month(.wide)))"
        }
    }
}

// MARK: - Data

/// Everything the period's views show, worked out once per render.
struct PeriodData {
    let selectedDay: Date
    let isCurrentMonth: Bool
    /// The selected month: this month so far against the same point last month,
    /// or a past month whole.
    let month: HomeSummary
    /// The selected day on its own, for the breakdown in Day mode.
    let day: HomeSummary
    let dayEntries: [Expense]
    let daySummary: DaySpendSummary?
    /// The month of the selected day, plus a neighbouring month when the week crosses into it.
    let calendars: [Date: SpendCalendar]

    init(expenses: [Expense], selectedDate: Date, now: Date, calendar: Calendar) {
        let day = calendar.startOfDay(for: selectedDate)
        let monthStart = HomePeriod.monthStart(day, calendar)
        let previousStart = calendar.date(byAdding: .month, value: -1, to: monthStart) ?? monthStart
        let monthEnd = calendar.date(byAdding: .month, value: 1, to: monthStart) ?? monthStart
        let isCurrentMonth = monthStart == HomePeriod.monthStart(now, calendar)

        self.selectedDay = day
        self.isCurrentMonth = isCurrentMonth
        let window = expenses.filter { $0.date >= previousStart && $0.date < monthEnd }
        // A past month is compared whole, so its summary is read as of its last moment.
        let summaryNow = isCurrentMonth ? now : monthEnd.addingTimeInterval(-1)
        self.month = HomeSummary(expenses: window, now: summaryNow, calendar: calendar)

        let dayEnd = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        let entries = expenses.filter { $0.date >= day && $0.date < dayEnd }.sorted { $0.date > $1.date }
        self.dayEntries = entries
        self.day = HomeSummary(expenses: entries, now: day, calendar: calendar, recentLimit: entries.count)

        var calendars: [Date: SpendCalendar] = [:]
        for date in [day] + HomePeriod.week(containing: day, calendar: calendar) {
            let start = HomePeriod.monthStart(date, calendar)
            if calendars[start] == nil {
                calendars[start] = SpendCalendar(expenses: expenses, month: start, now: now, calendar: calendar)
            }
        }
        self.calendars = calendars
        self.daySummary = calendars[monthStart]?.summary(for: day, calendar: calendar)
    }

    func summary(for date: Date, calendar: Calendar = .current) -> DaySpendSummary? {
        calendars[HomePeriod.monthStart(date, calendar)]?.summary(for: date, calendar: calendar)
    }

    var denominator: SpendDenominator {
        calendars[HomePeriod.monthStart(selectedDay)]?.denominator ?? .unavailable
    }

    /// The month compared with the one before: like for like this month, whole for a past one.
    var monthChange: HomeSummary.Change? {
        isCurrentMonth ? month.change : HomePeriod.change(total: month.total, previous: month.lastMonthTotal)
    }
}
