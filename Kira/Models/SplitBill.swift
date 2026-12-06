import Foundation
import SwiftData

/// Where a split bill's figures stand.
///
/// `extracting` and `failed` are never persisted today: extraction runs before
/// the bill is saved, and a failed extraction offers manual entry instead of
/// saving anything. They are kept so the stored values match the build spec.
nonisolated enum SplitBillStatus: String, Sendable {
    case extracting
    /// The figures failed a check, or were never checked by a person. Shares are
    /// shown but marked unconfirmed.
    case needsReview
    /// The figures passed every check, or the user confirmed them.
    case ready
    case failed
}

/// A receipt split between people, attached to one expense.
///
/// Money is `Decimal` in `currencyCode`, rounded to that currency's minor unit
/// when it is entered or extracted (see `Money.minorUnitDigits`).
@Model
final class SplitBill {
    var expense: Expense?
    var merchant: String
    var receiptDate: Date?
    /// ISO 4217 code.
    var currencyCode: String
    /// Nil when the receipt did not print one; shares then use a ratio of 1.0.
    var subtotal: Decimal?
    var total: Decimal?
    var statusRaw: String
    /// `ReceiptWarning.Code` raw values from the last check, for display.
    var warningCodes: [String] = []
    /// Set when the user finishes the split. The payment's amount then shows only
    /// the payer's share; the bill keeps the full total.
    var finishedAt: Date?
    /// The payment's amount before finishing, restored if the split is reopened or deleted.
    var originalPaidAmount: Decimal?
    var createdAt: Date

    @Relationship(deleteRule: .cascade, inverse: \SplitBillItem.bill)
    var items: [SplitBillItem] = []

    @Relationship(deleteRule: .cascade, inverse: \SplitBillCharge.bill)
    var charges: [SplitBillCharge] = []

    @Relationship(deleteRule: .cascade, inverse: \SplitBillParticipant.bill)
    var participants: [SplitBillParticipant] = []

    init(
        merchant: String,
        receiptDate: Date? = nil,
        currencyCode: String,
        subtotal: Decimal? = nil,
        total: Decimal? = nil,
        status: SplitBillStatus = .needsReview
    ) {
        self.merchant = merchant
        self.receiptDate = receiptDate
        self.currencyCode = currencyCode
        self.subtotal = subtotal
        self.total = total
        self.statusRaw = status.rawValue
        self.createdAt = .now
    }

    var status: SplitBillStatus {
        get { SplitBillStatus(rawValue: statusRaw) ?? .needsReview }
        set { statusRaw = newValue.rawValue }
    }

    // SwiftData relationships are unordered; these give the display order.
    var sortedItems: [SplitBillItem] { items.sorted { $0.sortOrder < $1.sortOrder } }
    var sortedCharges: [SplitBillCharge] { charges.sorted { $0.sortOrder < $1.sortOrder } }
    var sortedParticipants: [SplitBillParticipant] {
        participants.sorted { ($0.isCreator ? 0 : 1, $0.sortOrder) < ($1.isCreator ? 0 : 1, $1.sortOrder) }
    }

    var creator: SplitBillParticipant? { participants.first(where: \.isCreator) }

    var isFinished: Bool { finishedAt != nil }
}

/// One purchased line on the receipt.
@Model
final class SplitBillItem {
    var bill: SplitBill?
    /// Untrusted text read from a photo. Shown with `Text(verbatim:)`, never
    /// used to build a query, path, command or prompt.
    var name: String
    var qty: Int
    /// Nil when the receipt printed only the line total.
    var unitPrice: Decimal?
    var total: Decimal
    var sortOrder: Int

    /// Who shares this item. Empty means unassigned; N people each take 1/N.
    /// This one list is the whole split mechanism: "pay for my own" is one
    /// person per item, "share the appetiser" is several, "split evenly" is
    /// everyone on everything.
    @Relationship(deleteRule: .nullify)
    var assignees: [SplitBillParticipant] = []

    init(name: String, qty: Int = 1, unitPrice: Decimal? = nil, total: Decimal, sortOrder: Int) {
        self.name = name
        self.qty = qty
        self.unitPrice = unitPrice
        self.total = total
        self.sortOrder = sortOrder
    }
}

/// Tax, service charge or any similar line, with its printed label.
@Model
final class SplitBillCharge {
    var bill: SplitBill?
    var label: String
    /// 0...1, nil when only the amount was printed.
    var rate: Decimal?
    var amount: Decimal
    var sortOrder: Int

    init(label: String, rate: Decimal? = nil, amount: Decimal, sortOrder: Int) {
        self.label = label
        self.rate = rate
        self.amount = amount
        self.sortOrder = sortOrder
    }
}

/// A person on the bill. Kira has no accounts, so people are names.
@Model
final class SplitBillParticipant {
    var bill: SplitBill?
    var name: String
    /// The phone's owner, who paid. Absorbs any rounding remainder and can't be removed.
    var isCreator: Bool
    var sortOrder: Int

    @Relationship(deleteRule: .nullify, inverse: \SplitBillItem.assignees)
    var items: [SplitBillItem] = []

    init(name: String, isCreator: Bool = false, sortOrder: Int) {
        self.name = name
        self.isCreator = isCreator
        self.sortOrder = sortOrder
    }
}
