import Foundation
import UserNotifications

/// User preferences shared between the app and its intents (and, later, extensions).
nonisolated enum AppSettings {
    enum Key {
        static let notifications = "confirmationNotificationsEnabled"
        static let onboardingCompleted = "hasCompletedOnboarding"
        static let setupGuideStep = "setupGuideStep"
        static let verifyStartedAt = "verifyStartedAt"
        static let all = [notifications, onboardingCompleted, setupGuideStep, verifyStartedAt]
    }

    static var defaults: UserDefaults { UserDefaults(suiteName: KiraStore.appGroupID) ?? .standard }

    /// Whether a local notification confirms each captured payment. On by default.
    static var confirmationNotificationsEnabled: Bool {
        get { defaults.object(forKey: Key.notifications) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.notifications) }
    }

    /// Puts every preference back to its default.
    static func reset(in defaults: UserDefaults = AppSettings.defaults) {
        for key in Key.all { defaults.removeObject(forKey: key) }
    }

    /// True once the welcome screens have been finished or skipped.
    static var hasCompletedOnboarding: Bool {
        get { defaults.bool(forKey: Key.onboardingCompleted) }
        set { defaults.set(newValue, forKey: Key.onboardingCompleted) }
    }
}

/// Posts the local "payment logged" confirmation. Purely local: no push, no network.
nonisolated enum CaptureNotifier {
    struct Message: Equatable, Sendable {
        let title: String
        let body: String
    }

    /// The notification text for a capture, or nil when none should be shown.
    @MainActor
    static func message(for result: CaptureResult) -> Message? {
        let expense = result.expense
        switch result.outcome {
        case .duplicate:
            return nil // already confirmed the first time
        case .needsReview:
            let known = [
                expense.amount > 0 ? expense.formattedAmount : nil,
                expense.merchant.isEmpty ? nil : expense.merchant,
            ].compactMap(\.self)
            let detail = known.isEmpty ? "" : " (\(known.joined(separator: ", ")))"
            return Message(
                title: "Payment needs review",
                body: "Kira saved a payment\(detail) but couldn't read every detail. Open Kira to check it."
            )
        case .logged:
            var parts = [expense.formattedAmount, expense.category.displayName]
            if let card = expense.card { parts.append(card.displayName) }
            return Message(title: expense.displayMerchant, body: parts.joined(separator: " · "))
        }
    }

    /// Posts the confirmation if the user wants them and has granted permission.
    /// Never prompts: an intent running in the background cannot show the permission alert.
    @MainActor
    static func postIfEnabled(for result: CaptureResult) async {
        guard AppSettings.confirmationNotificationsEnabled, let message = message(for: result) else { return }
        let center = UNUserNotificationCenter.current()
        guard await isAuthorized(center) else { return }

        let content = UNMutableNotificationContent()
        content.title = message.title
        content.body = message.body
        content.sound = nil // Apple Pay already made its own sound
        // .active shows a banner at the top of the screen. (.passive only files the
        // notification in Notification Center, with no banner.)
        content.interruptionLevel = .active
        try? await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    /// Asks for notification permission. Call from the foreground only.
    @discardableResult
    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])) ?? false
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    private static func isAuthorized(_ center: UNUserNotificationCenter) async -> Bool {
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: true
        default: false
        }
    }
}
