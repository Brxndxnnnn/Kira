import ActivityKit
import UIKit

/// Shows a captured payment as a Live Activity: a card on the Lock Screen and a
/// brief expanded view in the Dynamic Island. Purely local, no push.
nonisolated enum PaymentActivity {
    /// How long the activity stays live (and so in the Dynamic Island).
    static let liveDuration: Duration = .seconds(20)
    /// How long the card then remains on the Lock Screen.
    static let lockScreenLifetime: TimeInterval = 10 * 60

    /// Starts the activity if the user wants it and the system allows it.
    /// Replaces any earlier payment still showing.
    static func show(_ payment: PaymentSummary) async {
        guard AppSettings.liveActivityEnabled, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        await endAll()

        let content = ActivityContent(state: payment, staleDate: Date.now.addingTimeInterval(lockScreenLifetime))
        guard let activity = try? Activity.request(
            attributes: PaymentActivityAttributes(startedAt: .now),
            content: content
        ) else { return }

        // An alerting update is what makes the Dynamic Island expand (and, on
        // iPhones without one, shows the card as a banner).
        let alert = AlertConfiguration(
            title: LocalizedStringResource(stringLiteral: payment.needsReview ? "Payment needs review" : payment.merchant),
            body: LocalizedStringResource(stringLiteral: payment.needsReview ? "Open Kira to check it." : "\(payment.amount) · \(payment.detail)"),
            sound: .default
        )
        await activity.update(content, alertConfiguration: alert)

        // End it shortly afterwards so it leaves the Dynamic Island but stays on
        // the Lock Screen for a while. A background task keeps the process alive
        // long enough to do that; if the system cuts it short, `settle()` ends
        // the activity the next time Kira runs.
        let hold = await BackgroundHold(name: "End payment activity")
        let id = activity.id
        Task {
            try? await Task.sleep(for: liveDuration)
            if let live = Activity<PaymentActivityAttributes>.activities.first(where: { $0.id == id }) {
                await live.end(content, dismissalPolicy: .after(Date.now.addingTimeInterval(lockScreenLifetime)))
            }
            await hold.release()
        }
    }

    /// Ends any activity that outlived `liveDuration` because the system suspended
    /// Kira before the timer above could fire. The card keeps its place on the Lock
    /// Screen until its normal expiry. Called whenever Kira comes to the front.
    static func settle(now: Date = .now) async {
        for activity in Activity<PaymentActivityAttributes>.activities where activity.activityState == .active {
            let started = activity.attributes.startedAt
            guard now.timeIntervalSince(started) > Double(liveDuration.components.seconds) else { continue }
            await activity.end(activity.content, dismissalPolicy: .after(started.addingTimeInterval(lockScreenLifetime)))
        }
    }

    /// Removes every payment activity at once.
    static func endAll() async {
        for activity in Activity<PaymentActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}

/// Asks the system for a little background time and gives it back exactly once.
private final class BackgroundHold {
    private var identifier = UIBackgroundTaskIdentifier.invalid

    init(name: String) {
        identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            self?.release()
        }
    }

    func release() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
