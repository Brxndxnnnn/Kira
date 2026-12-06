import Foundation

extension RawCapture {
    /// Merchant shown for a PayLah! transfer whose payee the notification didn't show.
    static let payLahTransferName = "PayLah! transfer"

    /// What the pipeline should save for a notification, or nil when it isn't a payment.
    init?(_ reading: NotificationReading, from notification: PaymentNotification, receivedAt now: Date = .now) {
        switch reading {
        case .ignored:
            return nil

        case .spent(let payment), .received(let payment):
            self.init(
                source: Self.source(for: payment.service),
                merchant: payment.counterparty.isEmpty ? Self.fallbackName(for: payment.service) : payment.counterparty,
                card: payment.account,
                date: payment.date ?? now
            )
            presetAmount = payment.amount
            presetCurrencyCode = payment.currencyCode
            if case .received = reading { kind = ExpenseKind.received.rawValue }

        case .transferWithoutAmount(let service, let account):
            // The entry explains itself (`Expense.reviewExplanation`), so no note.
            self.init(source: Self.source(for: service), merchant: Self.fallbackName(for: service), card: account, date: now)

        case .cardPayment(let merchant, let amount, let card):
            self.init(source: .applePayNotification, merchant: merchant, amount: amount, card: card, date: now)
        }
        rawText = notification.rawInput
    }

    private static func source(for service: String) -> ExpenseSource {
        switch service.lowercased() {
        case "paynow": .payNow
        case "paylah!", "paylah": .payLah
        default: .bankTransfer
        }
    }

    private static func fallbackName(for service: String) -> String {
        service.lowercased().hasPrefix("paylah") ? payLahTransferName : "\(service) transfer"
    }
}
