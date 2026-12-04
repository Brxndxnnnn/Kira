import SwiftData
import SwiftUI

/// Settings. Capture status, setup and review are here; management screens
/// (categories, rules, cards, export, erase) arrive in milestone 4.
struct SettingsView: View {
    @Environment(AppRouter.self) private var router
    @Query(filter: #Predicate<Expense> { $0.statusRaw == "needsReview" }) private var needingReview: [Expense]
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
                CaptureStatusReader { status, now in
                    LabeledContent {
                        Text(status.text(now: now))
                            .foregroundStyle(status.isSetUp ? .green : .secondary)
                    } label: {
                        Label("Status", systemImage: status.isSetUp ? "checkmark.circle.fill" : "circle.dashed")
                    }
                }
                Button {
                    router.isShowingSetup = true
                } label: {
                    Label("Setup Guide", systemImage: "list.number")
                }
                Button {
                    router.isReviewing = true
                } label: {
                    LabeledContent {
                        if !needingReview.isEmpty {
                            Text("\(needingReview.count)")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(.orange, in: .capsule)
                        }
                    } label: {
                        Label("Review", systemImage: "exclamationmark.bubble.fill")
                    }
                }
                Toggle("Confirm Each Payment", systemImage: "bell.badge.fill", isOn: $notificationsEnabled)
            } header: {
                Text("Apple Pay Capture")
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
        .environment(AppRouter())
        .modelContainer(SampleData.previewContainer)
}
#endif
