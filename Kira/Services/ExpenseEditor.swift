import Foundation
import SwiftData

/// The one place user-driven changes to an expense go through, so side effects
/// (such as learning merchant rules from a category correction) have a single home.
enum ExpenseEditor {
    static func setCategory(_ category: Category?, for expense: Expense, in context: ModelContext) {
        expense.category = category
        expense.categoryIsManual = category != nil
        if category != nil { expense.needsCategory = false }
        // A manual choice teaches Kira where this merchant belongs next time.
        // Not for transfers: they go to people, who aren't one kind of spending.
        if !expense.source.isTransfer {
            Categorizer.learn(merchant: expense.merchant, category: category, in: context)
        }
        save(context)
    }

    /// Other payments to the same merchant or person that a rule for `expense`'s
    /// category would change: not chosen by hand, not money received, and in a
    /// different category now.
    static func pastMatches(for expense: Expense, in context: ModelContext) -> [Expense] {
        let key = MerchantRule.normalize(expense.merchant)
        guard !key.isEmpty, key != "unknown merchant", let category = expense.category else { return [] }
        let candidates = (try? context.fetch(FetchDescriptor<Expense>(predicate: #Predicate { !$0.categoryIsManual }))) ?? []
        return candidates.filter {
            $0 !== expense && !$0.isReceived && MerchantRule.normalize($0.merchant) == key
                && $0.category?.persistentModelID != category.persistentModelID
        }
    }

    /// "Always put this merchant (or person) in this category": keeps a rule for
    /// future payments and applies it to past ones now. Returns how many past
    /// payments changed. For a transfer this is the only way a rule is made,
    /// since the same person can be paid for different things.
    @discardableResult
    static func alwaysCategorise(like expense: Expense, in context: ModelContext) -> Int {
        guard let category = expense.category else { return 0 }
        if expense.source.isTransfer {
            Categorizer.learnTransferRule(person: expense.merchant, category: category, in: context)
        } else {
            Categorizer.learn(merchant: expense.merchant, category: category, in: context)
        }
        let matches = pastMatches(for: expense, in: context)
        for match in matches {
            match.category = category
            match.needsCategory = false
        }
        save(context)
        return matches.count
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
