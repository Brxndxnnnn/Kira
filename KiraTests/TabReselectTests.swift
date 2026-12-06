import Foundation
import Testing
@testable import Kira

@MainActor
struct TabReselectTests {
    /// Tapping the tab you're on, as across iOS: back to the list first, then to the top.
    @Test func tappingTheCurrentTabGoesBackThenUp() {
        let router = AppRouter()
        router.tab = .transactions
        router.transactionsPath = [Expense(amount: 5, merchant: "Toast Box")]

        router.tabSelection.wrappedValue = .transactions
        #expect(router.transactionsPath.isEmpty, "inside an entry: back to the list")
        #expect(router.scrollToTopRequests[.transactions] == nil)

        router.tabSelection.wrappedValue = .transactions
        #expect(router.scrollToTopRequests[.transactions] == 1, "on the list: up to the top")
    }

    @Test func switchingTabsDoesNeither() {
        let router = AppRouter()
        router.homePath = [Expense(amount: 5, merchant: "Toast Box")]
        router.tabSelection.wrappedValue = .settings
        #expect(router.tab == .settings)
        #expect(router.homePath.count == 1, "the other tab keeps its place")
        #expect(router.scrollToTopRequests.isEmpty)
    }
}
