import Foundation
import SwiftData

/// A payment just deleted, kept for a few seconds so Undo can put it back
/// exactly as it was: its details, category and card, its split and who has
/// paid back, and, for money received, the shares on other bills it paid back.
@MainActor
struct DeletedExpense: Identifiable {
    let id = UUID()
    /// "Jumbo Seafood · $60.00", for the Undo bar.
    let summary: String

    private struct Share {
        var name: String
        var amount: Decimal
        var order: Int
        var paidInCash: Bool
        var paidAt: Date?
        var payment: Expense?
    }

    private let amount: Decimal
    private let currencyCode: String
    private let merchant: String
    private let rawMerchant: String?
    private let category: Category?
    private let card: Card?
    private let date: Date
    private let sourceRaw: String
    private let statusRaw: String
    private let note: String
    private let rawInput: String?
    private let createdAt: Date
    private let kindRaw: String
    private let needsCategory: Bool
    private let categoryIsManual: Bool
    private let alsoReportedBy: String?
    private let splitIsEven: Bool
    private let shares: [Share]
    /// Shares on other bills that this payment paid back.
    private let paidBack: [SplitShare]

    init(_ expense: Expense) {
        summary = expense.isAwaitingAmount
            ? expense.displayMerchant
            : "\(expense.displayMerchant) · \(expense.signedFormattedAmount)"
        amount = expense.amount
        currencyCode = expense.currencyCode
        merchant = expense.merchant
        rawMerchant = expense.rawMerchant
        category = expense.category
        card = expense.card
        date = expense.date
        sourceRaw = expense.sourceRaw
        statusRaw = expense.statusRaw
        note = expense.note
        rawInput = expense.rawInput
        createdAt = expense.createdAt
        kindRaw = expense.kindRaw
        needsCategory = expense.needsCategory
        categoryIsManual = expense.categoryIsManual
        alsoReportedBy = expense.alsoReportedBy
        splitIsEven = expense.splitIsEven
        shares = expense.sortedShares.map {
            Share(name: $0.name, amount: $0.amount, order: $0.order,
                  paidInCash: $0.paidInCash, paidAt: $0.paidAt, payment: $0.payment)
        }
        paidBack = expense.paysBack
    }

    /// Puts the payment back. Anything it pointed to that has since been
    /// deleted too (a card, another payment) is left out rather than revived.
    @discardableResult
    func restore(in context: ModelContext) -> Expense {
        let expense = Expense(
            amount: amount, currencyCode: currencyCode, merchant: merchant, rawMerchant: rawMerchant,
            category: Self.alive(category), card: Self.alive(card), date: date,
            source: ExpenseSource(rawValue: sourceRaw), status: ExpenseStatus(rawValue: statusRaw) ?? .confirmed,
            note: note, rawInput: rawInput, kind: ExpenseKind(rawValue: kindRaw) ?? .spent
        )
        expense.createdAt = createdAt
        expense.needsCategory = needsCategory
        expense.categoryIsManual = categoryIsManual
        expense.alsoReportedBy = alsoReportedBy
        expense.splitIsEven = splitIsEven
        context.insert(expense)

        for item in shares {
            let share = SplitShare(name: item.name, amount: item.amount, order: item.order)
            share.paidInCash = item.paidInCash
            share.paidAt = item.paidAt
            context.insert(share)
            share.expense = expense
            share.payment = Self.alive(item.payment)
        }
        for share in paidBack where Self.alive(share) != nil {
            share.payment = expense
        }
        ExpenseEditor.save(context)
        return expense
    }

    private static func alive<Model: PersistentModel>(_ model: Model?) -> Model? {
        guard let model, !model.isDeleted, model.modelContext != nil else { return nil }
        return model
    }
}
