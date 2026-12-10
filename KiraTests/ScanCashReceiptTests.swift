import Foundation
import Testing
@testable import Kira

/// A cash receipt scanned from the tab bar, turned into a new expense to check.
struct ScanCashReceiptTests {
    static let lines = [
        "AH SENG KOPI", "Blk 85 Bedok North", "Date: 09/12/2026  08:12",
        "Kopi C (2x) $3.20", "Kaya Toast Set $5.80", "Teh Tarik $1.90",
        "Total $10.90", "Cash $20.00", "Change $9.10",
    ]

    private var calendar: Calendar { Calendar.current }
    private func day(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    @Test func receiptBecomesADraft() {
        let raw = ReceiptTextParser.parse(lines: Self.lines)
        let draft = ExpenseDraft(receipt: raw, now: day(2026, 12, 10, 15))
        #expect(draft.amount == Decimal(string: "10.90"))
        #expect(draft.merchant == "Ah Seng Kopi")
        #expect(draft.date == day(2026, 12, 9, 8, 12))
        #expect(draft.currencyCode == nil)
        #expect(draft.note == "2 × Kopi C, Kaya Toast Set, Teh Tarik")
    }

    @Test func theDraftFillsInANewCashExpense() {
        let draft = ExpenseDraft(amount: Decimal(string: "10.90"), merchant: "AH SENG KOPI", date: day(2026, 12, 9, 8, 12), note: "Kopi")
        let model = ExpenseEditorViewModel(draft: draft)
        #expect(model.entry.text == "10.90")
        #expect(model.merchant == "AH SENG KOPI")
        #expect(model.date == day(2026, 12, 9, 8, 12))
        #expect(model.card == nil)           // "Cash or other"
        #expect(!model.isEditing)
        #expect(model.canSave)
    }

    @Test func todaysReceiptIsPaidNow() {
        let now = day(2026, 12, 10, 15, 30)
        #expect(ExpenseDraft.paymentDate(printed: day(2026, 12, 10), now: now, calendar: calendar) == now)
        // A misread future date is now too.
        #expect(ExpenseDraft.paymentDate(printed: day(2027, 1, 3), now: now, calendar: calendar) == now)
        // An earlier day with no time printed: noon.
        #expect(ExpenseDraft.paymentDate(printed: day(2026, 12, 7), now: now, calendar: calendar) == day(2026, 12, 7, 12))
    }

    @Test func withoutATotalTheItemsAndChargesAreUsed() {
        let raw = ReceiptTextParser.parse(lines: ["Kopi $1.80", "Kaya Toast $2.40"])
        #expect(ExpenseDraft(receipt: raw).amount == Decimal(string: "4.20"))
    }

    @Test func longItemListsAreShortened() {
        let items = (1...6).map { RawExtraction.Item(name: "Dish \($0)", total: 1) }
        #expect(ExpenseDraft.itemsNote(items) == "Dish 1, Dish 2, Dish 3, Dish 4 and 2 more")
    }

    @Test(arguments: [("08:12", 8, 12), ("8:12 pm", 20, 12), ("11.22 PM", 23, 22), ("12:05 am", 0, 5), ("23:05:44", 23, 5)])
    func times(_ text: String, _ hour: Int, _ minute: Int) {
        let time = ReceiptTextParser.time(in: "Date 09/12/2026 \(text)")
        #expect(time?.hour == hour)
        #expect(time?.minute == minute)
    }

    @Test func aPriceIsNotATime() {
        #expect(ReceiptTextParser.time(in: "Kopi 11.22") == nil)
    }

    @Test func editingIgnoresADraft() {
        let expense = Expense(amount: 5, currencyCode: "SGD", merchant: "Old", source: .manual)
        let model = ExpenseEditorViewModel(editing: expense, draft: ExpenseDraft(amount: 99, merchant: "New"))
        #expect(model.merchant == "Old")
        #expect(model.entry.value == 5)
    }

    @Test func theCameraButtonOpensTheScannerAndKeepsTheTab() {
        let router = AppRouter()
        router.tab = .transactions
        router.tabSelection.wrappedValue = .scanReceipt
        #expect(router.isScanningReceipt)
        #expect(router.tab == .transactions)
    }

    @Test func afterTheScanTheDraftOpens() {
        let router = AppRouter()
        router.scannedReceipt = ExpenseDraft(amount: 10)
        router.scannerClosed()
        #expect(router.receiptDraft?.amount == 10)
        #expect(router.scannedReceipt == nil)

        let typing = AppRouter()
        typing.addsExpenseAfterScan = true
        typing.scannerClosed()
        #expect(typing.isAddingExpense)
        #expect(typing.receiptDraft == nil)
    }
}
