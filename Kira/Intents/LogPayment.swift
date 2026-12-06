import AppIntents
import Foundation

/// The one action of Kira's shortcut on iOS 27, which has two triggers: a
/// notification from Wallet, the banking apps or the mail app, or a Wallet card
/// tap. Every field is filled in once, the notification's from the Notification
/// and the tap's from the Transaction. Each run only one trigger has fired, so
/// only its fields have values, and `PaymentRun` tells which it was.
///
/// Replaces `LogPaymentNotification` plus `LogWalletTransaction` in one shortcut.
/// Those two stay, so shortcuts set up with them keep working.
///
/// A plain `AppIntent` for the same reason as `LogWalletTransaction`: it has to
/// run with the phone locked, without asking for anything.
struct LogPayment: AppIntent {
    static let title: LocalizedStringResource = "Log Payment"

    static let description = IntentDescription(
        "Logs a payment from a notification or a Wallet card tap. Fill in App, Title, Subtitle and Body from the Notification, and Amount, Merchant and Card from the Transaction.",
        categoryName: "Capture"
    )

    static let openAppWhenRun = false

    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "App", description: "Notification → App")
    var app: String?

    @Parameter(title: "Title", description: "Notification → Title")
    var notificationTitle: String?

    @Parameter(title: "Subtitle", description: "Notification → Subtitle")
    var subtitle: String?

    @Parameter(title: "Body", description: "Notification → Body")
    var body: String?

    @Parameter(title: "Amount", description: "Transaction → Amount")
    var amount: String?

    @Parameter(title: "Merchant", description: "Transaction → Merchant")
    var merchant: String?

    @Parameter(title: "Card", description: "Transaction → Card or Pass")
    var card: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Log payment from notification \(\.$app): \(\.$notificationTitle), \(\.$subtitle), \(\.$body), or tap \(\.$amount) at \(\.$merchant) with \(\.$card)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let run = PaymentRun(
            notification: PaymentNotification(app: app, title: notificationTitle, subtitle: subtitle, body: body),
            tap: RawCapture(source: .applePay, merchant: merchant, amount: amount, card: card)
        )
        let dialog: String = switch run {
        case .notification(let notification): await CaptureCoordinator.handle(notification)
        case .tap(let capture): await CaptureCoordinator.handle(capture)
        case .nothing: CaptureCoordinator.ignoredDialog
        }
        return .result(dialog: "\(dialog)")
    }
}

/// Which of the shortcut's two triggers started a run of `LogPayment`, judged by
/// which fields came with something in them.
nonisolated enum PaymentRun: Equatable, Sendable {
    case notification(PaymentNotification)
    case tap(RawCapture)
    case nothing

    init(notification: PaymentNotification, tap: RawCapture) {
        if notification.hasContent {
            self = .notification(notification)
        } else if tap.hasTransactionDetails {
            self = .tap(tap)
        } else {
            self = .nothing
        }
    }
}

extension PaymentNotification {
    /// Whether a notification came with anything, the app's name included.
    nonisolated var hasContent: Bool {
        !lines.isEmpty || !(app ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
