import Combine
import SwiftData
import SwiftUI

struct HomeView: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    @Query private var expenses: [Expense]
    @Query(filter: #Predicate<Expense> { $0.statusRaw == "needsReview" })
    private var needingReview: [Expense]
    @Query(filter: #Predicate<Expense> { $0.needsCategory && $0.statusRaw != "needsReview" })
    private var unsortedTransfers: [Expense]
    @Query(CaptureStatus.latestCaptureDescriptor) private var latestCapture: [Expense]
    @State private var showsCaughtUp = false

    @Namespace private var zoom
    /// The date Home reads as "now". Kept live (refreshed when the app comes
    /// back and when the day changes), so a Home left open past midnight moves
    /// to the new day: today's totals, and today's ticked banners.
    @State private var now: Date

    init(now: Date = .now) {
        _now = State(initialValue: now)
        // From the start of last month, or the 31 days the usual day needs if
        // that reaches further back (early March, or the 1st after a 30-day month).
        let calendar = Calendar.current
        let recentStart = calendar.date(byAdding: .day, value: -31, to: calendar.startOfDay(for: now)) ?? now
        let cutoff = min(HomeSummary.windowStart(now: now), recentStart)
        _expenses = Query(
            filter: #Predicate<Expense> { $0.date >= cutoff },
            sort: \Expense.date,
            order: .reverse
        )
    }

    var body: some View {
        let summary = HomeSummary(expenses: summaryExpenses, now: now)

        ScrollView {
            VStack(spacing: Theme.Spacing.xl) {
                VStack(spacing: Theme.Spacing.l) {
                    MonthHero(summary: summary)
                    HomeCaptureStatus()
                }

                InsightBannerStack(banners: banners(summary), now: now, onAction: perform)

                SpendCalendarCard(now: now)

                if thingsToCheck > 0 {
                    ToCheckCard(reviewCount: needingReview.count, transferCount: unsortedTransfers.count) {
                        openThingsToCheck()
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                } else if showsCaughtUp {
                    CaughtUpCard()
                        .transition(.scale(scale: 0.95).combined(with: .opacity))
                }

                if summary.isEmpty {
                    EmptyStateView(
                        symbol: "sparkles",
                        title: "A fresh month",
                        message: "Nothing spent yet this month. Apple Pay payments appear here once capture is set up, or you can add one yourself.",
                        actionTitle: "Add Expense"
                    ) { router.isAddingExpense = true }
                    .padding(.top, Theme.Spacing.l)
                } else {
                    if !summary.categories.isEmpty {
                        CategoryBreakdownCard(summary: summary)
                    }
                    if !summary.cards.isEmpty {
                        CardSpendingCard(slices: summary.cards)
                    }
                }

                if !summary.recent.isEmpty {
                    recentSection(summary.recent)
                }
            }
            .padding(.horizontal, Theme.Spacing.l)
            .padding(.bottom, Theme.Spacing.xxl)
            .kiraAnimation(value: thingsToCheck)
            .kiraAnimation(value: showsCaughtUp)
            .kiraAnimation(value: expenses.count)
        }
        .scrollsToTop(on: router.scrollToTopRequests[.home] ?? 0)
        .background(Color.kiraBackground)
        .navigationTitle("Kira")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .toolbar {
            // The wordmark at the leading edge, as Instagram does, in place of the
            // title. "Kira" stays the title for VoiceOver and the back button.
            if #available(iOS 26, *) {
                ToolbarItem(placement: .topBarLeading) { wordmark }
                    .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .topBarLeading) { wordmark }
            }
            ToolbarItem(placement: .topBarTrailing) { AddExpenseButton() }
        }
        .sensoryFeedback(.success, trigger: showsCaughtUp) { old, new in !old && new }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { now = .now }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            now = .now
        }
        .onChange(of: thingsToCheck) { old, new in
            guard old > 0, new == 0 else { return }
            showsCaughtUp = true
            Task {
                try? await Task.sleep(for: .seconds(2.5))
                showsCaughtUp = false
            }
        }
        .navigationDestination(for: Expense.self) { expense in
            ExpenseDetailView(expense: expense)
                .navigationTransition(.zoom(sourceID: expense.persistentModelID, in: zoom))
        }
    }

    private var wordmark: some View {
        Image("KiraWordmark")
            .resizable()
            .scaledToFit()
            // The artwork has room around the letters; this makes the letters
            // about as tall as a large title.
            .frame(width: 86, height: 40)
            .fixedSize()
            .accessibilityLabel("Kira")
            .accessibilityAddTraits(.isHeader)
    }

    /// Payments missing details plus transfers waiting for a category. A PayLah!
    /// transfer missing its amount counts once: it joins the transfers when the
    /// amount is in.
    private var thingsToCheck: Int { needingReview.count + unsortedTransfers.count }

    /// Home's own window (this month and last); the query may reach further back for the usual day.
    private var summaryExpenses: [Expense] {
        let start = HomeSummary.windowStart(now: now)
        return expenses.filter { $0.date >= start }
    }

    private func banners(_ summary: HomeSummary) -> [InsightBanner] {
        InsightBanners.make(InsightInputs(
            expenses: expenses, summary: summary, lastCapture: latestCapture.first?.date, now: now
        ))
    }

    private func perform(_ action: InsightBanner.Action) {
        switch action {
        case .none: break
        case .openSetup: router.isShowingSetup = true
        case .addExpense: router.isAddingExpense = true
        case .openTab(let tab): router.tab = tab
        case .openSettings(let route):
            router.settingsPath = [route]
            router.tab = .settings
        }
    }

    /// Review first, since an entry may need its amount before it can be sorted;
    /// Review's Continue then opens the transfers.
    private func openThingsToCheck() {
        if needingReview.isEmpty {
            router.isSortingTransfers = true
        } else {
            router.isReviewing = true
        }
    }

    private func recentSection(_ recent: [Expense]) -> some View {
        VStack(spacing: Theme.Spacing.m) {
            SectionHeader(title: "Recent") {
                Button("See All") { router.tab = .transactions }
                    .font(.subheadline.weight(.medium))
            }
            KiraCard(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(recent) { expense in
                        NavigationLink(value: expense) {
                            ExpenseRow(expense: expense, showsDate: true)
                                .padding(.horizontal, Theme.Spacing.l)
                                .padding(.vertical, Theme.Spacing.m)
                        }
                        .buttonStyle(PressableStyle())
                        .matchedTransitionSource(id: expense.persistentModelID, in: zoom)
                        .transition(.move(edge: .top).combined(with: .opacity))

                        if expense.persistentModelID != recent.last?.persistentModelID {
                            Divider().padding(.leading, 68)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Hero

private struct MonthHero: View {
    let summary: HomeSummary

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animatedTotal: Double = 0

    var body: some View {
        VStack(spacing: Theme.Spacing.s) {
            Text(summary.monthStart.formatted(.dateTime.month(.wide)))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)

            CountUpAmount(animated: animatedTotal, exact: summary.total)
                .font(.heroAmount(size: 56))
                .minimumScaleFactor(0.5)
                .lineLimit(1)

            ComparisonPill(summary: summary)

            if case .up = summary.change, let rise = summary.biggestRise {
                Text("Mostly \(rise.name), up \(Money.format(rise.increase))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }

            if !summary.foreignTotals.isEmpty {
                Text("Plus " + summary.foreignTotals
                    .map { Money.format($0.total, currency: $0.currencyCode) }
                    .formatted(.list(type: .and)) + " in other currencies")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Theme.Spacing.xl)
        .padding(.bottom, Theme.Spacing.s)
        .accessibilityElement(children: .combine)
        .onChange(of: summary.total, initial: true) { _, newValue in
            withAnimation(Theme.Motion.resolve(Theme.Motion.countUp, reduceMotion: reduceMotion)) {
                animatedTotal = newValue.doubleValue
            }
        }
    }
}

private struct ComparisonPill: View {
    let summary: HomeSummary

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(tint.opacity(0.13), in: .capsule)
            .contentTransition(.numericText())
    }

    private var text: String {
        switch summary.change {
        case .up(let percent): "\(percent)% more than this point last month"
        case .down(let percent): "\(percent)% less than this point last month"
        case .same: "Same as this point last month"
        case nil:
            summary.lastMonthTotal > 0
                ? "\(Money.format(summary.lastMonthTotal)) last month"
                : "No spending last month to compare"
        }
    }

    private var symbol: String {
        switch summary.change {
        case .up: "arrow.up.right"
        case .down: "arrow.down.right"
        case .same: "equal"
        case nil: "calendar"
        }
    }

    private var tint: Color {
        // Spending more isn't a mistake to be warned about: only less is coloured,
        // as good news.
        switch summary.change {
        case .down: .green
        case .up, .same, nil: .secondary
        }
    }
}

// MARK: - Things to check

/// One card for everything waiting on the user, instead of a banner each.
private struct ToCheckCard: View {
    let reviewCount: Int
    let transferCount: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.m) {
                Image(systemName: reviewCount > 0 ? "checklist" : "arrow.left.arrow.right.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .symbolEffect(.bounce, value: total)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Self.title(reviewCount: reviewCount, transferCount: transferCount))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .contentTransition(.numericText())
                    Text(Self.detail(reviewCount: reviewCount, transferCount: transferCount))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(Theme.Spacing.l)
            .background(.tint.opacity(0.12), in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityHint("Goes through them one at a time")
    }

    private var total: Int { reviewCount + transferCount }

    static func title(reviewCount: Int, transferCount: Int) -> String {
        switch (reviewCount, transferCount) {
        case (0, 1): "What was your transfer for?"
        case (0, let n): "What were your \(n) transfers for?"
        case (1, 0): "1 payment needs a detail"
        case (let n, 0): "\(n) payments need a detail"
        case (let r, let t): "\(r + t) things to check"
        }
    }

    static func detail(reviewCount: Int, transferCount: Int) -> String {
        switch (reviewCount, transferCount) {
        case (0, _): "Pick a category for PayNow and PayLah! payments."
        case (_, 0): "Kira couldn't read everything. It takes a tap or two."
        case (let r, let t):
            [r == 1 ? "1 payment missing a detail" : "\(r) payments missing a detail",
             t == 1 ? "1 transfer to sort" : "\(t) transfers to sort"].joined(separator: ", ")
        }
    }
}

/// Shown for a moment after the last thing is checked.
private struct CaughtUpCard: View {
    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            Image(systemName: "checkmark.seal.fill")
                .font(.title2)
                .foregroundStyle(.green)
                .frame(width: 32)
            Text("All caught up")
                .font(.subheadline.weight(.semibold))
            Spacer(minLength: 0)
        }
        .padding(Theme.Spacing.l)
        .background(.green.opacity(0.12), in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Cards

private struct CardSpendingCard: View {
    let slices: [HomeSummary.CardSlice]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            SectionHeader("Paid With")
            KiraCard {
                VStack(spacing: Theme.Spacing.l) {
                    ForEach(slices) { slice in
                        VStack(spacing: Theme.Spacing.s) {
                            HStack(spacing: Theme.Spacing.s) {
                                Image(systemName: slice.card?.symbol ?? "banknote.fill")
                                    .font(.subheadline)
                                    .foregroundStyle(slice.color)
                                    .frame(width: 24)
                                Text(slice.name)
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(1)
                                Spacer(minLength: Theme.Spacing.s)
                                Text(Money.format(slice.total))
                                    .font(.amount(.subheadline))
                                    .monospacedDigit()
                                    .contentTransition(.numericText(value: slice.total.doubleValue))
                            }
                            ProportionBar(fraction: appeared ? slice.fraction : 0, color: slice.color)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(slice.name), \(Money.format(slice.total)), \(Int((slice.fraction * 100).rounded())) percent")
                    }
                }
            }
        }
        .onAppear {
            withAnimation(Theme.Motion.resolve(Theme.Motion.gentle.delay(0.15), reduceMotion: reduceMotion)) {
                appeared = true
            }
        }
    }
}

#if DEBUG
#Preview("Populated") {
    NavigationStack { HomeView() }
        .environment(AppRouter())
        .modelContainer(SampleData.previewContainer)
}

#Preview("Empty") {
    NavigationStack { HomeView() }
        .environment(AppRouter())
        .modelContainer(SampleData.emptyContainer)
}
#endif
