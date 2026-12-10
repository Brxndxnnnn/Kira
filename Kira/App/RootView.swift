import SwiftData
import SwiftUI

enum AppTab: Hashable {
    case home
    case transactions
    case settings
}

/// Screens reachable from Settings.
enum SettingsRoute: String, Hashable {
    case categories
    case rules
    case cards
    case notificationSetup
}

/// Cross-tab navigation state.
@Observable
final class AppRouter {
    var tab: AppTab = .home
    var isAddingExpense = false
    var isReviewing = false
    /// "What was this for?", one transfer at a time.
    var isSortingTransfers = false
    /// Set by Review's Continue, so the transfers open once Review has gone.
    var sortsTransfersAfterReview = false
    var isShowingSetup = false
    var isShowingOnboarding = false
    /// The payment just deleted, while the Undo bar offers it back.
    var recentlyDeleted: DeletedExpense?
    /// Navigation stacks, owned here so other screens can deep-link into them.
    var homePath: [Expense] = []
    var transactionsPath: [Expense] = []
    var settingsPath: [SettingsRoute] = []
    /// Bumped when a tab's list should scroll to the top.
    private(set) var scrollToTopRequests: [AppTab: Int] = [:]

    /// Tapping the tab you're already on, as across iOS: back to the list if
    /// inside an entry, otherwise up to the top.
    func reselect(_ tab: AppTab) {
        switch tab {
        case .home where !homePath.isEmpty: homePath = []
        case .transactions where !transactionsPath.isEmpty: transactionsPath = []
        case .settings where !settingsPath.isEmpty: settingsPath = []
        default: scrollToTopRequests[tab, default: 0] += 1
        }
    }

    /// The tab bar's selection, noticing a tap on the tab already selected.
    var tabSelection: Binding<AppTab> {
        Binding(
            get: { self.tab },
            set: { newTab in
                if newTab == self.tab { self.reselect(newTab) }
                self.tab = newTab
            }
        )
    }
}

struct RootView: View {
    @State private var router = AppRouter()
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        @Bindable var router = router

        TabView(selection: router.tabSelection) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) {
                NavigationStack(path: $router.homePath) { HomeView() }
            }
            Tab("Transactions", systemImage: "list.bullet.rectangle.fill", value: AppTab.transactions) {
                NavigationStack(path: $router.transactionsPath) { TransactionsView() }
            }
            Tab("Settings", systemImage: "gearshape.fill", value: AppTab.settings) {
                NavigationStack(path: $router.settingsPath) { SettingsView() }
            }
        }
        // Above the floating tab bar.
        .undoDeleteBar(bottomPadding: 84)
        .environment(router)
        .sheet(isPresented: $router.isAddingExpense) {
            ExpenseEditorSheet()
        }
        .sheet(isPresented: $router.isReviewing, onDismiss: {
            guard router.sortsTransfersAfterReview else { return }
            router.sortsTransfersAfterReview = false
            router.isSortingTransfers = true
        }) {
            ReviewView().environment(router)
        }
        .sheet(isPresented: $router.isSortingTransfers) {
            SortTransfersSheet()
        }
        .fullScreenCover(isPresented: $router.isShowingSetup) {
            SetupGuideView { router.isShowingSetup = false }
        }
        .fullScreenCover(isPresented: $router.isShowingOnboarding) {
            OnboardingView {
                AppSettings.hasCompletedOnboarding = true
                router.isShowingOnboarding = false
            }
        }
        .onAppear {
            router.isShowingOnboarding = shouldShowOnboarding
            applyDebugLaunchOptions()
        }
    }

    private var shouldShowOnboarding: Bool {
        #if DEBUG
        // Demo-data launches go straight to the app unless onboarding is asked for.
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-showOnboarding") { return true }
        if arguments.contains("-sampleData") || arguments.contains("-emptyData") || arguments.contains("-skipOnboarding") { return false }
        #endif
        return !AppSettings.hasCompletedOnboarding
    }

    /// `-tab transactions|settings`, `-addExpense`, `-showReview` and `-showSetup` open a
    /// specific screen at launch, so screens can be inspected from the command line. Debug only.
    private func applyDebugLaunchOptions() {
        #if DEBUG
        let defaults = UserDefaults.standard
        let launchArguments = ProcessInfo.processInfo.arguments
        if launchArguments.contains("-showReview") { router.isReviewing = true }
        if launchArguments.contains("-showSetup") { router.isShowingSetup = true }
        switch defaults.string(forKey: "tab") {
        case "transactions": router.tab = .transactions
        case "settings": router.tab = .settings
        default: break
        }
        // `-settingsScreen categories|rules|cards` opens a Settings sub-screen.
        if let route = defaults.string(forKey: "settingsScreen").flatMap(SettingsRoute.init) {
            router.tab = .settings
            router.settingsPath = [route]
        }
        if ProcessInfo.processInfo.arguments.contains("-addExpense") { router.isAddingExpense = true }
        // `-captureAmount "S$12.50" -captureMerchant "TOAST BOX" -captureCard "DBS"` runs the same
        // code path as the Wallet automation, which the Simulator cannot trigger.
        if defaults.object(forKey: "captureAmount") != nil || defaults.object(forKey: "captureMerchant") != nil {
            let capture = RawCapture(
                source: .applePay,
                merchant: defaults.string(forKey: "captureMerchant"),
                amount: defaults.string(forKey: "captureAmount"),
                card: defaults.string(forKey: "captureCard")
            )
            Task {
                // `-captureDelay N` waits N seconds first, to watch the UI react to an arriving capture.
                try? await Task.sleep(for: .seconds(defaults.double(forKey: "captureDelay")))
                let dialog = await CaptureCoordinator.handle(capture, in: modelContext)
                print("Simulated capture: \(dialog)")
            }
        }
        #endif
    }
}

/// Toolbar "+" shared by Home and Transactions.
struct AddExpenseButton: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        Button {
            router.isAddingExpense = true
        } label: {
            Image(systemName: "plus.circle.fill")
                .symbolRenderingMode(.hierarchical)
                .font(.title3)
        }
        .accessibilityLabel("Add expense")
    }
}

#if DEBUG
#Preview("Populated") {
    RootView().modelContainer(SampleData.previewContainer)
}

#Preview("Empty") {
    RootView().modelContainer(SampleData.emptyContainer)
}
#endif
