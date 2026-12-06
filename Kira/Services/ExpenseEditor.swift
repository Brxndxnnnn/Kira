import Foundation
import SwiftData

/// The one place user-driven changes to an expense go through, so side effects
/// (such as learning merchant rules from a category correction) have a single home.
enum ExpenseEditor {
    static func setCategory(_ category: Category?, for expense: Expense, in context: ModelContext) {
        expense.category = category
        if category != nil { expense.needsCategory = false }
        // A manual choice teaches Kira where this merchant belongs next time.
        // Not for transfers: they go to people, who aren't one kind of spending.
        if !expense.source.isTransfer {
            Categorizer.learn(merchant: expense.merchant, category: category, in: context)
        }
        save(context)
    }

    /// "Keep it uncategorised": the transfer stops asking.
    static func dismissCategoryQuestion(for expense: Expense, in context: ModelContext) {
        expense.needsCategory = false
        save(context)
    }

    static func confirm(_ expense: Expense, in context: ModelContext) {
        expense.status = .confirmed
        save(context)
    }

    static func delete(_ expense: Expense, in context: ModelContext) {
        context.delete(expense)
        save(context)
    }

    static func save(_ context: ModelContext) {
        do {
            try context.save()
        } catch {
            assertionFailure("Save failed: \(error)")
        }
    }
}
