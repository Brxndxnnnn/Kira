import SwiftData
import SwiftUI

/// The calendar at the top of Home. Collapsed, it steps through days
/// (‹ TODAY ›) and shows the selected day's ring; tapping the label opens the
/// month grid, where each day has its ring. Tapping a day in the grid selects
/// it and collapses; tapping the day's summary opens its details.
struct SpendCalendarCard: View {
    let now: Date

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(AppSettings.Key.monthlyBudget, store: KiraShared.defaults) private var budgetText = ""

    @State private var selectedDate: Date
    @State private var visibleMonth: Date
    @State private var isExpanded = false

    init(now: Date = .now) {
        self.now = now
        let today = Calendar.current.startOfDay(for: now)
        _selectedDate = State(initialValue: today)
        _visibleMonth = State(initialValue: today)
        #if DEBUG
        _isExpanded = State(initialValue: ProcessInfo.processInfo.arguments.contains("-calendarExpanded"))
        #endif
    }

    var body: some View {
        let month = isExpanded ? visibleMonth : selectedDate
        let monthStart = Calendar.current.dateInterval(of: .month, for: month)?.start ?? month
        SpendCalendarMonth(
            month: monthStart, now: now, budget: AppSettings.budget(from: budgetText),
            selectedDate: $selectedDate, visibleMonth: $visibleMonth, isExpanded: $isExpanded
        )
        // A new month needs a new query.
        .id(monthStart)
        .animation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion), value: isExpanded)
    }
}

/// One month's data and the card drawn from it.
private struct SpendCalendarMonth: View {
    let month: Date
    let now: Date
    let budget: Decimal?
    @Binding var selectedDate: Date
    @Binding var visibleMonth: Date
    @Binding var isExpanded: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var expenses: [Expense]
    @State private var sheetDay: SheetDay?

    private var calendar: Calendar { .current }
    private var today: Date { calendar.startOfDay(for: now) }

    init(month: Date, now: Date, budget: Decimal?, selectedDate: Binding<Date>, visibleMonth: Binding<Date>, isExpanded: Binding<Bool>) {
        self.month = month
        self.now = now
        self.budget = budget
        _selectedDate = selectedDate
        _visibleMonth = visibleMonth
        _isExpanded = isExpanded
        let calendar = Calendar.current
        let monthEnd = calendar.date(byAdding: .month, value: 1, to: month) ?? month
        // The usual day looks at the 30 days before today, which may be in an earlier month.
        let recentStart = calendar.date(byAdding: .day, value: -31, to: calendar.startOfDay(for: now)) ?? month
        let start = min(month, recentStart)
        _expenses = Query(filter: #Predicate<Expense> { $0.date >= start && $0.date < monthEnd }, sort: \Expense.date, order: .reverse)
    }

    var body: some View {
        let data = SpendCalendar(expenses: expenses, month: month, now: now, monthlyBudget: budget)
        KiraCard {
            VStack(spacing: Theme.Spacing.m) {
                if isExpanded {
                    monthGrid(data)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
                } else {
                    dayStrip(data)
                        .transition(.opacity)
                }
            }
        }
        .sheet(item: $sheetDay) { day in
            DaySpendSheet(date: day.date, summary: data.summary(for: day.date), entries: data.entries[day.date] ?? [])
        }
    }

    // MARK: - Collapsed

    private func dayStrip(_ data: SpendCalendar) -> some View {
        let summary = data.summary(for: selectedDate)
        return VStack(spacing: Theme.Spacing.m) {
            HStack {
                stepButton("Previous day", systemImage: "chevron.left") { step(days: -1) }
                Spacer()
                Button {
                    visibleMonth = selectedDate
                    isExpanded = true
                } label: {
                    HStack(spacing: 4) {
                        Text(dayLabel(selectedDate))
                        Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                    }
                    .font(.subheadline.weight(.bold))
                    .tracking(0.6)
                    .padding(.horizontal, Theme.Spacing.m)
                    .padding(.vertical, 6)
                    .background(Color.kiraFill, in: .capsule)
                }
                .buttonStyle(PressableStyle())
                .accessibilityHint("Shows the month")
                Spacer()
                stepButton("Next day", systemImage: "chevron.right") { step(days: 1) }
                    .disabled(selectedDate >= today)
            }

            Button {
                if summary != nil { sheetDay = SheetDay(date: selectedDate) }
            } label: {
                HStack(spacing: Theme.Spacing.m) {
                    ZStack {
                        SpendRing(segments: summary?.segments ?? [], fill: summary?.fillFraction ?? 0,
                                  hasDenominator: data.denominator.amount != nil, lineWidth: 6)
                    }
                    .frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Money.format(summary?.totalSpend ?? 0))
                            .font(.amount(.title3))
                            .monospacedDigit()
                            .foregroundStyle(summary?.status?.color ?? .primary)
                        Text(caption(summary, data.denominator))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if summary != nil {
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(summary == nil)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(summary?.accessibilityLabel() ?? "\(selectedDate.formatted(.dateTime.day().month(.wide))), nothing spent")
            .accessibilityHint(summary == nil ? "" : "Shows the day's payments")
        }
    }

    private func caption(_ summary: DaySpendSummary?, _ denominator: SpendDenominator) -> String {
        guard let summary, summary.hasSpending else {
            return summary?.receivedTotal ?? 0 > 0 ? "Nothing spent · money received" : "Nothing spent"
        }
        let count = "\(summary.transactionCount) \(summary.transactionCount == 1 ? "payment" : "payments")"
        if let phrase = summary.statusPhrase { return "\(count) · \(phrase)" }
        return count
    }

    private func step(days: Int) {
        guard let next = calendar.date(byAdding: .day, value: days, to: selectedDate), next <= today else { return }
        selectedDate = next
    }

    /// TODAY, YESTERDAY, or MON 8 DEC.
    private func dayLabel(_ date: Date) -> String {
        if calendar.isDate(date, inSameDayAs: today) { return "TODAY" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: today), calendar.isDate(date, inSameDayAs: yesterday) {
            return "YESTERDAY"
        }
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)).uppercased()
            .replacingOccurrences(of: ",", with: "")
    }

    // MARK: - Expanded

    private func monthGrid(_ data: SpendCalendar) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
        let currentMonth = calendar.dateInterval(of: .month, for: today)?.start ?? today
        return VStack(spacing: Theme.Spacing.m) {
            HStack {
                stepButton("Previous month", systemImage: "chevron.left") { stepMonth(-1) }
                Spacer()
                Button {
                    isExpanded = false
                } label: {
                    HStack(spacing: 4) {
                        Text(month.formatted(.dateTime.month(.wide).year()).uppercased())
                        Image(systemName: "chevron.up").font(.caption2.weight(.bold))
                    }
                    .font(.subheadline.weight(.bold))
                    .tracking(0.6)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Hides the month")
                Spacer()
                stepButton("Next month", systemImage: "chevron.right") { stepMonth(1) }
                    .disabled(month >= currentMonth)
            }

            LazyVGrid(columns: columns, spacing: 0) {
                ForEach(SpendCalendar.weekdaySymbols(calendar: calendar), id: \.self) { symbol in
                    Text(symbol)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(height: 20)
                }
                ForEach(Array(SpendCalendar.grid(for: month, calendar: calendar).enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayCell(day, data)
                    } else {
                        Color.clear.frame(height: 46)
                    }
                }
            }

            if data.denominator.amount != nil {
                HStack(spacing: Theme.Spacing.l) {
                    legend(.under, "under")
                    legend(.near, "near")
                    legend(.over, "over budget")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityElement(children: .combine)
                if let explanation = data.denominator.explanation() {
                    Text("Rings fill \(explanation)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    private func dayCell(_ day: Date, _ data: SpendCalendar) -> some View {
        let summary = data.summary(for: day)
        let isFuture = day > today
        let isToday = calendar.isDate(day, inSameDayAs: today)
        let isSelected = calendar.isDate(day, inSameDayAs: selectedDate)
        let interactive = !isFuture && summary != nil
        return Button {
            selectedDate = day
            isExpanded = false
        } label: {
            ZStack {
                if isSelected {
                    Circle().fill(Color.kiraFill).padding(2)
                }
                if let summary, summary.hasSpending {
                    SpendRing(segments: summary.segments, fill: summary.fillFraction,
                              hasDenominator: data.denominator.amount != nil, lineWidth: 3)
                        .padding(5)
                }
                Text("\(calendar.component(.day, from: day))")
                    .font(.caption.weight(isToday ? .bold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(summary?.status?.color ?? (interactive ? .primary : .secondary))
                if isToday {
                    // Today's outline, and only today's.
                    Circle().strokeBorder(Color.primary, lineWidth: 1).padding(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 46)
            .opacity(interactive || isToday ? 1 : 0.35)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!interactive)
        .accessibilityLabel(summary?.accessibilityLabel() ?? "\(day.formatted(.dateTime.day().month(.wide))), nothing spent")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func legend(_ status: BudgetStatus, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(status.color).frame(width: 7, height: 7)
            Text(text)
        }
    }

    private func stepMonth(_ months: Int) {
        guard let next = calendar.date(byAdding: .month, value: months, to: visibleMonth) else { return }
        let currentMonth = calendar.dateInterval(of: .month, for: today)?.start ?? today
        visibleMonth = min(next, currentMonth)
    }

    private func stepButton(_ label: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .accessibilityLabel(label)
    }
}

private struct SheetDay: Identifiable {
    let date: Date
    var id: Date { date }
}
