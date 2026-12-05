import AppIntents
import Foundation

/// The action a Shortcuts "Transaction" automation runs after each Apple Pay
/// payment, with the trigger's Transaction Merchant, Amount and Card or Pass passed in.
///
/// Apple does not document what those values look like, and developers report
/// that they sometimes arrive empty. So every parameter is optional text:
/// Shortcuts converts whatever it has to a string, a missing value never makes
/// the system stop to ask a question (which would hang a background run), and
/// the pipeline turns anything it cannot read into a `needsReview` entry.
///
/// `LiveActivityIntent` lets the action start Kira's payment Live Activity while
/// the app is in the background.
struct LogWalletTransaction: LiveActivityIntent {
    static let title: LocalizedStringResource = "Log Apple Pay Transaction"

    static let description = IntentDescription(
        "Logs an Apple Pay payment in Kira. Add it to a Wallet automation and fill in Merchant, Amount and Card from the trigger's Transaction.",
        categoryName: "Capture"
    )

    /// Runs in the background; Kira is never brought to the front.
    static let openAppWhenRun = false

    /// Payments happen with the phone locked, so this must not require unlocking.
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "Merchant", description: "Transaction → Merchant")
    var merchant: String?

    @Parameter(title: "Amount", description: "Transaction → Amount")
    var amount: String?

    @Parameter(title: "Card", description: "Transaction → Card or Pass")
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
