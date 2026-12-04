import SwiftUI

/// Settings. Milestone 1 ships the shell and the privacy summary; management
/// screens (categories, rules, cards, export, erase) arrive in milestone 4.
struct SettingsView: View {
    @State private var notificationsEnabled = AppSettings.confirmationNotificationsEnabled
    @State private var notificationsDenied = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    Image(systemName: "lock.shield.fill")
                        .font(.largeTitle)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    Text("Private by design")
                        .font(.headline)
                    Text("Everything Kira records stays on this iPhone. No account, no analytics and no network connection.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, Theme.Spacing.s)
                .accessibilityElement(children: .combine)
            }

            Section {
                Toggle("Confirm Each Payment", systemImage: "bell.badge.fill", isOn: $notificationsEnabled)
            } header: {
                Text("Capture")
            } footer: {
                Text(notificationsDenied
                    ? "Notifications are turned off for Kira in the Settings app, so confirmations can't be shown."
                    : "Shows a quiet notification when an Apple Pay payment is logged.")
            }
            .onChange(of: notificationsEnabled) { _, enabled in
                AppSettings.confirmationNotificationsEnabled = enabled
                if enabled {
                    Task { notificationsDenied = await !CaptureNotifier.requestAuthorization() }
                } else {
                    notificationsDenied = false
                }
            }
            .task {
                let status = await CaptureNotifier.authorizationStatus()
                notificationsDenied = notificationsEnabled && status == .denied
            }

            Section("About") {
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "–")
                LabeledContent("Currency", value: Money.homeCurrency)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.kiraBackground)
        .navigationTitle("Settings")
    }
}

#if DEBUG
#Preview {
    NavigationStack { SettingsView() }
}
#endif
