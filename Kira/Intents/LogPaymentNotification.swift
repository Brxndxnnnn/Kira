import AppIntents
import Foundation

/// The action a Shortcuts "Notification" automation runs for notifications from
/// Wallet, banking apps and the mail app, with the notification's App, Title,
/// Subtitle and Body passed in.
///
/// It catches what the Wallet tap trigger can't: PayNow and PayLah! transfers
/// out and in, and Apple Pay checkouts online and in apps. Kira reads the text
/// (see `NotificationReader`) and ignores anything that isn't a payment, so it
/// is safe to run on every notification from those apps.
///
/// A plain `AppIntent` for the same reason as `LogWalletTransaction`: it has to
/// run with the phone locked, without asking for anything.
struct LogPaymentNotification: AppIntent {
    static let title: LocalizedStringResource = "Log Payment Notification"

    static let description = IntentDescription(
        "Logs a payment or transfer from a notification. Add it to a Notification automation for Wallet, your banking apps and your mail app, and fill in App, Title, Subtitle and Body from the Notification.",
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

    static var parameterSummary: some ParameterSummary {
        Summary("Log notification from \(\.$app): \(\.$notificationTitle), \(\.$subtitle), \(\.$body)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let notification = PaymentNotification(app: app, title: notificationTitle, subtitle: subtitle, body: body)
        let dialog = await CaptureCoordinator.handle(notification)
        return .result(dialog: "\(dialog)")
    }
}
