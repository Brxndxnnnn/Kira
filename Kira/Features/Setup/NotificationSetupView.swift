import SwiftUI

/// What the notification automation catches, and how to set it up.
struct NotificationSetupView: View {
    @Environment(\.openURL) private var openURL
    @Environment(AppRouter.self) private var router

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
                    Text("Kira Auto Track also reads payment notifications: PayNow and PayLah! money sent and received, and Apple Pay checkouts online and in apps. Everything is read on this iPhone.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, Theme.Spacing.s)
                .accessibilityElement(children: .combine)
            }

            Section("What it catches") {
                coverage("PayNow sent and received", detail: "From the DBS digibank notification.", symbol: "arrow.left.arrow.right")
                coverage("NETS QR in digibank", detail: "From the DBS digibank notification. Logged to the shop and categorised like a card payment.", symbol: "qrcode")
                coverage("PayLah! received", detail: "From the PayLah! notification.", symbol: "arrow.down.left")
                coverage("PayLah! sent", detail: "PayLah! only emails these, and the email's notification is cut off before the amount. Kira logs the transfer for you to add the amount.", symbol: "envelope.fill")
                coverage("Apple Pay online", detail: "From Wallet's notification. A tap also sends one; Kira keeps just one entry.", symbol: "wave.3.right")
            }

            Section {
                Button("Add Kira Auto Track", systemImage: "plus.circle.fill") {
                    openURL(SetupStep.autoTrackURL)
                }
                .disabled(!SetupStep.canAddFromLink)
                Button("Setup Guide", systemImage: "list.number") {
                    router.isShowingSetup = true
                }
            } header: {
                Text("Set it up")
            } footer: {
                Text(SetupStep.canAddFromLink
                    ? "One shortcut logs both Apple Pay taps and payment notifications. If you made Kira automations by hand before, delete them once this one is on, so payments aren't logged twice. Anything Kira can't read is saved to Review instead of being lost."
                    : "Needs iOS 27 or later, where Shortcuts can start from a notification.")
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
        .environment(AppRouter())
}
#endif
