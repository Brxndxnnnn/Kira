import SwiftUI

/// Settings. Milestone 1 ships the shell and the privacy summary; management
/// screens (categories, rules, cards, export, erase) arrive in milestone 4.
struct SettingsView: View {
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
