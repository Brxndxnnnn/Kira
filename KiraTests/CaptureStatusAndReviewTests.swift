import Foundation
import SwiftData
import Testing
@testable import Kira

struct CaptureStatusTests {
    private let now = TestSupport.date(2026, 3, 15)
    private let calendar = TestSupport.calendar

    private func text(secondsAgo: TimeInterval) -> String {
        CaptureStatus(lastCapture: now.addingTimeInterval(-secondsAgo)).text(now: now, calendar: calendar)
    }

    @Test func notSetUpWithoutACapture() {
        let status = CaptureStatus(lastCapture: nil)
        #expect(status == .notSetUp)
        #expect(status.isSetUp == false)
        #expect(status.text(now: now) == "Not set up yet")
    }

    @Test(arguments: [
        (0.0, "Last captured just now"),
        (59, "Last captured just now"),
        (60, "Last captured 1m ago"),
        (59 * 60 + 59, "Last captured 59m ago"),
        (3600, "Last captured 1h ago"),
        (2 * 3600 + 1800, "Last captured 2h ago"),
        (23 * 3600 + 3599, "Last captured 23h ago"),
        (86_400, "Last captured 1d ago"),
        (6 * 86_400 + 80_000, "Last captured 6d ago"),
        (7 * 86_400, "Last captured 8 Mar"),
        (40 * 86_400, "Last captured 3 Feb"),
    ] as [(Double, String)])
    func relativeText(_ secondsAgo: Double, _ expected: String) {
        #expect(text(secondsAgo: secondsAgo) == expected)
    }

    @Test func olderYearsShowTheYear() {
        #expect(text(secondsAgo: 400 * 86_400).contains("2025"))
    }

    /// A clock that moved backwards must not produce negative times.
    @Test func futureCaptureReadsAsJustNow() {
        #expect(text(secondsAgo: -500) == "Last captured just now")
    }

    @Test func statusComesFromTheNewestApplePayCaptureOnly() throws {
        let context = try TestSupport.makeContext()
        #expect(try context.fetch(CaptureStatus.latestCaptureDescriptor).isEmpty)

        // Manual entries do not mean capture is working.
        context.insert(Expense(amount: 5, merchant: "Cash", date: now, source: .manual))
        try context.save()
        #expect(try context.fetch(CaptureStatus.latestCaptureDescriptor).isEmpty)

        let pipeline = CapturePipeline()
        try pipeline.ingest(RawCapture(source: .applePay, merchant: "A", amount: "1", date: now.addingTimeInterval(-7200)), in: context)
        try pipeline.ingest(RawCapture(source: .applePay, merchant: "B", amount: "2", date: now.addingTimeInterval(-600)), in: context)

        let latest = try context.fetch(CaptureStatus.latestCaptureDescriptor)
        #expect(latest.count == 1)
        #expect(CaptureStatus(lastCapture: latest.first?.date).text(now: now) == "Last captured 10m ago")
    }
}

struct ReviewTests {
    private let pipeline = CapturePipeline()

    private func capture(_ merchant: String?, _ amount: String?, in context: ModelContext) throws -> Expense {
        try pipeline.ingest(RawCapture(source: .applePay, merchant: merchant, amount: amount, card: "DBS"), in: context).expense
    }

    @Test func issuesDescribeWhatIsMissing() throws {
        let context = try TestSupport.makeContext()
        #expect(try capture("TOAST BOX", nil, in: context).reviewIssues == ["Amount missing"])
        #expect(try capture(nil, "12.50", in: context).reviewIssues == ["Merchant missing"])
        #expect(try capture(" ", "0.0", in: context).reviewIssues == ["Amount missing", "Merchant missing"])
        #expect(try capture("TOAST BOX", "-5", in: context).reviewIssues == ["Negative amount"])
        #expect(try capture("TOAST BOX", "12.50", in: context).reviewIssues.isEmpty)
    }

    @Test func onlyEntriesWithAnAmountCanBeConfirmedAsIs() throws {
        let context = try TestSupport.makeContext()
        #expect(try capture(nil, "12.50", in: context).canConfirmAsIs)
        #expect(try capture("TOAST BOX", nil, in: context).canConfirmAsIs == false)
        #expect(try capture("TOAST BOX", "-5", in: context).canConfirmAsIs == false)
    }

    @Test func confirmingClearsTheReviewQueue() throws {
        let context = try TestSupport.makeContext()
        let expense = try capture(nil, "12.50", in: context)
        let pending = FetchDescriptor<Expense>(predicate: #Predicate { $0.statusRaw == "needsReview" })
        #expect(try context.fetchCount(pending) == 1)

        ExpenseEditor.confirm(expense, in: context)
        #expect(expense.status == .confirmed)
        #expect(expense.reviewIssues.isEmpty)
        #expect(try context.fetchCount(pending) == 0)
        #expect(expense.rawInput != nil, "the raw input is kept after confirming")
    }

    @Test func fixingInTheEditorConfirms() throws {
        let context = try TestSupport.makeContext()
        let expense = try capture("TOAST BOX", nil, in: context)
        let editor = ExpenseEditorViewModel(editing: expense)
        #expect(editor.canSave == false)
        editor.entry.append(digit: 8)
        editor.save(in: context)
        #expect(expense.amount == 8)
        #expect(expense.status == .confirmed)
    }
}

struct SetupStepTests {
    @Test func stepsAreContiguousAndEndWithVerify() {
        #expect(SetupStep.allCases.map(\.rawValue) == Array(0..<SetupStep.allCases.count))
        #expect(SetupStep.allCases.last == .verify)
        #expect(SetupStep.openShortcuts.previous == nil)
        #expect(SetupStep.verify.next == nil)
        #expect(SetupStep.openShortcuts.next == .newAutomation)
    }

    @Test func runImmediatelyIsTheEmphasisedStep() {
        #expect(SetupStep.allCases.filter(\.isCritical) == [.runImmediately])
        #expect(SetupStep.runImmediately.title.contains("Run Immediately"))
        #expect(SetupStep.runImmediately.rawValue < SetupStep.addAction.rawValue)
    }

    @Test func everyStepHasAnInstruction() {
        for step in SetupStep.allCases {
            #expect(!step.title.isEmpty)
            #expect(!step.detail.isEmpty)
        }
        #expect(Set(SetupStep.allCases.map(\.title)).count == SetupStep.allCases.count)
    }

    @Test func shortcutsStepsOfferTheShortcutsButton() {
        #expect(SetupStep.allCases.filter(\.happensInShortcuts).last == .mapFields)
        #expect(SetupStep.notifications.happensInShortcuts == false)
        #expect(SetupStep.shortcutsURL.scheme == "shortcuts")
    }

    @Test func guideNamesTheIntentAndItsThreeFields() {
        #expect(SetupStep.addAction.detail.contains("Log Apple Pay Transaction"))
        for field in ["Merchant", "Amount", "Card"] {
            #expect(SetupStep.mapFields.detail.contains(field))
        }
    }
}
