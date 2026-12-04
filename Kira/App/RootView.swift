import SwiftData
import SwiftUI

enum AppTab: Hashable {
    case home
    case transactions
    case settings
}

/// Cross-tab navigation state.
@Observable
final class AppRouter {
    var tab: AppTab = .home
    /// Set when another screen asks Transactions to show only entries needing review.
    var wantsNeedsReviewFilter = false
    var isAddingExpense = false
    /// Navigation stacks, owned here so other screens can deep-link into them.
    var homePath: [Expense] = []
    var transactionsPath: [Expense] = []

    func showNeedsReview() {
        wantsNeedsReviewFilter = true
        tab = .transactions
    }
}

struct RootView: View {
    @State private var router = AppRouter()

    var body: some View {
        @Bindable var router = router

        TabView(selection: $router.tab) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) {
                NavigationStack(path: $router.homePath) { HomeView() }
            }
            Tab("Transactions", systemImage: "list.bullet.rectangle.fill", value: AppTab.transactions) {
                NavigationStack(path: $router.transactionsPath) { TransactionsView() }
            }
            Tab("Settings", systemImage: "gearshape.fill", value: AppTab.settings) {
                NavigationStack { SettingsView() }
            }
        }
        .environment(router)
        .sheet(isPresented: $router.isAddingExpense) {
            ExpenseEditorSheet()
        }
        .onAppear(perform: applyDebugLaunchOptions)
    }

    /// `-tab transactions|settings` and `-addExpense` open a specific screen at
    /// launch, so screens can be inspected from the command line. Debug only.
    private func applyDebugLaunchOptions() {
        #if DEBUG
        let defaults = UserDefaults.standard
        switch defaults.string(forKey: "tab") {
        case "transactions": router.tab = .transactions
        case "settings": router.tab = .settings
        default: break
        }
        if ProcessInfo.processInfo.arguments.contains("-addExpense") { router.isAddingExpense = true }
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
