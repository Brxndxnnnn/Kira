import AppIntents
import Foundation

/// The action a Shortcuts "Transaction" automation runs after each Apple Pay
/// payment, with the Shortcut Input's Merchant, Amount and Card passed in.
///
/// Apple does not document what those values look like, and developers report
/// that they sometimes arrive empty. So every parameter is optional text:
/// Shortcuts converts whatever it has to a string, a missing value never makes
/// the system stop to ask a question (which would hang a background run), and
/// the pipeline turns anything it cannot read into a `needsReview` entry.
///
/// Deliberately a plain `AppIntent`, not a `LiveActivityIntent`. As a Live
/// Activity intent, Shortcuts first asks the system for a Live Activity session
/// and, when an automation fires on a locked phone and that is refused, gives up
/// without ever calling Kira: the payment is silently lost. The Live Activity is
/// a nice extra; `PaymentActivity.show` tries it after the payment is saved and
/// skips it if the system says no.
struct LogWalletTransaction: AppIntent {
    static let title: LocalizedStringResource = "Log Apple Pay Transaction"

    static let description = IntentDescription(
        "Logs an Apple Pay payment in Kira. Add it to a Wallet Transaction automation and pass the Shortcut Input's Merchant, Amount and Card.",
        categoryName: "Capture"
    )

    /// Runs in the background; Kira is never brought to the front.
    static let openAppWhenRun = false

    /// Payments happen with the phone locked, so this must not require unlocking.
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "Merchant", description: "Shortcut Input → Merchant")
    var merchant: String?

    @Parameter(title: "Amount", description: "Shortcut Input → Amount")
    var amount: String?

    @Parameter(title: "Card", description: "Shortcut Input → Card or Pass")
    var card: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$amount) at \(\.$merchant) paid with \(\.$card)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let capture = RawCapture(source: .applePay, merchant: merchant, amount: amount, card: card)
        let dialog = await CaptureCoordinator.handle(capture)
        return .result(dialog: "\(dialog)")
    }
}
