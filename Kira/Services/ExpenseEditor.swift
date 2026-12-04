import Foundation
import SwiftData

/// The one place user-driven changes to an expense go through, so side effects
/// (such as learning merchant rules from a category correction) have a single home.
enum ExpenseEditor {
    static func setCategory(_ category: Category?, for expense: Expense, in context: ModelContext) {
        expense.category = category
        // A manual choice teaches Kira where this merchant belongs next time.
        Categorizer.learn(merchant: expense.merchant, category: category, in: context)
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
