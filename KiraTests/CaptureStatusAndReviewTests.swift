import Foundation
import SwiftData
import UIKit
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

    @Test func statusComesFromTheNewestAutomaticCaptureOnly() throws {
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

        // A transfer read from a notification counts too: the same shortcut sent it.
        context.insert(Expense(amount: 3, merchant: "Friend", date: now.addingTimeInterval(-60), source: .payNow))
        context.insert(Expense(amount: 4, merchant: "Siri", date: now, source: .siri))
        try context.save()
        let newest = try context.fetch(CaptureStatus.latestCaptureDescriptor)
        #expect(newest.first?.source == .payNow)
    }
}

struct ReviewTests {
    private let pipeline = CapturePipeline()

    private func capture(_ merchant: String?, _ amount: String?, in context: ModelContext) throws -> Expense {
        try pipeline.ingest(RawCapture(source: .applePay, merchant: merchant, amount: amount, card: "DBS"), in: context).expense
    }

    @Test func issuesDescribeWhatIsMissing() throws {
        let context = try TestSupport.makeContext()
        #expect(try capture("TOAST BOX", nil, in: context).reviewIssues == ["Add the amount"])
        #expect(try capture(nil, "12.50", in: context).reviewIssues == ["Add where you paid"])
        #expect(try capture(" ", "0.0", in: context).reviewIssues == ["Add the amount", "Add where you paid"])
        #expect(try capture("TOAST BOX", "-5", in: context).reviewIssues == ["Check the amount"])
        #expect(try capture("TOAST BOX", "12.50", in: context).reviewIssues.isEmpty)
    }

    /// Every entry in Review says in a sentence why it's there, so the raw
    /// capture text can stay folded away.
    @Test func everyEntryInReviewExplainsItself() throws {
        let context = try TestSupport.makeContext()
        #expect(try capture("TOAST BOX", nil, in: context).reviewExplanation == "Apple Pay didn't pass on the amount. You'll find it in Wallet or your bank app.")
        #expect(try capture(nil, "12.50", in: context).reviewExplanation == "Apple Pay didn't say where you paid. Add it, or confirm the payment as it is.")
        #expect(try capture(nil, nil, in: context).reviewExplanation?.contains("the amount or where you paid") == true)
        #expect(try capture("TOAST BOX", "-5", in: context).reviewExplanation?.contains("refund") == true)
        #expect(try capture("TOAST BOX", "12.50", in: context).reviewExplanation == nil)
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
    }

    /// From iOS 27 the guide is the link and two switches; before that, the Wallet
    /// automation by hand. Both end with notifications and a test payment.
    @Test func guideAddsTheShortcutFromItsLinkWhereItCan() {
        let link = SetupStep.sequence(linkAvailable: true)
        #expect(link == [.addShortcut, .openShortcut, .turnOnTriggers, .notifications, .verify])
        #expect(link.allSatisfy { !SetupStep.manualSteps.contains($0) })

        let manual = SetupStep.sequence(linkAvailable: false)
        #expect(manual.first == .newShortcut)
        #expect(manual.suffix(2) == [.notifications, .verify])
        #expect(manual.allSatisfy { !$0.usesLink })

        // Every step is in exactly one of the two paths, or shared.
        let shared: Set<SetupStep> = [.notifications, .verify]
        #expect(Set(SetupStep.linkSteps).union(SetupStep.manualSteps).union(shared) == Set(SetupStep.allCases))
    }

    @Test func linkIsTheSharedKiraAutoTrackShortcut() {
        #expect(SetupStep.autoTrackURL.host == "www.icloud.com")
        #expect(SetupStep.autoTrackURL.path.hasPrefix("/shortcuts/"))
        #expect(SetupStep.addShortcut.title.contains("Kira Auto Track"))
        #expect(SetupStep.addShortcut.detail.contains("Add Shortcut"))
    }

    @Test func turningTheTriggersOnIsTheEmphasisedStep() {
        #expect(SetupStep.allCases.filter(\.isCritical) == [.turnOnTriggers, .runAutomatically])
        for step in SetupStep.allCases where step.isCritical {
            #expect(step.title.contains("Automation"))
        }
        // Shortcuts on some iOS versions labels the switch "Enabled".
        #expect(SetupStep.turnOnTriggers.detail.contains("Enabled"))
        #expect(SetupStep.turnOnTriggers.screenshots.count > 1, "locked until every picture is seen")
    }

    @Test func everyShortcutsStepHasAScreenshotWithTheTapInView() {
        for step in SetupStep.allCases {
            #expect(step.screenshots.isEmpty == !step.happensInShortcuts, "\(step)")
            for shot in step.screenshots {
                let whole = CGRect(x: 0, y: 0, width: 1, height: 1)
                #expect(whole.contains(shot.crop), "\(shot.asset) crop leaves the image")
                #expect(shot.crop.contains(shot.highlight), "\(shot.asset) highlight is cropped out")
                #expect(UIImage(named: shot.asset) != nil, "\(shot.asset) is missing from the asset catalog")
            }
            if step.screenshots.count > 1 {
                #expect(step.screenshots.allSatisfy { $0.caption != nil }, "\(step) needs a caption per picture")
            }
        }
    }

    @Test func everyStepHasAnInstruction() {
        for step in SetupStep.allCases {
            #expect(!step.title.isEmpty)
            #expect(!step.detail.isEmpty)
        }
        #expect(Set(SetupStep.allCases.map(\.title)).count == SetupStep.allCases.count)
    }

    @Test func shortcutsStepsOfferTheShortcutsButton() {
        #expect(SetupStep.notifications.happensInShortcuts == false)
        #expect(SetupStep.verify.happensInShortcuts == false)
        #expect(SetupStep.shortcutsURL.scheme == "shortcuts")
    }

    @Test func manualGuideNamesTheIntentAndItsThreeFields() {
        func shownText(_ step: SetupStep) -> String {
            ([step.title, step.detail] + step.screenshots.compactMap(\.caption)).joined(separator: " ")
        }
        #expect(shownText(.addAction).contains("Log Apple Pay Transaction"))
        for field in ["Merchant", "Amount", "Card"] {
            #expect(shownText(.mapFields).contains(field))
        }
    }
}
