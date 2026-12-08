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
        case "nets": .netsQR
        default: .bankTransfer
        }
    }

    private static func fallbackName(for service: String) -> String {
        service.lowercased().hasPrefix("paylah") ? payLahTransferName : "\(service) transfer"
    }
}

/// Opening DBS PayLah! from Kira. PayLah! documents no link of its own, so the
/// likely ones are tried first and its App Store page, which offers Open when the
/// app is installed, is the fallback.
nonisolated enum PayLahLink {
    static let candidates = [URL(string: "dbspaylah://")!, URL(string: "paylah://")!]
    static let appStore = URL(string: "https://apps.apple.com/sg/app/dbs-paylah/id878528688")!
}

extension Expense {
    /// "PayLah! payment, 7 Dec at 2:16 pm": what to look for in the app's history.
    var awaitingAmountPrompt: String { awaitingAmountPrompt(in: .current) }

    func awaitingAmountPrompt(in timeZone: TimeZone) -> String {
        var style = Date.FormatStyle.dateTime.day().month(.abbreviated)
        style.locale = Money.locale
        style.timeZone = timeZone
        var time = Date.FormatStyle.dateTime.hour().minute()
        time.locale = Money.locale
        time.timeZone = timeZone
        return "\(source.label) payment, \(date.formatted(style)) at \(date.formatted(time))"
    }
}
