import SwiftUI

/// The top of Home: one number for the selected day or month, what it's
/// compared with, and the week's spend rings. The month is the usual view,
/// with today's spending in a row of its own; tapping that row or any day's
/// ring shows the day, and "‹ December" (or tapping the day again) goes back.
/// Tapping the label opens the whole month.

struct OverviewCard: View {
    @Binding var scope: HomeScope
    @Binding var selectedDate: Date
    @Binding var isExpanded: Bool
    let data: PeriodData
    /// The oldest entry's date: ‹ stops at its day or month. Nil when there are no entries.
    let earliest: Date?
    let now: Date
    /// The whole card, as on a phone; or, side by side on a wide screen (an
    /// unfolded iPhone Duo, an iPad), the summary on one side and the month's
    /// calendar on the other.
    var layout: Layout = .full

    enum Layout {
        /// Total, comparison, the week's rings (the whole month when opened) and today's row.
        case full
        /// The same without the calendar, which has a side of its own.
        case summary
        /// Only the calendar, always showing the whole month, with month arrows.
        case calendar
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animatedTotal: Double = 0
    /// The selected day's disc slides from day to day rather than jumping.
    @Namespace private var selection

    private var calendar: Calendar { .current }
    private var today: Date { calendar.startOfDay(for: now) }
    private var total: Decimal { scope == .day ? (data.daySummary?.totalSpend ?? 0) : data.month.total }

    var body: some View {
        KiraCard {
            if layout == .calendar {
                VStack(spacing: Theme.Spacing.l) {
                    monthHeader
                    calendarView
                }
            } else {
                summary
            }
        }
        .sensoryFeedback(.selection, trigger: scope)
        .sensoryFeedback(.selection, trigger: selectedDate)
        .onChange(of: total, initial: true) { _, value in
            withAnimation(Theme.Motion.resolve(Theme.Motion.countUp, reduceMotion: reduceMotion)) {
                animatedTotal = value.doubleValue
            }
        }
    }

    private var summary: some View {
            VStack(spacing: Theme.Spacing.l) {
                VStack(spacing: Theme.Spacing.xs) {
                    if scope == .day {
                        backToMonth
                            .transition(.opacity.combined(with: .move(edge: .leading)))
                    }
                    header
                }

                VStack(spacing: Theme.Spacing.s) {
                    CountUpAmount(animated: animatedTotal, exact: total)
                        .font(.heroAmount(size: 52))
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                    Text(amountCaption)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                    if let comparison {
                        pill(comparison)
                            .padding(.top, Theme.Spacing.xs)
                            .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    }
                    ForEach(detailLines, id: \.self) { line in
                        Text(line)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)

                if layout == .full {
                    calendarView
                }

                if scope == .month {
                    todayRow
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                }
            }
    }

    /// The calendar side's header: ‹ December 2026 ›, always stepping by month.
    /// Moving to another month shows that month on the other side too.
    private var monthHeader: some View {
        let canGoBack = HomePeriod.canStepBack(selectedDate, scope: .month, earliest: earliest)
        let canGoForward = HomePeriod.canStepForward(selectedDate, scope: .month, today: today)
        return HStack {
            stepButton("Previous month", systemImage: "chevron.left") {
                animate {
                    selectedDate = HomePeriod.step(selectedDate, by: -1, scope: .month, today: today)
                    scope = .month
                }
            }
            .disabled(!canGoBack)
            Spacer()
            Text(HomePeriod.monthStart(selectedDate).formatted(.dateTime.month(.wide).year()))
                .font(.headline)
                .contentTransition(.numericText())
                .accessibilityAddTraits(.isHeader)
            Spacer()
            stepButton("Next month", systemImage: "chevron.right") {
                animate {
                    selectedDate = HomePeriod.step(selectedDate, by: 1, scope: .month, today: today)
                    scope = .month
                }
            }
            .disabled(!canGoForward)
        }
        .frame(minHeight: 44)
    }

    // MARK: - Header

    /// Day mode's way back: the month the day is in.
    private var backToMonth: some View {
        let month = selectedDate.formatted(.dateTime.month(.wide))
        return Button {
            showMonth()
        } label: {
            Label(month, systemImage: "chevron.left")
                .font(.subheadline.weight(.semibold))
                .padding(.vertical, 4)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel("Back to \(month)")
    }

    /// ‹ TODAY ▾ › or ‹ DECEMBER ▾ ›: always what the big number shows, so
    /// opening the grid changes neither the label nor what the arrows step by.
    /// ‹ stops at the oldest entry, › at today; with nowhere to go either way,
    /// there are no arrows at all.
    private var header: some View {
        let stepScope = scope
        let unit = stepScope == .day ? "day" : "month"
        let canGoBack = HomePeriod.canStepBack(selectedDate, scope: stepScope, earliest: earliest)
        let canGoForward = HomePeriod.canStepForward(selectedDate, scope: stepScope, today: today)
        let showsArrows = canGoBack || canGoForward
        return HStack {
            if showsArrows {
                stepButton("Previous \(unit)", systemImage: "chevron.left") {
                    animate { selectedDate = HomePeriod.step(selectedDate, by: -1, scope: stepScope, today: today) }
                }
                .disabled(!canGoBack)
            }
            Spacer()
            if layout == .full {
                Button {
                    animate { isExpanded.toggle() }
                } label: {
                    HStack(spacing: 4) {
                        Text(HomePeriod.label(selectedDate, scope: scope, today: today))
                            .contentTransition(.numericText())
                        // One chevron that turns, rather than two that swap.
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.bold))
                            .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    }
                    .font(.subheadline.weight(.bold))
                    .tracking(0.6)
                    .padding(.horizontal, Theme.Spacing.m)
                    .padding(.vertical, 6)
                    .background(Color.kiraFill, in: .capsule)
                }
                .buttonStyle(PressableStyle())
                .accessibilityHint(isExpanded ? "Hides the calendar" : "Shows the calendar")
            } else {
                // The calendar has its own side, always open: nothing to toggle.
                Text(HomePeriod.label(selectedDate, scope: scope, today: today))
                    .contentTransition(.numericText())
                    .font(.subheadline.weight(.bold))
                    .tracking(0.6)
                    .padding(.horizontal, Theme.Spacing.m)
                    .padding(.vertical, 6)
                    .background(Color.kiraFill, in: .capsule)
            }
            Spacer()
            if showsArrows {
                stepButton("Next \(unit)", systemImage: "chevron.right") {
                    animate { selectedDate = HomePeriod.step(selectedDate, by: 1, scope: stepScope, today: today) }
                }
                .disabled(!canGoForward)
            }
        }
        // The same height with or without arrows, so nothing below moves.
        .frame(minHeight: 44)
    }

    private func showMonth() {
        animate { scope = .month }
    }

    private func showDay(_ day: Date) {
        animate {
            selectedDate = day
            scope = .day
            isExpanded = false
        }
    }

    /// Every change the card makes goes through one spring, so the card, and
    /// everything on Home below it, move together. Reduce Motion: no movement.
    private func animate(_ change: () -> Void) {
        withAnimation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion), change)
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

    // MARK: - Caption

    /// What the big number is: "Spent this month", "Spent in November",
    /// "Spent today", "Spent yesterday" or "Spent on Mon 1 Dec".
    private var amountCaption: String {
        switch scope {
        case .month:
            if data.isCurrentMonth { return "Spent this month" }
            return "Spent in " + HomePeriod.label(selectedDate, scope: .month, today: today).capitalized
        case .day:
            if calendar.isDate(selectedDate, inSameDayAs: today) { return "Spent today" }
            if let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
               calendar.isDate(selectedDate, inSameDayAs: yesterday) {
                return "Spent yesterday"
            }
            let day = selectedDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
                .replacingOccurrences(of: ",", with: "")
            return "Spent on \(day)"
        }
    }

    // MARK: - Comparison

    private func pill(_ comparison: (String, String, Color)) -> some View {
        let (text, symbol, tint) = comparison
        return Label(text, systemImage: symbol)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(tint.opacity(0.13), in: .capsule)
            .contentTransition(.numericText())
    }

    /// Spending more isn't a mistake to be warned about: only less is coloured,
    /// as good news. Nil when there's nothing to compare with.
    private var comparison: (String, String, Color)? {
        switch scope {
        case .month:
            let previous = calendar.date(byAdding: .month, value: -1, to: selectedDate)
                .map { $0.formatted(.dateTime.month(.wide)) } ?? "last month"
            let basis = data.isCurrentMonth ? "this point last month" : previous
            switch data.monthChange {
            case .up(let percent): return ("\(percent)% more than \(basis)", "arrow.up.right", .secondary)
            case .down(let percent): return ("\(percent)% less than \(basis)", "arrow.down.right", .green)
            case .same: return ("Same as \(basis)", "equal", .secondary)
            case nil:
                // Last month had spending but not by this point: say what it came to.
                return data.month.lastMonthTotal > 0
                    ? ("\(Money.format(data.month.lastMonthTotal)) in \(previous)", "calendar", .secondary)
                    : nil
            }
        case .day:
            // "$0.00 · Spent today" already says it.
            guard let summary = data.daySummary, summary.hasSpending else { return nil }
            guard let status = summary.status, let phrase = summary.statusPhrase else {
                return (payments(summary.transactionCount), "creditcard", .secondary)
            }
            switch status {
            case .under: return (phrase.capitalizedFirst, "arrow.down.right", .green)
            case .near: return (phrase.capitalizedFirst, "equal", .secondary)
            case .over: return (phrase.capitalizedFirst, "arrow.up.right", .secondary)
            }
        }
    }

    private var detailLines: [String] {
        var lines: [String] = []
        switch scope {
        case .month:
            if !data.month.foreignTotals.isEmpty {
                lines.append("Plus " + data.month.foreignTotals
                    .map { Money.format($0.total, currency: $0.currencyCode) }
                    .formatted(.list(type: .and)) + " in other currencies")
            }
        case .day:
            guard let summary = data.daySummary else { break }
            var parts: [String] = []
            if let top = summary.segments.first(where: { !$0.isOther }) { parts.append("Mostly \(top.name)") }
            if summary.hasSpending, summary.status != nil { parts.append(payments(summary.transactionCount)) }
            if summary.receivedTotal > 0 { parts.append("\(Money.format(summary.receivedTotal)) received") }
            if !parts.isEmpty { lines.append(parts.joined(separator: " · ")) }
        }
        return lines
    }

    private func payments(_ count: Int) -> String {
        count == 1 ? "1 payment" : "\(count) payments"
    }

    // MARK: - Today

    /// Month view's way into a day: today's spending, in a row that opens it.
    /// A past month has no today, so it says how to open a day instead.
    @ViewBuilder
    private var todayRow: some View {
        if data.isCurrentMonth {
            let summary = data.summary(for: today)
            Button {
                showDay(today)
            } label: {
                HStack(spacing: Theme.Spacing.m) {
                    SpendRing(segments: summary?.segments ?? [], fill: summary?.fillFraction ?? 0,
                              hasDenominator: summary?.denominator.amount != nil, lineWidth: 4)
                        .frame(width: 30, height: 30)
                    Text("Today")
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: Theme.Spacing.s)
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(Money.format(summary?.totalSpend ?? 0))
                            .font(.amount(.subheadline))
                            .monospacedDigit()
                        Group {
                            if let summary, summary.hasSpending {
                                if let phrase = summary.statusPhrase {
                                    Text(phrase.capitalizedFirst)
                                        .foregroundStyle(summary.status == .under ? Color.green : .secondary)
                                } else {
                                    // No usual day yet to compare with.
                                    Text(payments(summary.transactionCount))
                                        .foregroundStyle(.secondary)
                                }
                            } else {
                                Text("Nothing spent yet")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .font(.caption)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    }
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.vertical, Theme.Spacing.s)
                .background(Color.kiraFill, in: .rect(cornerRadius: Theme.Radius.control, style: .continuous))
                .contentShape(.rect)
            }
            .buttonStyle(PressableStyle())
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows today's payments")
        } else {
            Text("Tap a day to see what you spent")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }

    // MARK: - Calendar

    /// One calendar for both states. Closed, it shows the selected day's week;
    /// open, the other weeks join it above and below, so the week you were
    /// looking at stays where it is instead of being swapped for a grid.
    private var calendarView: some View {
        let month = HomePeriod.monthStart(selectedDate)
        let rows = Self.rows(SpendCalendar.grid(for: month, calendar: calendar))
        let selectedRow = rows.firstIndex { $0.contains { $0.map { calendar.isDate($0, inSameDayAs: selectedDate) } ?? false } } ?? 0
        let isExpanded = isExpanded || layout == .calendar
        let cellSize: CGFloat = layout == .calendar ? 54 : 40
        return VStack(spacing: 0) {
            if isExpanded, scope == .day, layout != .calendar {
                // The label says the day; the calendar says which month it's showing.
                Text(month.formatted(.dateTime.month(.wide).year()))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, Theme.Spacing.s)
                    .transition(.opacity)
            }
            HStack(spacing: 0) {
                ForEach(Array(SpendCalendar.weekdaySymbols(calendar: calendar).enumerated()), id: \.offset) { column, symbol in
                    // The selected day's weekday too, so the column reads as chosen.
                    let isSelectedColumn = scope == .day && rows[selectedRow][column].map {
                        calendar.isDate($0, inSameDayAs: selectedDate)
                    } == true
                    Text(symbol)
                        .font(.caption2.weight(isSelectedColumn ? .bold : .semibold))
                        .foregroundStyle(isSelectedColumn ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 20)
            ForEach(rows.indices, id: \.self) { index in
                if isExpanded || index == selectedRow {
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { column in
                            Group {
                                if let day = rows[index][column] {
                                    dayCell(day, size: cellSize, lineWidth: layout == .calendar ? 4.5 : 3.5)
                                } else {
                                    Color.clear
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: cellSize + 6)
                        }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: index < selectedRow ? .bottom : .top)))
                }
            }
            if isExpanded, let explanation = data.denominator.explanation() {
                Text("Rings fill \(explanation)")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.top, Theme.Spacing.s)
                    .transition(.opacity)
            }
        }
    }

    /// The month's cells in weeks of seven, the last padded with blanks.
    static func rows(_ cells: [Date?]) -> [[Date?]] {
        stride(from: 0, to: cells.count, by: 7).map { start in
            let week = Array(cells[start..<min(start + 7, cells.count)])
            return week + Array(repeating: nil, count: 7 - week.count)
        }
    }

    // MARK: - Day

    /// A day's ring with its date inside. Today has a thin outline; the
    /// selected day (in Day view) a solid accent disc inside its ring with the
    /// date in bold, as calendars do, so the choice is clear at a glance and
    /// the ring's categories still show around it.
    private func dayCell(_ day: Date, size: CGFloat, lineWidth: CGFloat) -> some View {
        let summary = data.summary(for: day)
        let isFuture = day > today
        let isToday = calendar.isDate(day, inSameDayAs: today)
        let isSelected = scope == .day && calendar.isDate(day, inSameDayAs: selectedDate)
        return Button {
            if isSelected {
                // The day again: back to its month.
                showMonth()
            } else {
                showDay(day)
            }
        } label: {
            ZStack {
                if isSelected {
                    Circle()
                        .fill(Color.accentColor)
                        // Inside the ring, which stays visible around it.
                        .padding(4 + lineWidth + 2)
                        .matchedGeometryEffect(id: "selected", in: selection)
                }
                if let summary, summary.hasSpending {
                    SpendRing(segments: summary.segments, fill: summary.fillFraction,
                              hasDenominator: summary.denominator.amount != nil, lineWidth: lineWidth)
                        .padding(4)
                }
                Text("\(calendar.component(.day, from: day))")
                    .font(.caption.weight(isToday || isSelected ? .bold : .medium))
                    .monospacedDigit()
                    // On the disc, the background colour: white on light mode's dark
                    // teal, black on dark mode's light teal.
                    .foregroundStyle(isSelected ? Color(.systemBackground)
                                     : summary?.status?.color ?? (isFuture ? .secondary : .primary))
                if isToday {
                    Circle().strokeBorder(Color.primary, lineWidth: 1)
                }
            }
            .frame(width: size, height: size)
            .opacity(isFuture ? 0.35 : 1)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
        .accessibilityLabel(summary?.accessibilityLabel() ?? "\(day.formatted(.dateTime.day().month(.wide))), nothing spent")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint(isSelected ? "Shows the month" : "Shows this day")
    }
}

private extension String {
    /// "2.7× your usual day" stays as is; "18% under…" too. Only a leading letter is raised.
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
