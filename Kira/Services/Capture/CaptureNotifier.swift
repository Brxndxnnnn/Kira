import Foundation
import UserNotifications

/// User preferences shared between the app and its intents (and, later, extensions).
nonisolated enum AppSettings {
    enum Key {
        static let notifications = "confirmationNotificationsEnabled"
        static let onboardingCompleted = "hasCompletedOnboarding"
        static let setupGuideStep = "setupGuidePage"
        static let verifyStartedAt = "verifyStartedAt"
        static let liveActivity = "paymentLiveActivityEnabled"
        static let appearance = "appearance"
        static let monthlyBudget = "monthlyBudget"
        static let all = [notifications, liveActivity, appearance, onboardingCompleted, setupGuideStep, verifyStartedAt, monthlyBudget]
    }

    /// The monthly spending budget in the home currency, or nil when not set.
    /// Stored as text so the amount never goes through `Double`.
    static var monthlyBudget: Decimal? {
        get { budget(from: defaults.string(forKey: Key.monthlyBudget)) }
        set { defaults.set(newValue.map { "\($0)" }, forKey: Key.monthlyBudget) }
    }

    static func budget(from text: String?) -> Decimal? {
        guard let text, let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")), value > 0 else { return nil }
        return value
    }

    static var defaults: UserDefaults { KiraShared.defaults }

    /// Whether a local notification confirms each captured payment. On by default.
    static var confirmationNotificationsEnabled: Bool {
        get { defaults.object(forKey: Key.notifications) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.notifications) }
    }

    /// Whether a Live Activity shows each captured payment on the Lock Screen
    /// and in the Dynamic Island. On by default.
    static var liveActivityEnabled: Bool {
        get { defaults.object(forKey: Key.liveActivity) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.liveActivity) }
    }

    /// Light or dark for Kira alone, or whatever the iPhone is set to.
    enum Appearance: String, CaseIterable, Identifiable, Sendable {
        case system, light, dark

        var id: String { rawValue }

        var title: String {
            switch self {
            case .system: "System"
            case .light: "Light"
            case .dark: "Dark"
            }
        }
    }

    static var appearance: Appearance {
        get { defaults.string(forKey: Key.appearance).flatMap(Appearance.init) ?? .system }
        set { defaults.set(newValue.rawValue, forKey: Key.appearance) }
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
        case .needsReview where expense.isAwaitingAmount:
            return Message(
                title: "You sent money with \(expense.source.label)",
                body: "How much was it? Open Kira to add the amount."
            )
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
        case .logged where expense.isReceived:
            return Message(title: "Received from \(expense.displayMerchant)", body: "\(expense.formattedAmount) · \(expense.source.label)")
        case .logged where expense.needsCategory:
            return Message(
                title: "Paid \(expense.displayMerchant)",
                body: "\(expense.formattedAmount) · \(expense.source.label). What was it for? Open Kira to choose."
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
    static func postIfEnabled(for result: CaptureResult, summary: PaymentSummary? = nil) async {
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
        if let summary {
            // Routes the expanded notification to Kira's own view (KiraNotificationContent).
            content.categoryIdentifier = PaymentSummary.notificationCategory
            content.userInfo = summary.userInfo
            center.setNotificationCategories([
                UNNotificationCategory(identifier: PaymentSummary.notificationCategory, actions: [], intentIdentifiers: []),
            ])
        }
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
