import Foundation
import SwiftData

/// Where an expense came from. Stored as an open string (not a closed enum) so
/// new capture sources can be added without a schema migration, and so a store
/// written by a newer build never fails to decode in an older one.
nonisolated struct ExpenseSource: RawRepresentable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) { self.rawValue = rawValue }

    static let manual = ExpenseSource(rawValue: "manual")
    static let applePay = ExpenseSource(rawValue: "applePay")
    static let siri = ExpenseSource(rawValue: "siri")

    var label: String {
        switch self {
        case .manual: "Added manually"
        case .applePay: "Apple Pay"
        case .siri: "Siri & Shortcuts"
        default: rawValue.capitalized
        }
    }

    var symbol: String {
        switch self {
        case .manual: "hand.tap.fill"
        case .applePay: "wave.3.right.circle.fill"
        case .siri: "mic.fill"
        default: "tray.and.arrow.down.fill"
        }
    }
}

nonisolated enum ExpenseStatus: String, Sendable {
    case confirmed
    case needsReview
}

@Model
final class Expense {
    /// Amount in `currencyCode`. Zero when a captured amount could not be parsed
    /// (the entry is then `needsReview` and `rawInput` holds what was received).
    var amount: Decimal
    /// ISO 4217 code, e.g. "SGD".
    var currencyCode: String
    /// Cleaned, display-ready merchant name.
    var merchant: String
    /// Merchant exactly as the capture source reported it.
    var rawMerchant: String?
    var category: Category?
    var card: Card?
    var date: Date
    var sourceRaw: String
    var statusRaw: String
    var note: String
    /// Everything the capture source handed over, verbatim, for review and debugging.
    var rawInput: String?
    var createdAt: Date

    /// The receipt split for this payment, if the user made one. Deleted with it.
    @Relationship(deleteRule: .cascade, inverse: \SplitBill.expense)
    var splitBill: SplitBill?

    init(
        amount: Decimal,
        currencyCode: String = Money.homeCurrency,
        merchant: String,
        rawMerchant: String? = nil,
        category: Category? = nil,
        card: Card? = nil,
        date: Date = .now,
        source: ExpenseSource = .manual,
        status: ExpenseStatus = .confirmed,
        note: String = "",
        rawInput: String? = nil
    ) {
        self.amount = amount
        self.currencyCode = currencyCode
        self.merchant = merchant
        self.rawMerchant = rawMerchant
        self.category = category
        self.card = card
        self.date = date
        self.sourceRaw = source.rawValue
        self.statusRaw = status.rawValue
        self.note = note
        self.rawInput = rawInput
        self.createdAt = .now
    }

    var source: ExpenseSource {
        get { ExpenseSource(rawValue: sourceRaw) }
        set { sourceRaw = newValue.rawValue }
    }

    var status: ExpenseStatus {
        get { ExpenseStatus(rawValue: statusRaw) ?? .needsReview }
        set { statusRaw = newValue.rawValue }
    }

    var needsReview: Bool { status == .needsReview }

    var displayMerchant: String {
        let trimmed = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Unknown merchant" : trimmed
    }

    var formattedAmount: String { Money.format(amount, currency: currencyCode) }

    var isHomeCurrency: Bool { currencyCode == Money.homeCurrency }
}
