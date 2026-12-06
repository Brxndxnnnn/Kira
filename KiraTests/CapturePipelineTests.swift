import AppIntents
import Foundation
import SwiftData
import Testing
@testable import Kira

struct CapturePipelineTests {
    private let pipeline = CapturePipeline()
    private let noon = TestSupport.date(2026, 3, 15)

    private func wallet(_ merchant: String?, _ amount: String?, _ card: String?, at date: Date? = nil) -> RawCapture {
        RawCapture(source: .applePay, merchant: merchant, amount: amount, card: card, date: date ?? noon)
    }

    private func count<T: PersistentModel>(_ type: T.Type, in context: ModelContext) throws -> Int {
        try context.fetchCount(FetchDescriptor<T>())
    }

    // MARK: Happy path

    @Test func logsACompletePayment() throws {
        let context = try TestSupport.makeContext()
        let result = try pipeline.ingest(wallet("TOAST BOX 0123 SINGAPORE SG", "S$12.50", "DBS Altitude Visa"), in: context)
        let expense = result.expense

        #expect(result.outcome == .logged)
        #expect(result.dialog == "Logged $12.50 at Toast Box")
        #expect(expense.amount == Decimal(string: "12.50"))
        #expect(expense.currencyCode == "SGD")
        #expect(expense.merchant == "Toast Box")
        #expect(expense.rawMerchant == "TOAST BOX 0123 SINGAPORE SG")
        #expect(expense.category?.name == "Food & Drink")
        #expect(expense.card?.name == "DBS Altitude Visa")
        #expect(expense.source == .applePay)
        #expect(expense.status == .confirmed)
        #expect(expense.date == noon)
        #expect(expense.rawInput == #"merchant="TOAST BOX 0123 SINGAPORE SG" | amount="S$12.50" | card="DBS Altitude Visa""#)
        #expect(try count(Expense.self, in: context) == 1)
    }

    @Test func recordsForeignCurrency() throws {
        let context = try TestSupport.makeContext()
        let result = try pipeline.ingest(wallet("APPLE.COM/BILL", "US$19.99", "DBS Altitude Visa"), in: context)
        #expect(result.outcome == .logged)
        #expect(result.expense.currencyCode == "USD")
        #expect(result.dialog == "Logged US$19.99 at Apple.com/bill")
    }

    @Test func unknownMerchantIsLoggedWithoutACategory() throws {
        let context = try TestSupport.makeContext()
        let result = try pipeline.ingest(wallet("ZZ HOLDINGS", "8.00", "Card"), in: context)
        #expect(result.outcome == .logged)
        #expect(result.expense.category == nil)
        #expect(result.expense.status == .confirmed)
    }

    @Test func appliesLearnedRules() throws {
        let context = try TestSupport.makeContext()
        let first = try pipeline.ingest(wallet("ZZ HOLDINGS", "8.00", "Card"), in: context).expense
        ExpenseEditor.setCategory(try TestSupport.category("Health", in: context), for: first, in: context)

        let second = try pipeline.ingest(wallet("ZZ HOLDINGS SINGAPORE SG", "9.00", "Card", at: noon.addingTimeInterval(3600)), in: context)
        #expect(second.expense.category?.name == "Health")
    }

    @Test func seedsCategoriesWhenTheAppHasNeverBeenOpened() throws {
        // A bare store, as on a capture that arrives before first launch.
        let context = ModelContext(try KiraStore.makeContainer(inMemory: true))
        let result = try pipeline.ingest(wallet("TOAST BOX", "5", nil), in: context)
        #expect(result.expense.category?.name == "Food & Drink")
        #expect(try count(Kira.Category.self, in: context) == Seeder.defaultCategories.count)
    }

    // MARK: Never lose a transaction

    @Test(arguments: [
        ("TOAST BOX", nil),
        ("TOAST BOX", ""),
        ("TOAST BOX", "   "),
        ("TOAST BOX", "abc"),
        ("TOAST BOX", "0"),
        ("TOAST BOX", "0.0"),
        ("TOAST BOX", "-5.00"),
        ("TOAST BOX", "12.50 13.75"),
        (nil, "12.50"),
        ("", "12.50"),
        (" ", "12.50"),
        (nil, nil),
        (" ", "0.0"),   // the failure developers have reported from the trigger
    ] as [(String?, String?)])
    func incompleteCapturesAreSavedForReview(_ merchant: String?, _ amount: String?) throws {
        let context = try TestSupport.makeContext()
        let capture = wallet(merchant, amount, "DBS Altitude Visa")
        let result = try pipeline.ingest(capture, in: context)

        #expect(result.outcome == .needsReview)
        #expect(result.expense.status == .needsReview)
        #expect(result.expense.rawInput == capture.rawInput)
        #expect(result.expense.card?.name == "DBS Altitude Visa")
        #expect(result.dialog == "Saved a payment to review in Kira")
        #expect(try count(Expense.self, in: context) == 1)
    }

    @Test func keepsWhatCouldBeRead() throws {
        let context = try TestSupport.makeContext()
        let noAmount = try pipeline.ingest(wallet("TOAST BOX", "??", nil), in: context).expense
        #expect(noAmount.merchant == "Toast Box")
        #expect(noAmount.amount == 0)
        #expect(noAmount.category?.name == "Food & Drink")

        let noMerchant = try pipeline.ingest(wallet(nil, "S$42.80", nil), in: context).expense
        #expect(noMerchant.merchant == "")
        #expect(noMerchant.rawMerchant == nil)
        #expect(noMerchant.amount == Decimal(string: "42.80"))
        #expect(noMerchant.displayMerchant == "Unknown merchant")
    }

    @Test func rawInputDistinguishesMissingFromEmpty() {
        #expect(wallet(nil, "", " ").rawInput == #"merchant=<none> | amount="" | card=" ""#)
    }

    // MARK: Duplicates

    @Test func secondIdenticalCaptureWithinTheWindowIsADuplicate() throws {
        let context = try TestSupport.makeContext()
        let first = try pipeline.ingest(wallet("TOAST BOX", "S$12.50", "DBS"), in: context)
        let second = try pipeline.ingest(wallet("TOAST BOX", "S$12.50", "DBS", at: noon.addingTimeInterval(5)), in: context)

        #expect(second.outcome == .duplicate)
        #expect(second.expense === first.expense)
        #expect(second.dialog == "Already logged $12.50 at Toast Box")
        #expect(try count(Expense.self, in: context) == 1)
    }

    @Test func duplicateMatchingIgnoresFormattingDifferences() throws {
        let context = try TestSupport.makeContext()
        try pipeline.ingest(wallet("TOAST BOX SINGAPORE SG", "S$12.50", "DBS"), in: context)
        let second = try pipeline.ingest(wallet("Toast Box", "SGD 12.5", "dbs", at: noon.addingTimeInterval(-10)), in: context)
        #expect(second.outcome == .duplicate)
    }

    @Test func duplicateWindowHasAnEdge() throws {
        let context = try TestSupport.makeContext()
        try pipeline.ingest(wallet("TOAST BOX", "12.50", "DBS"), in: context)
        let inside = try pipeline.ingest(wallet("TOAST BOX", "12.50", "DBS", at: noon.addingTimeInterval(60)), in: context)
        let outside = try pipeline.ingest(wallet("TOAST BOX", "12.50", "DBS", at: noon.addingTimeInterval(121)), in: context)
        #expect(inside.outcome == .duplicate)
        #expect(outside.outcome == .logged)
        #expect(try count(Expense.self, in: context) == 2)
    }

    @Test(arguments: [
        ("TOAST BOX", "12.51", "DBS"),      // different amount
        ("YA KUN", "12.50", "DBS"),         // different merchant
        ("TOAST BOX", "12.50", "OCBC"),     // different card
        ("TOAST BOX", "US$12.50", "DBS"),   // different currency
        ("TOAST BOX", "12.50", nil),        // no card
    ] as [(String, String, String?)])
    func differentPaymentsAreNotDuplicates(_ merchant: String, _ amount: String, _ card: String?) throws {
        let context = try TestSupport.makeContext()
        try pipeline.ingest(wallet("TOAST BOX", "12.50", "DBS"), in: context)
        let second = try pipeline.ingest(wallet(merchant, amount, card, at: noon.addingTimeInterval(5)), in: context)
        #expect(second.outcome == .logged)
        #expect(try count(Expense.self, in: context) == 2)
    }

    /// Two unreadable captures may be two different payments, so both are kept.
    @Test func unreadableCapturesAreNeverTreatedAsDuplicates() throws {
        let context = try TestSupport.makeContext()
        try pipeline.ingest(wallet(" ", "0.0", "DBS"), in: context)
        let second = try pipeline.ingest(wallet(" ", "0.0", "DBS", at: noon.addingTimeInterval(2)), in: context)
        #expect(second.outcome == .needsReview)
        #expect(try count(Expense.self, in: context) == 2)
    }

    @Test func aManualEntryDoesNotSwallowACapture() throws {
        let context = try TestSupport.makeContext()
        context.insert(Expense(amount: Decimal(string: "12.50")!, merchant: "Toast Box", date: noon, source: .manual))
        try context.save()
        let result = try pipeline.ingest(wallet("TOAST BOX", "12.50", nil), in: context)
        #expect(result.outcome == .logged)
    }

    // MARK: Cards

    @Test func createsACardTheFirstTimeANameAppears() throws {
        let context = try TestSupport.makeContext()
        let later = noon.addingTimeInterval(7200)
        try pipeline.ingest(wallet("A", "1", "DBS Altitude Visa"), in: context)
        try pipeline.ingest(wallet("B", "2", "dbs altitude visa ", at: later), in: context)
        try pipeline.ingest(wallet("C", "3", "OCBC 365", at: later), in: context)

        let cards = try context.fetch(FetchDescriptor<Card>(sortBy: [SortDescriptor(\.name)]))
        #expect(cards.map(\.name) == ["DBS Altitude Visa", "OCBC 365"])
        #expect(cards[0].lastUsedAt == later)
        #expect(cards[0].expenses.count == 2)
        #expect(cards[0].colorHex != cards[1].colorHex)
    }

    @Test func blankCardMeansNoCard() throws {
        let context = try TestSupport.makeContext()
        #expect(try pipeline.ingest(wallet("A", "1", "  "), in: context).expense.card == nil)
        #expect(try pipeline.ingest(wallet("B", "2", nil), in: context).expense.card == nil)
        #expect(try count(Card.self, in: context) == 0)
    }

    @Test func anOlderCaptureDoesNotMoveLastUsedBackwards() throws {
        let context = try TestSupport.makeContext()
        try pipeline.ingest(wallet("A", "1", "DBS"), in: context)
        try pipeline.ingest(wallet("B", "2", "DBS", at: noon.addingTimeInterval(-86_400)), in: context)
        #expect(try context.fetch(FetchDescriptor<Card>()).first?.lastUsedAt == noon)
    }

    // MARK: Structured sources (AddExpense)

    @Test func structuredCaptureUsesPresetValues() throws {
        let context = try TestSupport.makeContext()
        var capture = RawCapture(source: .siri, merchant: "kopi stall", date: noon)
        capture.presetAmount = Decimal(string: "1.80")
        capture.presetCurrencyCode = "SGD"
        capture.presetCategoryName = "Groceries"
        let result = try pipeline.ingest(capture, in: context)

        #expect(result.outcome == .logged)
        #expect(result.expense.amount == Decimal(string: "1.80"))
        #expect(result.expense.merchant == "Kopi Stall")
        #expect(result.expense.category?.name == "Groceries", "an explicit category beats auto-categorisation")
        #expect(result.expense.source == .siri)
        #expect(result.expense.card == nil)
        #expect(result.dialog == "Logged $1.80 at Kopi Stall")
    }

    @Test func structuredCaptureAutoCategorisesWhenNoCategoryGiven() throws {
        let context = try TestSupport.makeContext()
        var capture = RawCapture(source: .siri, merchant: "Grab", date: noon)
        capture.presetAmount = 14
        #expect(try pipeline.ingest(capture, in: context).expense.category?.name == "Transport")
    }

    // MARK: Coordinator and journal

    private func temporaryJournal() -> CaptureJournal {
        CaptureJournal(fileURL: FileManager.default.temporaryDirectory.appending(path: "kira-journal-\(UUID().uuidString).jsonl"))
    }

    @Test func coordinatorReturnsTheDialog() async throws {
        let context = try TestSupport.makeContext()
        let journal = temporaryJournal()
        let dialog = await CaptureCoordinator.handle(wallet("TOAST BOX", "S$12.50", "DBS"), in: context, journal: journal, notify: false)
        #expect(dialog == "Logged $12.50 at Toast Box")
        #expect(journal.pending().isEmpty)
    }

    /// As a LiveActivityIntent, Shortcuts needs a Live Activity session before calling
    /// Kira and silently drops locked-phone payments when the system refuses one.
    @Test func applePayActionIsNotALiveActivityIntent() {
        #expect(!(LogWalletTransaction() is any LiveActivityIntent))
        #expect(!(LogPaymentNotification() is any LiveActivityIntent))
    }

    @Test func journalRoundTripsAndDrains() throws {
        let journal = temporaryJournal()
        defer { try? FileManager.default.removeItem(at: journal.fileURL) }
        #expect(journal.pending().isEmpty)

        let first = wallet("TOAST BOX", "S$12.50", "DBS")
        let second = wallet(nil, "line\nbreak \"quoted\"", nil, at: noon.addingTimeInterval(300))
        #expect(journal.append(first))
        #expect(journal.append(second))
        #expect(journal.pending() == [first, second])

        let context = try TestSupport.makeContext()
        #expect(journal.drain(into: context) == 2)
        #expect(journal.pending().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: journal.fileURL.path))

        let saved = try context.fetch(FetchDescriptor<Expense>(sortBy: [SortDescriptor(\.date)]))
        #expect(saved.map(\.status) == [.confirmed, .needsReview])
        #expect(saved[0].date == noon, "a replayed capture keeps the time it was captured")
        #expect(journal.drain(into: context) == 0)
    }

    // MARK: Notification text

    @Test func notificationMessages() throws {
        let context = try TestSupport.makeContext()
        let logged = try pipeline.ingest(wallet("TOAST BOX", "S$12.50", "DBS Altitude Visa"), in: context)
        #expect(CaptureNotifier.message(for: logged)
            == .init(title: "Toast Box", body: "$12.50 · Food & Drink · DBS Altitude Visa"))

        let duplicate = try pipeline.ingest(wallet("TOAST BOX", "S$12.50", "DBS Altitude Visa"), in: context)
        #expect(CaptureNotifier.message(for: duplicate) == nil)

        let review = try pipeline.ingest(wallet(nil, "S$42.80", nil), in: context)
        let message = try #require(CaptureNotifier.message(for: review))
        #expect(message.title == "Payment needs review")
        #expect(message.body.contains("$42.80"))

        let blank = try pipeline.ingest(wallet(nil, nil, nil), in: context)
        #expect(CaptureNotifier.message(for: blank)?.body.contains("()") == false)
    }

    @Test func notificationSettingDefaultsToOnAndPersists() {
        let original = AppSettings.defaults.object(forKey: "confirmationNotificationsEnabled")
        defer { AppSettings.defaults.set(original, forKey: "confirmationNotificationsEnabled") }

        AppSettings.defaults.removeObject(forKey: "confirmationNotificationsEnabled")
        #expect(AppSettings.confirmationNotificationsEnabled)
        AppSettings.confirmationNotificationsEnabled = false
        #expect(AppSettings.confirmationNotificationsEnabled == false)
    }

    // MARK: Speed

    /// The intent must finish well under a second. This times the whole pipeline
    /// against a store that already holds a few thousand expenses.
    @Test func ingestIsFastWithALargeStore() throws {
        let context = try TestSupport.makeContext()
        for index in 0..<3000 {
            context.insert(Expense(
                amount: Decimal(index % 90 + 1), merchant: "Shop \(index % 40)",
                date: noon.addingTimeInterval(-Double(index) * 3600), source: .applePay
            ))
        }
        try context.save()

        let clock = ContinuousClock()
        let elapsed = try clock.measure {
            try pipeline.ingest(wallet("TOAST BOX 0123 SINGAPORE SG", "S$12.50", "DBS Altitude Visa"), in: context)
        }
        #expect(elapsed < .milliseconds(250), "ingest took \(elapsed)")
    }
}
