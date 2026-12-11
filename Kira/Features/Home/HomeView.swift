import Combine
import SwiftData
import SwiftUI

struct HomeView: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase

    @Query(filter: #Predicate<Expense> { $0.statusRaw == "needsReview" })
    private var needingReview: [Expense]
    @Query(filter: #Predicate<Expense> { $0.needsCategory && $0.statusRaw != "needsReview" })
    private var unsortedTransfers: [Expense]
    @Query(CaptureStatus.latestCaptureDescriptor) private var latestCapture: [Expense]
    /// The oldest entry, so Home doesn't offer to go back to months with nothing in them.
    @Query(HomeView.earliestDescriptor) private var earliest: [Expense]
    @State private var showsCaughtUp = false
    @AppStorage(AppSettings.Key.notifications, store: KiraShared.defaults) private var confirmationsOn = true
    /// What iOS allows; checked on opening and on every return to Kira.
    @State private var notificationAccess: NotificationAccess = .allowed

    @Namespace private var zoom
    /// The date Home reads as "now". Kept live (refreshed when the app comes
    /// back and when the day changes), so a Home left open past midnight moves
    /// to the new day.
    @State private var now: Date
    /// What the overview shows, and every section under it.
    @State private var scope: HomeScope = .month
    @State private var selectedDate: Date
    @State private var isExpanded = false
    /// When Kira went to the background, so a return after a while starts on this month again.
    @State private var leftAt: Date?

    /// Away longer than this, and Home goes back to this month.
    static let resetAfter: TimeInterval = 5 * 60

    /// From this width (an unfolded iPhone Duo, an iPad) the calendar gets a
    /// side of its own. A phone, even a large one, stays one column.
    nonisolated static let sideBySideWidth: CGFloat = 700
    @State private var isWide = false

    private func period(isWide: Bool) -> some View {
        HomePeriodView(
            scope: $scope, selectedDate: $selectedDate, isExpanded: $isExpanded,
            now: now, earliest: earliest.first?.date, zoom: zoom, isWide: isWide
        ) {
            attention
        }
        .kiraAnimation(value: thingsToCheck)
        .kiraAnimation(value: showsCaughtUp)
    }

    static var earliestDescriptor: FetchDescriptor<Expense> {
        var descriptor = FetchDescriptor<Expense>(sortBy: [SortDescriptor(\.date)])
        descriptor.fetchLimit = 1
        return descriptor
    }

    init(now: Date = .now) {
        _now = State(initialValue: now)
        _selectedDate = State(initialValue: Calendar.current.startOfDay(for: now))
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-homeDay") { _scope = State(initialValue: .day) }
        if arguments.contains("-calendarExpanded") { _isExpanded = State(initialValue: true) }
        #endif
    }

    var body: some View {
        ZStack {
            if isWide {
                // Each side scrolls on its own, so there's no page-wide scroll view.
                period(isWide: true)
                    .padding(.horizontal, Theme.Spacing.l)
            } else {
                ScrollView {
                    period(isWide: false)
                        .padding(.horizontal, Theme.Spacing.l)
                        .padding(.top, Theme.Spacing.s)
                        .padding(.bottom, Theme.Spacing.xxl)
                }
                .scrollsToTop(on: router.scrollToTopRequests[.home] ?? 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: Bool.self) { $0.size.width >= Self.sideBySideWidth } action: { isWide = $0 }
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
            switch phase {
            case .background:
                leftAt = .now
            case .active:
                let wasToday = Calendar.current.isDate(selectedDate, inSameDayAs: now)
                now = .now
                if let leftAt, now.timeIntervalSince(leftAt) > Self.resetAfter {
                    // A day looked at last night shouldn't greet you this morning.
                    scope = .month
                    selectedDate = Calendar.current.startOfDay(for: now)
                    isExpanded = false
                } else if wasToday {
                    selectedDate = Calendar.current.startOfDay(for: now)
                }
                leftAt = nil
            default:
                break
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            // Following today across midnight, unless another day was picked.
            let wasToday = Calendar.current.isDate(selectedDate, inSameDayAs: now)
            now = .now
            if wasToday { selectedDate = Calendar.current.startOfDay(for: now) }
        }
        .onChange(of: thingsToCheck) { old, new in
            guard old > 0, new == 0 else { return }
            showsCaughtUp = true
            Task {
                try? await Task.sleep(for: .seconds(2.5))
                showsCaughtUp = false
            }
        }
        .task(id: NotificationCheck(isActive: scenePhase == .active,
                                    isGuiding: router.isShowingOnboarding || router.isShowingSetup,
                                    hasAutomaticCaptures: !latestCapture.isEmpty, confirmationsOn: confirmationsOn)) {
            await checkNotifications()
        }
        .navigationDestination(for: Expense.self) { expense in
            ExpenseDetailView(expense: expense)
                .navigationTransition(.zoom(sourceID: expense.persistentModelID, in: zoom))
        }
    }

    /// Anything waiting on the user, whatever day or month is showing.
    @ViewBuilder
    private var attention: some View {
        // Nothing captured automatically yet. Once capture works, Settings
        // shows when it last ran, and a warning comes back here if it stops.
        if latestCapture.isEmpty {
            AttentionCard(symbol: "wave.3.right.circle.fill", title: "Set up Apple Pay capture",
                          detail: "Not set up yet. Two minutes, once.") {
                router.isShowingSetup = true
            }
            .accessibilityHint("Opens the setup guide")
        }

        if NotificationAccess.homeWarns(notificationAccess, confirmationsOn: confirmationsOn,
                                        hasAutomaticCaptures: !latestCapture.isEmpty) {
            AttentionCard(symbol: "bell.slash.fill", title: "Notifications are off",
                          detail: "Kira can't confirm payments or ask what a transfer was for. Turn them on in Settings.",
                          tint: .orange) {
                NotificationAccess.openSettings()
            }
            .accessibilityHint("Opens Kira's notification settings")
        }

        if let staleCapture {
            AttentionCard(symbol: CaptureWarning.symbol, title: staleCapture.title,
                          detail: CaptureWarning.message, tint: .orange) {
                router.isShowingSetup = true
            }
            .accessibilityHint("Opens the setup guide")
        }

        if thingsToCheck > 0 {
            ToCheckCard(reviewCount: needingReview.count, transferCount: unsortedTransfers.count) {
                openThingsToCheck()
            }
            .transition(.move(edge: .top).combined(with: .opacity))
        } else if showsCaughtUp {
            CaughtUpCard()
                .transition(.scale(scale: 0.95).combined(with: .opacity))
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

    /// Days without an automatic capture, when there have been enough to say so.
    private var staleCapture: CaptureWarning? {
        CaptureWarning(lastCapture: latestCapture.first?.date, now: now)
    }

    private struct NotificationCheck: Equatable {
        let isActive: Bool
        let isGuiding: Bool
        let hasAutomaticCaptures: Bool
        let confirmationsOn: Bool
    }

    /// Asks for notification permission the first time it matters, in the
    /// foreground where iOS can show the alert; captures run in the background,
    /// where a notification without permission just disappears.
    private func checkNotifications() async {
        guard scenePhase == .active else { return }
        var access = await NotificationAccess.current()
        if NotificationAccess.shouldAsk(access, confirmationsOn: confirmationsOn,
                                        hasAutomaticCaptures: !latestCapture.isEmpty,
                                        isGuiding: router.isShowingOnboarding || router.isShowingSetup) {
            await CaptureNotifier.requestAuthorization()
            access = await NotificationAccess.current()
        }
        notificationAccess = access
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
}

// MARK: - Things to check

/// The one card style for anything waiting on the user: tinted, with a chevron.
private struct AttentionCard: View {
    let symbol: String
    let title: String
    let detail: String
    var tint: Color = .accentColor
    var bounce = 0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.m) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(tint)
                    .symbolEffect(.bounce, value: bounce)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .contentTransition(.numericText())
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(Theme.Spacing.l)
            .background(tint.opacity(0.12), in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
        }
        .buttonStyle(PressableStyle())
    }
}

/// One card for everything waiting on the user, instead of a banner each.
private struct ToCheckCard: View {
    let reviewCount: Int
    let transferCount: Int
    let action: () -> Void

    var body: some View {
        AttentionCard(
            symbol: reviewCount > 0 ? "checklist" : "arrow.left.arrow.right.circle.fill",
            title: Self.title(reviewCount: reviewCount, transferCount: transferCount),
            detail: Self.detail(reviewCount: reviewCount, transferCount: transferCount),
            bounce: total,
            action: action
        )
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
