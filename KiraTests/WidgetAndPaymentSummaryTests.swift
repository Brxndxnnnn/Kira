import Foundation
import SwiftData
import Testing
@testable import Kira

@MainActor
struct SpendingSnapshotTests {
    private let calendar = TestSupport.calendar
    private let now = TestSupport.date(2026, 12, 15)

    @Test func totalsThisMonthInHomeCurrencyOnly() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Groceries", in: context)
        TestSupport.addExpense("12.50", category: food, date: TestSupport.date(2026, 12, 2), in: context)
        TestSupport.addExpense("7.50", category: food, date: TestSupport.date(2026, 12, 10), in: context)
        TestSupport.addExpense("99", currency: "USD", date: TestSupport.date(2026, 12, 10), in: context)
        TestSupport.addExpense("40", date: TestSupport.date(2026, 11, 20), in: context)

        let expenses = try context.fetch(FetchDescriptor<Expense>())
        let snapshot = SpendingSnapshotWriter.snapshot(expenses: expenses, reviewCount: 2, now: now, calendar: calendar)

        #expect(snapshot.total == Decimal(20))
        #expect(snapshot.transactionCount == 3)
        #expect(snapshot.monthStart == TestSupport.date(2026, 12, 1, hour: 0))
        #expect(snapshot.reviewCount == 2)
        #expect(snapshot.categories.first?.name == "Groceries")
        #expect(snapshot.categories.first?.total == Decimal(20))
    }

    @Test func keepsOnlyTheLargestCategories() throws {
        let context = try TestSupport.makeContext()
        let categories = try context.fetch(FetchDescriptor<Category>())
        #expect(categories.count > SpendingSnapshotWriter.categoryLimit)
        for (index, category) in categories.enumerated() {
            TestSupport.addExpense("\(index + 1)", category: category, date: TestSupport.date(2026, 12, 3), in: context)
        }
        let snapshot = SpendingSnapshotWriter.snapshot(
            expenses: try context.fetch(FetchDescriptor<Expense>()), reviewCount: 0, now: now, calendar: calendar
        )
        #expect(snapshot.categories.count == SpendingSnapshotWriter.categoryLimit)
        #expect(snapshot.categories.map(\.total) == snapshot.categories.map(\.total).sorted(by: >))
    }

    @Test func changeIsSignedAgainstLastMonthToDate() throws {
        let context = try TestSupport.makeContext()
        TestSupport.addExpense("100", date: TestSupport.date(2026, 11, 5), in: context)
        TestSupport.addExpense("75", date: TestSupport.date(2026, 12, 5), in: context)
        let snapshot = SpendingSnapshotWriter.snapshot(
            expenses: try context.fetch(FetchDescriptor<Expense>()), reviewCount: 0, now: now, calendar: calendar
        )
        #expect(snapshot.changePercent == -25)
    }

    @Test func survivesEncodingWithoutLosingCents() throws {
        let line = SpendingSnapshot.CategoryLine(name: "Food", symbol: "fork.knife", colorHex: "#F2994A", total: Decimal(string: "0.30")!, fraction: 1)
        let snapshot = SpendingSnapshot(
            monthStart: TestSupport.date(2026, 12, 1, hour: 0), total: Decimal(string: "1234.56")!,
            transactionCount: 9, categories: [line], changePercent: 4, reviewCount: 1, updatedAt: now
        )
        let decoded = try JSONDecoder().decode(SpendingSnapshot.self, from: JSONEncoder().encode(snapshot))
        #expect(decoded == snapshot)
        #expect(decoded.total == Decimal(string: "1234.56")!)
        #expect(decoded.categories[0].total == Decimal(string: "0.3")!)
    }

    @Test func resetsWhenTheMonthChanges() {
        let snapshot = SpendingSnapshot(
            monthStart: TestSupport.date(2026, 12, 1, hour: 0), total: 50, transactionCount: 3,
            categories: [], changePercent: nil, reviewCount: 2, updatedAt: now
        )
        #expect(snapshot.current(now: TestSupport.date(2026, 12, 31, hour: 23), calendar: calendar) == snapshot)

        let january = snapshot.current(now: TestSupport.date(2027, 1, 1, hour: 0, minute: 1), calendar: calendar)
        #expect(january.total == 0)
        #expect(january.transactionCount == 0)
        #expect(january.monthStart == TestSupport.date(2027, 1, 1, hour: 0))
        #expect(january.reviewCount == 2) // payments still waiting for review carry over
        #expect(snapshot.nextMonthStart(calendar: calendar) == TestSupport.date(2027, 1, 1, hour: 0))
    }

    @Test func refreshWritesWhatTheWidgetReads() throws {
        let suite = "SpendingSnapshotTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(SpendingSnapshotStore.read(from: defaults) == nil)

        let context = try TestSupport.makeContext()
        TestSupport.addExpense("18.20", date: .now, in: context)
        let written = SpendingSnapshotWriter.refresh(from: context, defaults: defaults, reloadWidgets: false)

        #expect(written.total == Decimal(string: "18.2")!)
        #expect(SpendingSnapshotStore.read(from: defaults) == written)

        SpendingSnapshotStore.clear(in: defaults)
        #expect(SpendingSnapshotStore.read(from: defaults) == nil)
    }
}

@MainActor
struct PaymentSummaryTests {
    private func snapshot(total: String) -> SpendingSnapshot {
        SpendingSnapshot(
            monthStart: .now, total: Decimal(string: total)!, transactionCount: 1,
            categories: [], changePercent: nil, reviewCount: 0, updatedAt: .now
        )
    }

    @Test func describesALoggedPayment() throws {
        let context = try TestSupport.makeContext()
        let result = try CapturePipeline().ingest(
            RawCapture(source: .applePay, merchant: "TOAST BOX", amount: "S$12.50", card: "DBS Visa"), in: context
        )
        let summary = PaymentSummary(result: result, snapshot: snapshot(total: "240.5"))

        #expect(summary.merchant == result.expense.displayMerchant)
        #expect(summary.amount == "$12.50")
        #expect(summary.monthTotal == "$240.50")
        #expect(summary.card == "DBS Visa")
        #expect(summary.needsReview == false)
        #expect(summary.detail == "\(summary.category) · DBS Visa")
    }

    @Test func describesAPaymentThatNeedsReview() throws {
        let context = try TestSupport.makeContext()
        let result = try CapturePipeline().ingest(
            RawCapture(source: .applePay, merchant: nil, amount: nil, card: nil), in: context
        )
        let summary = PaymentSummary(result: result, snapshot: snapshot(total: "0"))

        #expect(summary.needsReview)
        #expect(summary.amount.isEmpty)
        #expect(summary.merchant.isEmpty)
    }

    @Test func roundTripsThroughNotificationUserInfo() throws {
        let summary = PaymentSummary(
            merchant: "Toast Box", amount: "$12.50", category: "Food", symbol: "fork.knife",
            colorHex: "#F2994A", card: nil, monthTotal: "$240.50", needsReview: false
        )
        #expect(PaymentSummary(userInfo: summary.userInfo) == summary)
        #expect(PaymentSummary(userInfo: [:]) == nil)
        #expect(PaymentSummary(userInfo: ["payment": "not json"]) == nil)
    }

    // MARK: - Widget name size

    @Test func everyNameGetsTheSameSize() {
        // Roomy: both short names fit at full size.
        #expect(WidgetNameSize.shared(rows: [("Groceries", "$200"), ("Transport", "$24")], roomBesideAmount: 200) == 13)
        // Tight: the longer name sets the size for both, so neither is bigger than the other.
        let tight = WidgetNameSize.shared(rows: [("Bills & Utilities", "$45.90"), ("Transport", "$1.99")], roomBesideAmount: 130)
        #expect(tight < 13)
        #expect(tight >= WidgetNameSize.smallest)
        // The same names with a roomier amount column only grow.
        #expect(WidgetNameSize.shared(rows: [("Bills & Utilities", "$45.90"), ("Transport", "$1.99")], roomBesideAmount: 300) >= tight)
    }

    @Test func aNameThatCanNeverFitStopsAtTheSmallestSize() {
        let size = WidgetNameSize.shared(rows: [("A very long category name indeed", "$1,234.56")], roomBesideAmount: 90)
        #expect(size == WidgetNameSize.smallest)
        #expect(WidgetNameSize.shared(rows: [], roomBesideAmount: 0) == WidgetNameSize.largest)
    }
}
