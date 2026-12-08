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
    /// An Apple Pay payment read from Wallet's notification (online and in-app
    /// checkouts, which the tap trigger doesn't see).
    static let applePayNotification = ExpenseSource(rawValue: "applePayNotification")
    static let payNow = ExpenseSource(rawValue: "payNow")
    static let payLah = ExpenseSource(rawValue: "payLah")
    static let bankTransfer = ExpenseSource(rawValue: "bankTransfer")
    /// A NETS QR code paid from the bank app. The payee is a shop, so unlike a
    /// transfer it is categorised from the merchant's name.
    static let netsQR = ExpenseSource(rawValue: "netsQR")

    var label: String {
        switch self {
        case .manual: "Added manually"
        case .applePay: "Apple Pay"
        case .applePayNotification: "Apple Pay notification"
        case .siri: "Siri & Shortcuts"
        case .payNow: "PayNow"
        case .payLah: "PayLah!"
        case .bankTransfer: "Bank transfer"
        case .netsQR: "NETS QR"
        default: rawValue.capitalized
        }
    }

    var symbol: String {
        switch self {
        case .manual: "hand.tap.fill"
        case .applePay: "wave.3.right.circle.fill"
        case .applePayNotification: "bell.badge.fill"
        case .siri: "mic.fill"
        case .payNow, .payLah, .bankTransfer: "arrow.left.arrow.right.circle.fill"
        case .netsQR: "qrcode"
        default: "tray.and.arrow.down.fill"
        }
    }

    /// Money sent or received from one person or account to another, rather than
    /// paid to a shop. Kira can't tell what a transfer was for, so it asks.
    var isTransfer: Bool { self == .payNow || self == .payLah || self == .bankTransfer }

    /// Sources that report the same Apple Pay payment: a tap fires both the Wallet
    /// trigger and Wallet's notification.
    var applePayFamily: Bool { self == .applePay || self == .applePayNotification }
}

/// Whether an entry is money spent or money received.
nonisolated enum ExpenseKind: String, Sendable {
    case spent
    /// A transfer in, such as a friend paying back their share. Never counted as spending.
    case received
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
    /// `ExpenseKind.rawValue`. Has a default so stores from before money in existed open unchanged.
    var kindRaw: String = "spent"
    /// A transfer out waiting for the user to say what it was for. Cleared once a
    /// category is chosen. Defaults so older stores open unchanged.
    var needsCategory: Bool = false
    /// Set when the user chose this category themselves. Automatic updates (a
    /// new rule applied to past payments) never change it. Defaults so older
    /// stores open unchanged.
    var categoryIsManual: Bool = false
    /// The other Apple Pay source that reported this same payment, once it has.
    /// Each entry absorbs at most one such report, so two equal payments a minute
    /// apart are never merged into one.
    var alsoReportedBy: String?
    /// The people this bill is split between, yours first. Empty when not split.
    @Relationship(deleteRule: .cascade, inverse: \SplitShare.expense)
    var splitShares: [SplitShare] = []
    /// Whether the split divides the bill evenly, so a changed amount re-divides it.
    var splitIsEven: Bool = true
    /// For money received: the split shares this payment paid back.
    @Relationship(deleteRule: .nullify, inverse: \SplitShare.payment)
    var paysBack: [SplitShare] = []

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
        rawInput: String? = nil,
        kind: ExpenseKind = .spent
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
        self.kindRaw = kind.rawValue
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

    var kind: ExpenseKind {
        get { ExpenseKind(rawValue: kindRaw) ?? .spent }
        set { kindRaw = newValue.rawValue }
    }

    /// Money received. Shown in lists, never added to spending totals.
    var isReceived: Bool { kind == .received }

    /// A transfer whose notification didn't show how much (PayLah! money sent):
    /// the user has to add the amount.
    var isAwaitingAmount: Bool { needsReview && amount == 0 && source.isTransfer && !isReceived }

    var displayMerchant: String {
        let trimmed = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Unknown merchant" : trimmed
    }

    var formattedAmount: String { Money.format(amount, currency: currencyCode) }

    /// The amount as lists show it: "+$15.00" for money received.
    var signedFormattedAmount: String { isReceived ? "+" + formattedAmount : formattedAmount }

    var isHomeCurrency: Bool { currencyCode == Money.homeCurrency }
}
