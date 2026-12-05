import ActivityKit
import Foundation

/// One captured payment, as shown by the Live Activity and by the expanded
/// notification. Everything is already formatted text, so the extensions that
/// draw it need no access to the data store.
nonisolated struct PaymentSummary: Codable, Hashable, Sendable {
    var merchant: String
    /// Formatted amount, e.g. "$12.50". Empty when the amount could not be read.
    var amount: String
    var category: String
    /// SF Symbol name for the category.
    var symbol: String
    var colorHex: String
    var card: String?
    /// This month's total after this payment, formatted.
    var monthTotal: String
    var needsReview: Bool

    /// "Food · DBS Visa"
    var detail: String {
        [category, card].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Notification category that routes to Kira's custom notification view.
    static let notificationCategory = "payment"
    private static let userInfoKey = "payment"

    /// Packs the summary into a notification's `userInfo`.
    var userInfo: [String: String] {
        guard let data = try? JSONEncoder().encode(self), let text = String(data: data, encoding: .utf8) else { return [:] }
        return [Self.userInfoKey: text]
    }

    init?(userInfo: [AnyHashable: Any]) {
        guard let text = userInfo[Self.userInfoKey] as? String,
              let summary = try? JSONDecoder().decode(PaymentSummary.self, from: Data(text.utf8))
        else { return nil }
        self = summary
    }

    init(
        merchant: String, amount: String, category: String, symbol: String, colorHex: String,
        card: String?, monthTotal: String, needsReview: Bool
    ) {
        self.merchant = merchant
        self.amount = amount
        self.category = category
        self.symbol = symbol
        self.colorHex = colorHex
        self.card = card
        self.monthTotal = monthTotal
        self.needsReview = needsReview
    }
}

/// The Live Activity shown for a moment after a payment is captured.
nonisolated struct PaymentActivityAttributes: ActivityAttributes {
    typealias ContentState = PaymentSummary
    var startedAt: Date
}
