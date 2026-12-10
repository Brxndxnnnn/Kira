import UIKit
import UserNotifications

/// Whether Kira can actually show its notifications: the payment confirmations
/// and "What was it for?" for a transfer.
///
/// A capture runs in the background, where iOS can't show the permission
/// alert, so a notification posted without permission is silently dropped.
/// Kira therefore asks in the foreground as soon as capture is working, and
/// says so plainly when notifications are off, rather than letting the
/// "Confirm Each Payment" switch look on while nothing arrives.
nonisolated enum NotificationAccess: Equatable, Sendable {
    case allowed
    /// iOS hasn't asked yet: a fresh install, or one that skipped the setup guide.
    case notAsked
    /// Turned off for Kira in the Settings app.
    case denied

    init(_ status: UNAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notAsked
        case .denied: self = .denied
        default: self = .allowed
        }
    }

    static func current() async -> NotificationAccess {
        NotificationAccess(await CaptureNotifier.authorizationStatus())
    }

    /// Ask on opening Kira once capture is working (an automatic payment has
    /// been logged), confirmations are wanted and iOS hasn't asked yet; never
    /// over onboarding or the setup guide, which ask at their own step.
    static func shouldAsk(_ access: NotificationAccess, confirmationsOn: Bool,
                          hasAutomaticCaptures: Bool, isGuiding: Bool) -> Bool {
        access == .notAsked && confirmationsOn && hasAutomaticCaptures && !isGuiding
    }

    /// Home warns when notifications are wanted for working capture but iOS blocks them.
    static func homeWarns(_ access: NotificationAccess, confirmationsOn: Bool, hasAutomaticCaptures: Bool) -> Bool {
        access == .denied && confirmationsOn && hasAutomaticCaptures
    }

    /// Kira's notification settings in the Settings app, where only the user can turn them back on.
    @MainActor
    static func openSettings() {
        guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
