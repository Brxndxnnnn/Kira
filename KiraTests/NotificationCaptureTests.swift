import Foundation
import SwiftData
import Testing
@testable import Kira

/// Notification wording copied from real DBS digibank, PayLah! and Gmail
/// notifications (December 2026), with names, account and mobile numbers replaced.
enum NotificationSamples {
    static let now = TestSupport.date(2026, 12, 6, hour: 17, minute: 0)

    static let payNowSent = PaymentNotification(
        app: "DBS digibank", title: "DBS digibank", subtitle: nil,
        body: "Fr DBS: Successful PayNow: S$12.50 from A/C ending 1234 to TAN AH KOW (MOBILE ending 5678), 06 Dec 16:57 SGT. If unauthorised, call DBS hotline."
    )
    static let payNowReceived = PaymentNotification(
        app: "DBS digibank", title: "DBS digibank", subtitle: nil,
        body: "You received SGD 15.00 from TAN, AH KOW to your A/C ending 1234 on 06 Dec 16:57 SGT. Didn't expect this? If it's a joint A/C, it may be for your joint A/C holder. Otherwise, contact DBS hotline."
    )
    static let payLahReceived = PaymentNotification(
        app: "DBS PayLah!", title: "DBS PayLah!", subtitle: nil, body: "tan ah kow has sent you S$1.00."
    )
    static let payLahSentEmail = PaymentNotification(
        app: "Gmail", title: "PayLah! Alerts", subtitle: "Transaction Alerts",
        body: "Transaction Alerts Problems viewing this email? Select \"always display images\". Transaction Ref: TF000000000000000000 Dear Sir / Madam, We refer to your PayLah! Transfer dated 06 Dec. We are"
    )
    /// Paying a shop by scanning its PayLah! QR code (December 2026).
    static let payLahScanAndPayEmail = PaymentNotification(
        app: "Gmail", title: "PayLah! Alerts", subtitle: "Transaction Alerts",
        body: "Transaction Alerts Problems viewing this email? Select \"always display images\". Transaction Ref: IPS00000000000000000 Dear Sir / Madam, We refer to your PayLah! Scan & Pay Transfer dated 07 Dec. We are"
    )
    /// Paying a shop's NETS QR code from digibank (December 2026).
    static let netsScanAndPay = PaymentNotification(
        app: "DBS digibank", title: "DBS digibank", subtitle: nil,
        body: "Your NETS Scan & Pay transaction of S$8.80 from A/C ending 1234 to KOPI CORNER on 06 Dec 12:49 SGT was successful. If unauthorised, call +65 63272265."
    )
    static let payNowSentEmail = PaymentNotification(
        app: "Gmail", title: "ibanking.alert@dbs.com", subtitle: "iBanking Alerts",
        body: "Dear Customer, We refer to your PAYNOW dated 06 Dec. We are pleased to confirm that the transaction was completed. Date & Time: 06 Dec 16:57 (SGT) Amount: SGD1."
    )
    static let payNowReceivedEmail = PaymentNotification(
        app: "Gmail", title: "ibanking.alert@dbs.com", subtitle: "digibank Alerts - You've received a transfer",
        body: "digibank Alerts - You've received a transfer Problems viewing this email? Select \"always display images\" Transaction Ref:"
    )
}

struct NotificationReaderTests {
    private let now = NotificationSamples.now

    private func payment(_ reading: NotificationReading) throws -> NotificationPayment {
        switch reading {
        case .spent(let payment), .received(let payment): payment
        default: throw ReadingError.notAPayment(reading)
        }
    }

    private enum ReadingError: Error { case notAPayment(NotificationReading) }

    @Test func payNowSentFromDigibank() throws {
        let reading = NotificationReader.read(NotificationSamples.payNowSent, now: now)
        guard case .spent = reading else { Issue.record("expected money spent, got \(reading)"); return }
        let payment = try payment(reading)
        #expect(payment.amount == Decimal(string: "12.50"))
        #expect(payment.currencyCode == "SGD")
        #expect(payment.counterparty == "Tan Ah Kow")
        #expect(payment.account == "DBS A/C 1234")
        #expect(payment.service == "PayNow")
        #expect(payment.date == TestSupport.date(2026, 12, 6, hour: 16, minute: 57))
    }

    @Test func payNowReceivedFromDigibankKeepsTheCommaInTheName() throws {
        let reading = NotificationReader.read(NotificationSamples.payNowReceived, now: now)
        guard case .received = reading else { Issue.record("expected money received, got \(reading)"); return }
        let payment = try payment(reading)
        #expect(payment.amount == 15)
        #expect(payment.counterparty == "Tan, Ah Kow")
        #expect(payment.account == "DBS A/C 1234")
        #expect(payment.date == TestSupport.date(2026, 12, 6, hour: 16, minute: 57))
    }

    @Test func payeeNameWithACommaBeforeTheProxy() throws {
        var notification = NotificationSamples.payNowSent
        notification.body = "Fr DBS: Successful PayNow: S$1,234.00 from A/C ending 1234 to TAN, AH KOW (MOBILE ending 5678), 06 Dec 16:57 SGT."
        let payment = try payment(NotificationReader.read(notification, now: now))
        #expect(payment.amount == 1234)
        #expect(payment.counterparty == "Tan, Ah Kow")
    }

    @Test func payLahReceived() throws {
        let reading = NotificationReader.read(NotificationSamples.payLahReceived, now: now)
        guard case .received = reading else { Issue.record("expected money received, got \(reading)"); return }
        let payment = try payment(reading)
        #expect(payment.amount == 1)
        #expect(payment.counterparty == "Tan Ah Kow")
        #expect(payment.service == "PayLah!")
        #expect(payment.date == nil, "PayLah! gives no time; the arrival time is used")
    }

    @Test func payLahSentEmailCutOffBeforeTheAmountIsATransferToComplete() {
        #expect(NotificationReader.read(NotificationSamples.payLahSentEmail, now: now)
            == .transferWithoutAmount(service: "PayLah!", account: "PayLah!"))
    }

    /// If a mail app ever shows more of the email, a complete amount is used.
    @Test func payLahSentEmailWithTheWholeAmountIsLogged() throws {
        var notification = NotificationSamples.payLahSentEmail
        notification.body = "Dear Sir / Madam, We refer to your PayLah! Transfer dated 06 Dec. We are pleased to confirm that the transaction was completed. Date & Time: 06 Dec 16:56 (SGT) Amount: SGD1.00 From: PayLah! Wallet (Mobile ending 0000) To: tan ah kow (Mobile ending 5678) To view"
        let payment = try payment(NotificationReader.read(notification, now: now))
        #expect(payment.amount == 1)
        #expect(payment.counterparty == "Tan Ah Kow")
        #expect(payment.date == TestSupport.date(2026, 12, 6, hour: 16, minute: 56))
    }

    @Test func netsScanAndPayFromDigibankIsMoneySpentAtTheShop() throws {
        let reading = NotificationReader.read(NotificationSamples.netsScanAndPay, now: now)
        guard case .spent = reading else { Issue.record("expected money spent, got \(reading)"); return }
        let payment = try payment(reading)
        #expect(payment.amount == Decimal(string: "8.80"))
        #expect(payment.currencyCode == "SGD")
        #expect(payment.counterparty == "KOPI CORNER", "left for the merchant cleaner, not made a person's name")
        #expect(payment.account == "DBS A/C 1234")
        #expect(payment.service == "NETS")
        #expect(payment.date == TestSupport.date(2026, 12, 6, hour: 12, minute: 49))
    }

    /// The same sentence quoted in an email isn't logged a second time.
    @Test func netsScanAndPayIsOnlyReadFromTheApp() {
        var notification = NotificationSamples.netsScanAndPay
        notification.app = "Gmail"
        #expect(NotificationReader.read(notification, now: now) == .ignored)
    }

    /// Paying a shop by QR code is a "Scan & Pay Transfer", not a "Transfer".
    @Test func payLahScanAndPayCutOffBeforeTheAmountIsATransferToComplete() {
        #expect(NotificationReader.read(NotificationSamples.payLahScanAndPayEmail, now: now)
            == .transferWithoutAmount(service: "PayLah!", account: "PayLah!"))
    }

    /// The whole email, as PayLah! sends it: the payee is a shop, with no mobile number.
    @Test func payLahScanAndPayWithTheWholeEmailIsLoggedToTheShop() throws {
        var notification = NotificationSamples.payLahScanAndPayEmail
        notification.body = """
            Transaction Ref: IPS00000000000000000

            Dear Sir / Madam,
            We refer to your PayLah! Scan & Pay Transfer dated 07 Dec. We are pleased to confirm that the transaction was completed.

            Date & Time:    07 Dec 14:16 (SGT)
            Amount:    SGD3.70
            From:    PayLah! Wallet (Mobile ending 0000)
            To:    KOPI CORNER PTE LTD

            To view your transactions, login to your PayLah! Wallet and select "History" at the bottom bar of the Home page.
            """
        let payment = try payment(NotificationReader.read(notification, now: TestSupport.date(2026, 12, 7, hour: 15, minute: 0)))
        #expect(payment.amount == Decimal(string: "3.70"))
        #expect(payment.counterparty == "Kopi Corner Pte Ltd")
        #expect(payment.service == "PayLah!")
        #expect(payment.date == TestSupport.date(2026, 12, 7, hour: 14, minute: 16))
    }

    /// The same email squeezed onto one line, as a notification shows it.
    @Test func aShopPayeeEndsAtTheNextSentence() throws {
        var notification = NotificationSamples.payLahScanAndPayEmail
        notification.body = "We refer to your PayLah! Scan & Pay Transfer dated 07 Dec. Date & Time: 07 Dec 14:16 (SGT) Amount: SGD3.70 From: PayLah! Wallet (Mobile ending 0000) To: KOPI CORNER PTE LTD To view your transactions"
        let payment = try payment(NotificationReader.read(notification, now: TestSupport.date(2026, 12, 7, hour: 15, minute: 0)))
        #expect(payment.counterparty == "Kopi Corner Pte Ltd")
    }

    /// "SGD1." is "SGD1.00" cut in half; it could as well be "SGD1.50". Never trust it.
    @Test func amountsCutOffMidNumberAreNeverUsed() {
        var notification = NotificationSamples.payLahSentEmail
        notification.body = "We refer to your PayLah! Transfer dated 06 Dec. Date & Time: 06 Dec 16:56 (SGT) Amount: SGD1."
        #expect(NotificationReader.read(notification, now: now) == .transferWithoutAmount(service: "PayLah!", account: "PayLah!"))
    }

    @Test func dbsEmailsTheDigibankAppAlreadyCoversAreIgnored() {
        #expect(NotificationReader.read(NotificationSamples.payNowSentEmail, now: now) == .ignored)
        #expect(NotificationReader.read(NotificationSamples.payNowReceivedEmail, now: now) == .ignored)
    }

    @Test func notificationsThatArentPaymentsAreIgnored() {
        let samples = [
            PaymentNotification(app: "Gmail", title: "Sam", subtitle: "Lunch?", body: "Are we still on for 12.30?"),
            PaymentNotification(app: "DBS digibank", title: "DBS digibank", subtitle: nil, body: "Your OTP is 123456. Do not share it with anyone."),
            PaymentNotification(app: "Gmail", title: "Shop", subtitle: "Sale", body: "Get S$20 off your next order"),
            PaymentNotification(app: nil, title: nil, subtitle: nil, body: nil),
        ]
        for sample in samples {
            #expect(NotificationReader.read(sample, now: now) == .ignored, "\(sample.text)")
        }
    }

    @Test func walletNotificationsAreAlwaysPayments() {
        let reading = NotificationReader.read(
            PaymentNotification(app: "Wallet", title: "DBS Altitude Visa", subtitle: "TOAST BOX", body: "S$5.80"), now: now
        )
        #expect(reading == .cardPayment(merchant: "TOAST BOX", amount: "S$5.80", card: "DBS Altitude Visa"))

        let sentence = NotificationReader.read(
            PaymentNotification(app: "Wallet", title: "DBS Altitude Visa", subtitle: nil, body: "S$5.80 at Toast Box"), now: now
        )
        #expect(sentence == .cardPayment(merchant: "Toast Box", amount: "S$5.80", card: "DBS Altitude Visa"))

        // Unknown wording still reaches Review rather than being dropped.
        let unknown = NotificationReader.read(PaymentNotification(app: "Wallet", title: "Wallet", subtitle: nil, body: "Something new"), now: now)
        #expect(unknown == .cardPayment(merchant: "Wallet", amount: "Something new", card: nil))
    }

    @Test func walletIsRecognisedWithoutTheAppField() {
        let reading = NotificationReader.read(PaymentNotification(app: nil, title: "DBS Altitude Visa", subtitle: "TOAST BOX", body: "S$5.80"), now: now)
        #expect(reading == .cardPayment(merchant: "TOAST BOX", amount: "S$5.80", card: "DBS Altitude Visa"))
    }

    @Test func bankDatesWithoutAYear() {
        let newYear = TestSupport.date(2027, 1, 1, hour: 0, minute: 5)
        #expect(NotificationReader.bankDate("31 Dec 23:58", now: newYear) == TestSupport.date(2026, 12, 31, hour: 23, minute: 58))
        #expect(NotificationReader.bankDate("06 Dec 2026 16:57", now: now) == TestSupport.date(2026, 12, 6, hour: 16, minute: 57))
        #expect(NotificationReader.bankDate("06 Jan 16:57", now: now) == nil, "a month away means a stale or replayed notification")
    }

    @Test(arguments: [
        ("TAN AH KOW", "Tan Ah Kow"), ("tan ah kow", "Tan Ah Kow"), ("TAN, AH-KOW", "Tan, Ah-Kow"),
        ("Tan Ah Kow", "Tan Ah Kow"), ("NG  WEI ", "Ng Wei"),
    ])
    func personNames(_ raw: String, _ expected: String) {
        #expect(NotificationReader.personName(raw) == expected)
    }
}

@MainActor
struct NotificationPipelineTests {
    private let now = NotificationSamples.now

    private func ingest(_ notification: PaymentNotification, in context: ModelContext) throws -> CaptureResult? {
        let reading = NotificationReader.read(notification, now: now)
        guard let capture = RawCapture(reading, from: notification, receivedAt: now) else { return nil }
        return try CapturePipeline().ingest(capture, in: context)
    }

    /// A NETS payment is to a shop: it's categorised from the name like a card
    /// payment, rather than asking what it was for like a transfer.
    @Test func netsScanAndPayIsAShopPaymentCategorisedByName() throws {
        let context = try TestSupport.makeContext()
        let result = try #require(try ingest(NotificationSamples.netsScanAndPay, in: context))
        #expect(result.outcome == .logged)
        let expense = result.expense
        #expect(expense.status == .confirmed)
        #expect(expense.kind == .spent)
        #expect(expense.amount == Decimal(string: "8.80"))
        #expect(expense.merchant == "Kopi Corner")
        #expect(expense.card?.name == "DBS A/C 1234")
        #expect(expense.source == .netsQR)
        #expect(expense.source.isTransfer == false)
        #expect(expense.needsCategory == false)
        #expect(expense.category?.name == "Food & Drink")
        #expect(expense.date == TestSupport.date(2026, 12, 6, hour: 12, minute: 49))

        // The shortcut can run twice for one notification.
        let again = try #require(try ingest(NotificationSamples.netsScanAndPay, in: context))
        #expect(again.outcome == .duplicate)
    }

    @Test func payNowSentIsAConfirmedExpense() throws {
        let context = try TestSupport.makeContext()
        let result = try #require(try ingest(NotificationSamples.payNowSent, in: context))
        #expect(result.outcome == .logged)
        let expense = result.expense
        #expect(expense.kind == .spent)
        #expect(expense.amount == Decimal(string: "12.50"))
        #expect(expense.merchant == "Tan Ah Kow")
        #expect(expense.card?.name == "DBS A/C 1234")
        #expect(expense.source == .payNow)
        #expect(expense.date == TestSupport.date(2026, 12, 6, hour: 16, minute: 57))
        #expect(expense.rawInput?.contains("Successful PayNow") == true, "the notification is kept verbatim")
    }

    @Test func moneyReceivedIsLoggedWithoutACategory() throws {
        let context = try TestSupport.makeContext()
        let result = try #require(try ingest(NotificationSamples.payNowReceived, in: context))
        #expect(result.outcome == .logged)
        #expect(result.expense.isReceived)
        #expect(result.expense.category == nil)
        #expect(result.expense.signedFormattedAmount.hasPrefix("+"))
        #expect(result.dialog.contains("received from Tan, Ah Kow"))
    }

    @Test func payLahSentWithoutAnAmountWaitsInReview() throws {
        let context = try TestSupport.makeContext()
        let result = try #require(try ingest(NotificationSamples.payLahSentEmail, in: context))
        #expect(result.outcome == .needsReview)
        #expect(result.expense.merchant == RawCapture.payLahTransferName)
        #expect(result.expense.amount == 0)
        #expect(result.expense.isAwaitingAmount)
        #expect(result.expense.reviewIssues == ["Add the amount"])
        #expect(result.expense.reviewExplanation?.contains("We noticed a PayLah! transfer") == true)
        #expect(result.expense.note.isEmpty)
        #expect(CaptureNotifier.message(for: result)?.title == "You sent money with PayLah!")
    }

    /// When the amount is asked for, the payment is described by when it was made,
    /// so it can be found in PayLah!'s History.
    @Test func aTransferWaitingForItsAmountSaysWhenItWasMade() throws {
        let context = try TestSupport.makeContext()
        let expense = try #require(try ingest(NotificationSamples.payLahSentEmail, in: context)).expense
        expense.date = TestSupport.date(2026, 12, 7, hour: 14, minute: 16)
        // In Singapore time, like the date above, whatever the machine's time zone.
        let prompt = expense.awaitingAmountPrompt(in: TestSupport.calendar.timeZone)
        #expect(prompt.hasPrefix("PayLah! payment, 7 Dec at "))
        #expect(prompt.contains("2:16"))
        #expect(PayLahLink.appStore.host == "apps.apple.com")
    }

    @Test func transfersOutAskWhatTheyWereFor() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        // Even a payee Kira has a rule for is asked about: a person isn't one kind of spending.
        context.insert(MerchantRule(pattern: MerchantRule.normalize("Tan Ah Kow"), category: food))
        let expense = try #require(try ingest(NotificationSamples.payNowSent, in: context)).expense
        #expect(expense.needsCategory)
        #expect(expense.category == nil)
        #expect(CaptureNotifier.message(for: CaptureResult(expense: expense, outcome: .logged))?.body.contains("What was it for?") == true)

        let rulesBefore = try context.fetchCount(FetchDescriptor<MerchantRule>())
        ExpenseEditor.setCategory(food, for: expense, in: context)
        #expect(!expense.needsCategory)
        #expect(try context.fetchCount(FetchDescriptor<MerchantRule>()) == rulesBefore, "choosing a category for a transfer teaches no rule")
    }

    /// Once the amount is added, the transfer asks what it was for, like any other.
    @Test func payLahTransferAsksForACategoryAfterTheAmountIsAdded() throws {
        let context = try TestSupport.makeContext()
        let expense = try #require(try ingest(NotificationSamples.payLahSentEmail, in: context)).expense
        #expect(expense.needsCategory)
        let editor = ExpenseEditorViewModel(editing: expense)
        editor.entry.append(digit: 8)
        editor.save(in: context)
        #expect(expense.amount == 8)
        #expect(!expense.needsReview)
        #expect(!expense.isAwaitingAmount)
        #expect(expense.needsCategory, "no category was picked in the editor")
    }

    @Test func leavingATransferUncategorisedStopsTheQuestion() throws {
        let context = try TestSupport.makeContext()
        let expense = try #require(try ingest(NotificationSamples.payNowSent, in: context)).expense
        ExpenseEditor.dismissCategoryQuestion(for: expense, in: context)
        #expect(!expense.needsCategory)
        #expect(expense.category == nil)
    }

    @Test func moneyReceivedAndCardPaymentsDontAsk() throws {
        let context = try TestSupport.makeContext()
        #expect(try #require(try ingest(NotificationSamples.payNowReceived, in: context)).expense.needsCategory == false)
        let tap = try CapturePipeline().ingest(RawCapture(source: .applePay, merchant: "Toast Box", amount: "5.80", date: now), in: context)
        #expect(!tap.expense.needsCategory)
    }

    @Test func ignoredNotificationsSaveNothing() throws {
        let context = try TestSupport.makeContext()
        #expect(try ingest(NotificationSamples.payNowSentEmail, in: context) == nil)
        #expect(try context.fetchCount(FetchDescriptor<Expense>()) == 0)
    }

    @Test func aTapReportedByBothAutomationsIsLoggedOnce() throws {
        let context = try TestSupport.makeContext()
        let pipeline = CapturePipeline()
        let tap = try pipeline.ingest(
            RawCapture(source: .applePay, merchant: "TOAST BOX 0123 SINGAPORE SG", amount: "5.80", card: "DBS Altitude Visa", date: now), in: context
        )
        #expect(tap.outcome == .logged)

        // Wallet's notification for the same tap, worded differently, a minute later.
        var alert = RawCapture(source: .applePayNotification, merchant: "Toast Box", amount: "S$5.80", card: "DBS Altitude Visa", date: now.addingTimeInterval(60))
        alert.rawText = "app=\"Wallet\""
        #expect(try pipeline.ingest(alert, in: context).outcome == .duplicate)

        // An online checkout has no tap, so its notification is logged.
        let online = RawCapture(source: .applePayNotification, merchant: "Shopee", amount: "S$23.90", card: "DBS Altitude Visa", date: now.addingTimeInterval(120))
        #expect(try pipeline.ingest(online, in: context).outcome == .logged)
        #expect(try context.fetchCount(FetchDescriptor<Expense>()) == 2)
    }

    @Test func moneyReceivedIsNeverCountedAsSpending() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        TestSupport.addExpense("60", merchant: "Hotpot", category: food, date: now.addingTimeInterval(-3600), in: context)
        context.insert(Expense(amount: 15, merchant: "Tan Ah Kow", date: now, source: .payNow, kind: .received))
        try context.save()

        let expenses = try context.fetch(FetchDescriptor<Expense>())
        let summary = HomeSummary(expenses: expenses, now: now, calendar: TestSupport.calendar)
        #expect(summary.total == 60)
        #expect(summary.transactionCount == 1)
        #expect(summary.categories.map(\.total) == [60])
        #expect(summary.recent.count == 2, "money received still shows in the recent list")

        let sections = TransactionsViewModel().sections(from: expenses, calendar: TestSupport.calendar)
        #expect(sections.map(\.total) == [60])

        let rows = expenses.map(CSVExporter.row(for:))
        #expect(Set(rows.map(\.type)) == ["Spent", "Received"])
    }

    @Test func coordinatorSkipsNotificationsThatArentPayments() async {
        let dialog = await CaptureCoordinator.handle(
            PaymentNotification(app: "Gmail", title: "Sam", subtitle: "Lunch?", body: "See you at 12.30"), now: now
        )
        #expect(dialog == CaptureCoordinator.ignoredDialog)
    }

    @Test func journalEntriesFromBeforeMoneyInStillDecode() throws {
        let old = #"{"source":"applePay","merchant":"Toast Box","amount":"5.80","date":0,"note":""}"#
        let capture = try JSONDecoder().decode(RawCapture.self, from: Data(old.utf8))
        #expect(capture.kind == nil)
        #expect(capture.rawText == nil)
    }
}

/// Every way one payment can reach Kira twice, and every way two payments can
/// look like one.
@MainActor
struct DuplicateTests {
    private let now = NotificationSamples.now
    private let pipeline = CapturePipeline()

    private func tap(_ amount: String, at offset: TimeInterval) -> RawCapture {
        RawCapture(source: .applePay, merchant: "KOPI STALL 01", amount: amount, card: "DBS Altitude Visa", date: now.addingTimeInterval(offset))
    }

    private func alert(_ amount: String, at offset: TimeInterval) -> RawCapture {
        RawCapture(source: .applePayNotification, merchant: "Kopi Stall", amount: "S$" + amount, card: "DBS Altitude Visa", date: now.addingTimeInterval(offset))
    }

    private func count(_ context: ModelContext) throws -> Int { try context.fetchCount(FetchDescriptor<Expense>()) }

    @Test func notificationArrivingBeforeTheTriggerIsStillOnePayment() throws {
        let context = try TestSupport.makeContext()
        #expect(try pipeline.ingest(alert("1.80", at: 0), in: context).outcome == .logged)
        #expect(try pipeline.ingest(tap("1.80", at: 30), in: context).outcome == .duplicate)
        #expect(try count(context) == 1)
    }

    /// Two kopis a minute apart are two payments, each reported twice.
    @Test func twoEqualTapsMinutesApartStayTwo() throws {
        let context = try TestSupport.makeContext()
        _ = try pipeline.ingest(tap("1.80", at: 0), in: context)
        _ = try pipeline.ingest(alert("1.80", at: 20), in: context)
        _ = try pipeline.ingest(tap("1.80", at: 120), in: context)
        _ = try pipeline.ingest(alert("1.80", at: 140), in: context)
        #expect(try count(context) == 2)
    }

    /// Both notifications can arrive before either trigger.
    @Test func reportsInterleavedStillPairOneToOne() throws {
        let context = try TestSupport.makeContext()
        _ = try pipeline.ingest(alert("1.80", at: 0), in: context)
        _ = try pipeline.ingest(alert("1.80", at: 90), in: context)
        _ = try pipeline.ingest(tap("1.80", at: 100), in: context)
        _ = try pipeline.ingest(tap("1.80", at: 110), in: context)
        #expect(try count(context) == 2)
    }

    /// The trigger can time out; the notification then stands alone, and the next
    /// equal payment is still counted.
    @Test func aMissedTriggerNeverSwallowsTheNextPayment() throws {
        let context = try TestSupport.makeContext()
        _ = try pipeline.ingest(alert("1.80", at: 0), in: context)   // first kopi: trigger never ran
        _ = try pipeline.ingest(tap("1.80", at: 60), in: context)    // second kopi
        _ = try pipeline.ingest(alert("1.80", at: 70), in: context)  // its notification
        #expect(try count(context) == 2)
    }

    @Test func twoEqualTapsHalfAMinuteApartStayTwo() throws {
        let context = try TestSupport.makeContext()
        _ = try pipeline.ingest(tap("1.80", at: 0), in: context)
        #expect(try pipeline.ingest(tap("1.80", at: 30), in: context).outcome == .logged)
    }

    @Test func reportsFarApartAreSeparatePayments() throws {
        let context = try TestSupport.makeContext()
        _ = try pipeline.ingest(tap("1.80", at: 0), in: context)
        #expect(try pipeline.ingest(alert("1.80", at: 6 * 60), in: context).outcome == .logged)
    }

    @Test func theSameBankNotificationTwiceIsLoggedOnce() throws {
        let context = try TestSupport.makeContext()
        for _ in 0..<2 {
            let reading = NotificationReader.read(NotificationSamples.payNowSent, now: now)
            let capture = try #require(RawCapture(reading, from: NotificationSamples.payNowSent, receivedAt: now))
            _ = try pipeline.ingest(capture, in: context)
        }
        #expect(try count(context) == 1)
    }

    /// Paying a friend $15 and them paying $15 back at once are two entries.
    @Test func moneyOutAndMoneyInOfTheSameAmountAreNeverMerged() throws {
        let context = try TestSupport.makeContext()
        var sent = RawCapture(source: .payNow, merchant: "Tan Ah Kow", card: "DBS A/C 1234", date: now)
        sent.presetAmount = 15
        var received = sent
        received.kind = ExpenseKind.received.rawValue
        _ = try pipeline.ingest(sent, in: context)
        #expect(try pipeline.ingest(received, in: context).outcome == .logged)
        #expect(try count(context) == 2)
    }

    /// The DBS email for a PayNow repeats the digibank notification. Even if a
    /// mail app showed the digibank sentence, it would be ignored.
    @Test func bankWordingInsideAnEmailIsNeverReadAsAnAppNotification() {
        var email = NotificationSamples.payNowSent
        email.app = "Gmail"
        email.title = "ibanking.alert@dbs.com"
        #expect(NotificationReader.read(email, now: now) == .ignored)

        var unmapped = email
        unmapped.app = nil
        #expect(NotificationReader.read(unmapped, now: now) == .ignored, "a sender address marks it as email")
    }

    @Test func origins() {
        #expect(NotificationReader.origin(of: NotificationSamples.payNowSent) == .app)
        #expect(NotificationReader.origin(of: NotificationSamples.payLahSentEmail) == .mail)
        #expect(NotificationReader.origin(of: PaymentNotification(app: nil, title: "ibanking.alert@dbs.com")) == .mail)
        #expect(NotificationReader.origin(of: PaymentNotification(app: "Outlook", title: "DBS")) == .mail)
        #expect(NotificationReader.origin(of: PaymentNotification(app: nil, title: "DBS digibank")) == .unknown)
    }

    /// Moving money to your own PayLah! wallet isn't spending.
    @Test func onlyPayNowCountsAsATransferOut() {
        var topUp = NotificationSamples.payNowSent
        topUp.body = "Fr DBS: Successful Top Up: S$50.00 from A/C ending 1234 to PayLah! (MOBILE ending 5678), 06 Dec 16:57 SGT."
        #expect(NotificationReader.read(topUp, now: now) == .ignored)
    }
}

struct NotificationSetupStepTests {
    @Test func actionTitleMatchesTheGuide() {
        #expect(String(localized: LogPaymentNotification.title) == "Log Payment Notification")
    }
}

/// One shortcut with both triggers (iOS 27) runs both of Kira's actions each time;
/// the action for the trigger that didn't fire gets empty values and must do nothing.
struct CombinedShortcutTests {
    @Test func anEmptyTapRunHasNothingToLog() {
        #expect(!RawCapture(source: .applePay).hasTransactionDetails)
        #expect(!RawCapture(source: .applePay, merchant: "", amount: " ", card: "\n").hasTransactionDetails)
    }

    @Test func aRealTapAlwaysCounts() {
        #expect(RawCapture(source: .applePay, card: "DBS Altitude Visa").hasTransactionDetails)
        #expect(RawCapture(source: .applePay, amount: "S$5.80").hasTransactionDetails)
        #expect(RawCapture(source: .applePay, merchant: "TOAST BOX").hasTransactionDetails)
    }

    @Test func anEmptyNotificationRunIsIgnored() {
        let now = Date(timeIntervalSince1970: 1_796_000_000)
        #expect(NotificationReader.read(PaymentNotification(app: nil, title: nil, subtitle: nil, body: nil), now: now) == .ignored)
        #expect(NotificationReader.read(PaymentNotification(app: "", title: "", subtitle: "", body: ""), now: now) == .ignored)
    }
}

/// The single Log Payment action: each run, only the trigger that fired fills its fields.
struct PaymentRunTests {
    private let emptyNotification = PaymentNotification(app: nil, title: nil, subtitle: nil, body: nil)

    @Test func aCardTapIsLoggedAsATap() {
        let tap = RawCapture(source: .applePay, merchant: "TOAST BOX", amount: "S$5.80", card: "DBS Altitude Visa")
        #expect(PaymentRun(notification: emptyNotification, tap: tap) == .tap(tap))
    }

    @Test func aNotificationIsLoggedAsANotification() {
        let notification = PaymentNotification(app: "DBS digibank", title: "PayNow", subtitle: nil, body: "You have sent S$12.00")
        #expect(PaymentRun(notification: notification, tap: RawCapture(source: .applePay)) == .notification(notification))
    }

    @Test func blankFieldsCountAsEmpty() {
        let blankNotification = PaymentNotification(app: " ", title: "", subtitle: "\n", body: "")
        let blankTap = RawCapture(source: .applePay, merchant: "", amount: " ", card: "")
        #expect(PaymentRun(notification: blankNotification, tap: blankTap) == .nothing)
        #expect(PaymentRun(notification: emptyNotification, tap: RawCapture(source: .applePay)) == .nothing)
    }

    @Test func theAppAloneIsEnoughToReadTheNotification() {
        let notification = PaymentNotification(app: "Wallet", title: nil, subtitle: nil, body: nil)
        #expect(PaymentRun(notification: notification, tap: RawCapture(source: .applePay)) == .notification(notification))
    }

    @Test func actionTitleIsLogPayment() {
        #expect(String(localized: LogPayment.title) == "Log Payment")
    }
}
