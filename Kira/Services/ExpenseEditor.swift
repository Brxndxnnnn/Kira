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
        } else if category == nil {
            // Clearing the category undoes an "Always" for this person.
            Categorizer.forgetTransferRule(person: expense.merchant, in: context)
        }
        save(context)
    }

    /// Other payments to the same merchant or person that a rule for `expense`'s
    /// category would change: the same kind of payment (card or transfer), not
    /// money received, in a different category now, and sorted automatically.
    ///
    /// "Automatically" is judged conservatively. `categoryIsManual` is only known
    /// for payments categorised since it was added, so a payment also counts as
    /// hand-picked when its category is one Kira wouldn't have chosen on its own
    /// (anything but none or the built-in guess for the name).
    ///
    /// Names are compared after cleaning, so payments stored before the cleaner
    /// learned a prefix ("Netsqr 8821 Kopitiam") still match "Kopitiam".
    static func pastMatches(for expense: Expense, in context: ModelContext) -> [Expense] {
        let key = matchKey(expense.merchant)
        guard !key.isEmpty, key != "unknown merchant", let category = expense.category else { return [] }
        let isTransfer = expense.source.isTransfer
        // Narrow in the store first: only names containing the cleaned name.
        let needle = MerchantCleaner.clean(expense.merchant)
        let candidates = (try? context.fetch(FetchDescriptor<Expense>(predicate: #Predicate {
            !$0.categoryIsManual && $0.merchant.localizedStandardContains(needle)
        }))) ?? []
        return candidates.filter { other in
            guard other !== expense, !other.isReceived, other.source.isTransfer == isTransfer,
                  other.category?.persistentModelID != category.persistentModelID,
                  matchKey(other.merchant) == key
            else { return false }
            guard let current = other.category else { return true }
            return !isTransfer && current.name == Categorizer.builtInCategoryName(for: other.merchant)
        }
    }

    /// A merchant name as rules see it, after cleaning.
    static func matchKey(_ merchant: String) -> String {
        MerchantRule.normalize(MerchantCleaner.clean(merchant))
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

    /// Deletes the payment and returns what Undo needs to put it back.
    @discardableResult
    static func delete(_ expense: Expense, in context: ModelContext) -> DeletedExpense {
        let deleted = DeletedExpense(expense)
        context.delete(expense)
        save(context)
        return deleted
    }

    static func save(_ context: ModelContext) {
        do {
            try context.save()
        } catch {
            assertionFailure("Save failed: \(error)")
        }
    }
}
