import SwiftData
import SwiftUI

struct HomeView: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Query private var expenses: [Expense]
    @Query(filter: #Predicate<Expense> { $0.statusRaw == "needsReview" })
    private var needingReview: [Expense]
    @Query(filter: #Predicate<Expense> { $0.needsCategory && $0.statusRaw != "needsReview" })
    private var unsortedTransfers: [Expense]
    @State private var isSortingTransfers = false

    @Namespace private var zoom
    private let now: Date

    init(now: Date = .now) {
        self.now = now
        let cutoff = HomeSummary.windowStart(now: now)
        _expenses = Query(
            filter: #Predicate<Expense> { $0.date >= cutoff },
            sort: \Expense.date,
            order: .reverse
        )
    }

    var body: some View {
        let summary = HomeSummary(expenses: expenses, now: now)

        ScrollView {
            VStack(spacing: Theme.Spacing.xl) {
                VStack(spacing: Theme.Spacing.l) {
                    MonthHero(summary: summary)
                    HomeCaptureStatus()
                }

                if !needingReview.isEmpty {
                    ReviewBanner(count: needingReview.count) { router.isReviewing = true }
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                if !unsortedTransfers.isEmpty {
                    SortTransfersBanner(count: unsortedTransfers.count) { isSortingTransfers = true }
                        .transition(.move(edge: .top).combined(with: .opacity))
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
            .kiraAnimation(value: needingReview.count)
            .kiraAnimation(value: unsortedTransfers.count)
            .kiraAnimation(value: expenses.count)
        }
        .background(Color.kiraBackground)
        .navigationTitle("Kira")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { AddExpenseButton() }
        }
        .sheet(isPresented: $isSortingTransfers) { SortTransfersSheet() }
        .navigationDestination(for: Expense.self) { expense in
            ExpenseDetailView(expense: expense)
                .navigationTransition(.zoom(sourceID: expense.persistentModelID, in: zoom))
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
        switch summary.change {
        case .up: .orange
        case .down: .green
        case .same, nil: .secondary
        }
    }
}

// MARK: - Review banner

private struct ReviewBanner: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.m) {
                Image(systemName: "exclamationmark.bubble.fill")
                    .font(.title2)
                    .foregroundStyle(.orange)
                    .symbolEffect(.bounce, value: count)

                VStack(alignment: .leading, spacing: 2) {
                    Text(count == 1 ? "1 payment needs review" : "\(count) payments need review")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .contentTransition(.numericText())
                    Text("Some details couldn't be read automatically.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(Theme.Spacing.l)
            .background(.orange.opacity(0.12), in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityHint("Opens the review queue")
    }
}

/// Transfers out that are waiting for "what was it for?".
private struct SortTransfersBanner: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.m) {
                Image(systemName: "arrow.left.arrow.right.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .symbolEffect(.bounce, value: count)
                VStack(alignment: .leading, spacing: 2) {
                    Text(count == 1 ? "What was your transfer for?" : "What were your \(count) transfers for?")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .contentTransition(.numericText())
                    Text("Pick a category for PayNow and PayLah! payments.")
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
        .accessibilityHint("Asks what each transfer was for")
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
