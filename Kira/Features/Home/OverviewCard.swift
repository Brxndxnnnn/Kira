import SwiftUI

/// The top of Home: one number for the selected day or month, what it's
/// compared with, and the week's spend rings. The month is the usual view,
/// with today's spending in a row of its own; tapping that row or any day's
/// ring shows the day, and "‹ December" (or tapping the day again) goes back.
/// Tapping the label opens the month grid.

struct OverviewCard: View {
    @Binding var scope: HomeScope
    @Binding var selectedDate: Date
    @Binding var isExpanded: Bool
    let data: PeriodData
    /// The oldest entry's date: ‹ stops at its day or month. Nil when there are no entries.
    let earliest: Date?
    let now: Date

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animatedTotal: Double = 0

    private var calendar: Calendar { .current }
    private var today: Date { calendar.startOfDay(for: now) }
    private var total: Decimal { scope == .day ? (data.daySummary?.totalSpend ?? 0) : data.month.total }

    var body: some View {
        KiraCard {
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
                        .contentTransition(.opacity)
                    if let comparison {
                        pill(comparison)
                            .padding(.top, Theme.Spacing.xs)
                    }
                    ForEach(detailLines, id: \.self) { line in
                        Text(line)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)

                if isExpanded {
                    monthGrid
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
                } else {
                    weekStrip
                        .transition(.opacity)
                }

                if scope == .month {
                    todayRow
                }
            }
        }
        .animation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion), value: isExpanded)
        .sensoryFeedback(.selection, trigger: scope)
        .animation(Theme.Motion.resolve(Theme.Motion.snappy, reduceMotion: reduceMotion), value: scope)
        .sensoryFeedback(.selection, trigger: selectedDate)
        .onChange(of: total, initial: true) { _, value in
            withAnimation(Theme.Motion.resolve(Theme.Motion.countUp, reduceMotion: reduceMotion)) {
                animatedTotal = value.doubleValue
            }
        }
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

    /// ‹ TODAY ▾ › or ‹ DECEMBER ▾ ›. With the grid open it always steps months.
    /// ‹ stops at the oldest entry, › at today; with nowhere to go either way,
    /// there are no arrows at all.
    private var header: some View {
        let stepScope: HomeScope = isExpanded ? .month : scope
        let unit = stepScope == .day ? "day" : "month"
        let canGoBack = HomePeriod.canStepBack(selectedDate, scope: stepScope, earliest: earliest)
        let canGoForward = HomePeriod.canStepForward(selectedDate, scope: stepScope, today: today)
        let showsArrows = canGoBack || canGoForward
        return HStack {
            if showsArrows {
                stepButton("Previous \(unit)", systemImage: "chevron.left") {
                    selectedDate = HomePeriod.step(selectedDate, by: -1, scope: stepScope, today: today)
                }
                .disabled(!canGoBack)
            }
            Spacer()
            Button {
                isExpanded.toggle()
            } label: {
                HStack(spacing: 4) {
                    Text(HomePeriod.label(selectedDate, scope: isExpanded ? .month : scope, today: today))
                        .contentTransition(.numericText())
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down").font(.caption2.weight(.bold))
                }
                .font(.subheadline.weight(.bold))
                .tracking(0.6)
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.vertical, 6)
                .background(Color.kiraFill, in: .capsule)
            }
            .buttonStyle(PressableStyle())
            .accessibilityHint(isExpanded ? "Hides the month" : "Shows the month")
            Spacer()
            if showsArrows {
                stepButton("Next \(unit)", systemImage: "chevron.right") {
                    selectedDate = HomePeriod.step(selectedDate, by: 1, scope: stepScope, today: today)
                }
                .disabled(!canGoForward)
            }
        }
        // The same height with or without arrows, so nothing below moves.
        .frame(minHeight: 44)
    }

    private func showMonth() {
        scope = .month
    }

    private func showDay(_ day: Date) {
        selectedDate = day
        scope = .day
        isExpanded = false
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
                        if let phrase = summary?.statusPhrase {
                            Text(phrase)
                                .font(.caption)
                                .foregroundStyle(summary?.status == .under ? Color.green : .secondary)
                        } else if summary?.hasSpending != true {
                            Text("Nothing spent yet")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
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

    // MARK: - Week

    private var weekStrip: some View {
        HStack(spacing: 0) {
            ForEach(HomePeriod.week(containing: selectedDate), id: \.self) { day in
                VStack(spacing: 6) {
                    Text(day.formatted(.dateTime.weekday(.narrow)))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    dayCell(day, size: 40, lineWidth: 3.5, dimsOtherMonths: false)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Month grid

    private var monthGrid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
        let month = HomePeriod.monthStart(selectedDate)
        return VStack(spacing: Theme.Spacing.m) {
            LazyVGrid(columns: columns, spacing: 0) {
                ForEach(SpendCalendar.weekdaySymbols(calendar: calendar), id: \.self) { symbol in
                    Text(symbol)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(height: 20)
                }
                ForEach(Array(SpendCalendar.grid(for: month, calendar: calendar).enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayCell(day, size: 40, lineWidth: 3, dimsOtherMonths: true)
                            .frame(maxWidth: .infinity, minHeight: 46)
                    } else {
                        Color.clear.frame(height: 46)
                    }
                }
            }
            if let explanation = data.denominator.explanation() {
                Text("Rings fill \(explanation)")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    // MARK: - Day

    /// A day's ring with its date inside. Today has a white outline; the
    /// selected day, in Day mode, a filled circle.
    private func dayCell(_ day: Date, size: CGFloat, lineWidth: CGFloat, dimsOtherMonths: Bool) -> some View {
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
                    Circle().fill(Color.kiraFill)
                }
                if let summary, summary.hasSpending {
                    SpendRing(segments: summary.segments, fill: summary.fillFraction,
                              hasDenominator: summary.denominator.amount != nil, lineWidth: lineWidth)
                        .padding(4)
                }
                Text("\(calendar.component(.day, from: day))")
                    .font(.caption.weight(isToday || isSelected ? .bold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(summary?.status?.color ?? (isFuture ? .secondary : .primary))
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
