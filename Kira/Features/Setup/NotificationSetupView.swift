import SwiftUI

/// The steps for the second automation: a Shortcuts "Notification" trigger that
/// hands Kira the notifications of Wallet, the banking apps and the mail app.
/// Pure data, so the wording is checked by tests.
///
/// Written against Shortcuts on iOS 27, where the Notification trigger first
/// appeared. Screenshots, as in the Apple Pay guide, are still to come.
nonisolated enum NotificationSetupStep: Int, CaseIterable, Identifiable, Sendable {
    case newShortcut
    case chooseTrigger
    case chooseApps
    case keepAutomationOn
    case addAction
    case mapFields
    case hideBanner

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .newShortcut: "Start a new shortcut"
        case .chooseTrigger: "Choose Notification"
        case .chooseApps: "Pick the apps"
        case .keepAutomationOn: "Keep Automation on"
        case .addAction: "Add Log Payment Notification"
        case .mapFields: "Fill in the four fields"
        case .hideBanner: "Turn off Show When Run"
        }
    }

    var detail: String {
        switch self {
        case .newShortcut:
            "In Shortcuts, tap + under All Shortcuts, then Edit in the top corner."
        case .chooseTrigger:
            "Tap Automation, scroll down to Apps and tap Notification."
        case .chooseApps:
            "Tap App and choose Wallet. Tap + to add your banking apps (such as DBS digibank and DBS PayLah!) and the mail app your bank emails arrive in, such as Gmail. Don't add a filter: Kira skips anything that isn't a payment."
        case .keepAutomationOn:
            "Tap the arrow after the apps. Keep Automation on and Notify off, or nothing is logged on its own."
        case .addAction:
            "Swipe up on the panel at the bottom, tap Kira, then Log Payment Notification. It's under Capture."
        case .mapFields:
            "For each field, tap it, tap Select Variable, tap the blue Notification under the trigger, then tap it again in the field and choose the matching item: App, Title, Subtitle, Body."
        case .hideBanner:
            "Tap the arrow at the end of Kira's action and switch off Show When Run. Then tap back to save. Your Apple Pay automation stays as it is: keep both."
        }
    }
}

/// What the notification automation catches, and how to set it up.
struct NotificationSetupView: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    Image(systemName: "bell.badge.waveform.fill")
                        .font(.largeTitle)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    Text("Log transfers and online payments")
                        .font(.headline)
                    Text("A second automation lets Kira read payment notifications: PayNow and PayLah! money sent and received, and Apple Pay checkouts online and in apps. Everything is read on this iPhone.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, Theme.Spacing.s)
                .accessibilityElement(children: .combine)
            }

            Section("What it catches") {
                coverage("PayNow sent and received", detail: "From the DBS digibank notification.", symbol: "arrow.left.arrow.right")
                coverage("PayLah! received", detail: "From the PayLah! notification.", symbol: "arrow.down.left")
                coverage("PayLah! sent", detail: "PayLah! only emails these, and the email's notification is cut off before the amount. Kira logs the transfer for you to add the amount.", symbol: "envelope.fill")
                coverage("Apple Pay online", detail: "From Wallet's notification. A tap is also logged by your Apple Pay automation; Kira keeps just one.", symbol: "wave.3.right")
            }

            Section {
                ForEach(NotificationSetupStep.allCases) { step in
                    HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.m) {
                        Text("\(step.rawValue + 1)")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(Color.accentColor, in: .circle)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(step.title)
                                .font(.body.weight(.semibold))
                            Text(step.detail)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Step \(step.rawValue + 1): \(step.title). \(step.detail)")
                }
                Button("Open Shortcuts", systemImage: "arrow.up.forward.app.fill") {
                    openURL(SetupStep.shortcutsURL)
                }
            } header: {
                Text("Set it up")
            } footer: {
                Text("Needs iOS 27 or later. Banks word their notifications differently; anything Kira can't read from Wallet is saved to Review instead of being lost.")
            }
        }
        .navigationTitle("Payment Notifications")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func coverage(_ title: String, detail: String, symbol: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(.tint)
        }
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview {
    NavigationStack { NotificationSetupView() }
}
#endif
