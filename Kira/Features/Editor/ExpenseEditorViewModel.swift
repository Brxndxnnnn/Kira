import Foundation
import SwiftData

/// State for the add/edit sheet. Creates a new manual expense, or updates an existing one.
@Observable
final class ExpenseEditorViewModel {
    var entry: AmountEntry
    var merchant: String
    var category: Category?
    var card: Card?
    var date: Date
    var note: String

    let editing: Expense?
    let currencyCode: String

    /// `draft` fills in a new expense (a scanned cash receipt); it's ignored when editing.
    init(editing: Expense? = nil, draft: ExpenseDraft? = nil) {
        let draft = editing == nil ? draft : nil
        self.editing = editing
        self.entry = editing.map { AmountEntry(amount: $0.amount) } ?? draft?.amount.map { AmountEntry(amount: $0) } ?? AmountEntry()
        self.merchant = editing?.merchant ?? draft?.merchant ?? ""
        self.category = editing?.category
        // A new expense has no card: "Cash or other".
        self.card = editing?.card
        self.date = editing?.date ?? draft?.date ?? .now
        self.note = editing?.note ?? draft?.note ?? ""
        self.currencyCode = editing?.currencyCode ?? draft?.currencyCode ?? Money.homeCurrency
    }

    var isEditing: Bool { editing != nil }
    var canSave: Bool { entry.value > 0 }

    @discardableResult
    func save(in context: ModelContext) -> Expense? {
        guard canSave else { return nil }
        let trimmedMerchant = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        let expense: Expense
        // Learn only from a deliberate pairing: a typed merchant with a newly chosen category.
        let categoryChanged = editing?.category?.persistentModelID != category?.persistentModelID
        let isTransfer = editing?.source.isTransfer ?? false
        if !trimmedMerchant.isEmpty, category != nil, !isTransfer, editing == nil || categoryChanged {
            Categorizer.learn(merchant: trimmedMerchant, category: category, in: context)
        }

        if let editing {
            expense = editing
            expense.amount = entry.value
            // An even split follows the new amount; an uneven one asks to be updated.
            if expense.isSplit, expense.splitIsEven {
                ExpenseEditor.redivideEvenly(expense)
            }
            expense.merchant = trimmedMerchant
            expense.category = category
            // A category changed in the edit sheet is a choice made by hand.
            if categoryChanged { expense.categoryIsManual = category != nil }
            expense.card = card
            expense.date = date
            expense.note = trimmedNote
            // Saving an edit means the user has looked at it.
            expense.status = .confirmed
            if category != nil { expense.needsCategory = false }
        } else {
            expense = Expense(
                amount: entry.value,
                currencyCode: currencyCode,
                // A cash expense often has no merchant worth typing; fall back to the category.
                merchant: trimmedMerchant.isEmpty ? (category?.name ?? "Expense") : trimmedMerchant,
                category: category,
                card: card,
                date: date,
                source: .manual,
                status: .confirmed,
                note: trimmedNote
            )
            expense.categoryIsManual = category != nil
            context.insert(expense)
        }
        if let card, (card.lastUsedAt ?? .distantPast) < date { card.lastUsedAt = date }
        ExpenseEditor.save(context)
        return expense
    }
}
