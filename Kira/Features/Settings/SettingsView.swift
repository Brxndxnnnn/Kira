import SwiftData
import SwiftUI

/// Settings: capture status and setup, the things Kira organises expenses by
/// (categories, merchant rules, cards), and the user's data (export, erase).
struct SettingsView: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @Query private var expenses: [Expense]
    @Query private var categories: [Category]
    @Query private var rules: [MerchantRule]
    @Query private var cards: [Card]
    @State private var export: CSVExporter.Export?
    @State private var exportFailed = false
    @State private var isConfirmingErase = false
    @State private var eraseFailed = false
    @State private var eraseCount = 0
    @Query(filter: #Predicate<Expense> { $0.statusRaw == "needsReview" }) private var needingReview: [Expense]
    @State private var notificationsEnabled = AppSettings.confirmationNotificationsEnabled
    @State private var liveActivityEnabled = AppSettings.liveActivityEnabled
    @State private var notificationsDenied = false
    @AppStorage(AppSettings.Key.appearance, store: KiraShared.defaults)
    private var appearance: AppSettings.Appearance = .system
    /// Read back with `AppSettings.budget(from:)`, which ignores anything that isn't a positive amount.
    @AppStorage(AppSettings.Key.monthlyBudget, store: KiraShared.defaults)
    private var budgetText = ""

    var body: some View {
        List {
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
                Toggle("Live Activity", systemImage: "platter.filled.top.iphone", isOn: $liveActivityEnabled)
            } header: {
                Text("Apple Pay Capture")
            } footer: {
                Text(notificationsDenied
                    ? "Notifications are turned off for Kira in the Settings app, so confirmations can't be shown."
                    : "Shows a banner when an Apple Pay payment is logged. The Live Activity puts the payment on the Lock Screen and in the Dynamic Island for a few minutes.")
            }
            .onChange(of: liveActivityEnabled) { _, enabled in
                AppSettings.liveActivityEnabled = enabled
                if !enabled { Task { await PaymentActivity.endAll() } }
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

            Section {
                NavigationLink(value: SettingsRoute.notificationSetup) {
                    Label("Payment Notifications", systemImage: "bell.badge.waveform.fill")
                }
            } header: {
                Text("Transfers & Online Payments")
            } footer: {
                Text("Logs PayNow and PayLah! transfers, money you receive, and Apple Pay checkouts online, from their notifications.")
            }

            Section {
                LabeledContent {
                    TextField("None", text: $budgetText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                } label: {
                    Label("Monthly Budget", systemImage: "target")
                }
            } header: {
                Text("Budget")
            } footer: {
                if let budget = AppSettings.budget(from: budgetText) {
                    Text("About \(Money.format((budget / 30).rounded(scale: 0))) a day. Each day's ring on the calendar fills against your daily share.")
                } else {
                    Text("Optional. Without one, each day's ring on the calendar is measured against your usual day.")
                }
            }

            Section("Organise") {
                NavigationLink(value: SettingsRoute.categories) {
                    LabeledContent {
                        Text("\(categories.count)")
                    } label: {
                        Label("Categories", systemImage: "square.grid.2x2.fill")
                    }
                }
                NavigationLink(value: SettingsRoute.rules) {
                    LabeledContent {
                        Text("\(rules.count)")
                    } label: {
                        Label("Merchant Rules", systemImage: "wand.and.stars")
                    }
                }
                NavigationLink(value: SettingsRoute.cards) {
                    LabeledContent {
                        Text("\(cards.count)")
                    } label: {
                        Label("Cards & Accounts", systemImage: "creditcard.fill")
                    }
                }
            }

            Section {
                Picker("Appearance", selection: $appearance) {
                    ForEach(AppSettings.Appearance.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            } header: {
                Text("Appearance")
            } footer: {
                Text("System follows your iPhone's Light or Dark setting.")
            }

            Section {
                Button {
                    do {
                        export = try CSVExporter.export(from: context)
                    } catch {
                        exportFailed = true
                    }
                } label: {
                    Label("Export as CSV", systemImage: "square.and.arrow.up")
                }
                .disabled(expenses.isEmpty)

                Button(role: .destructive) {
                    isConfirmingErase = true
                } label: {
                    Label("Erase All Data", systemImage: "trash")
                        .foregroundStyle(.red)
                }
            } header: {
                Text("Your Data")
            } footer: {
                Text(expenses.isEmpty
                    ? "There is nothing to export yet."
                    : "The export contains every expense: date, merchant, amount, currency, category, card, source, note and whether it was spent or received.")
            }

            Section {
                LabeledContent("Version", value: AppVersion.display)
                LabeledContent("Currency", value: Money.homeCurrency)
            } header: {
                Text("About")
            } footer: {
                // Worth saying, but not the first thing on every visit to Settings.
                Label("Private by design. Everything Kira records stays on this iPhone: no account, no analytics and no network connection.", systemImage: "lock.shield.fill")
                    .padding(.top, Theme.Spacing.s)
            }
        }
        .scrollContentBackground(.hidden)
        .scrollsToTop(on: router.scrollToTopRequests[.settings] ?? 0)
        .background(Color.kiraBackground)
        .navigationTitle("Settings")
        .navigationDestination(for: SettingsRoute.self) { route in
            switch route {
            case .categories: CategoriesView()
            case .rules: MerchantRulesView()
            case .cards: CardsView()
            case .notificationSetup: NotificationSetupView()
            }
        }
        .sheet(item: $export) { ExportSheet(export: $0) }
        .onAppear {
            #if DEBUG
            // `-exportNow` runs the export at launch, to inspect the sheet and the file.
            if ProcessInfo.processInfo.arguments.contains("-exportNow"), export == nil {
                export = try? CSVExporter.export(from: context)
            }
            #endif
        }
        .alert("Couldn't create the export", isPresented: $exportFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Kira couldn't write the file. Check that this iPhone has free storage and try again.")
        }
        .confirmationDialog("Erase all data?", isPresented: $isConfirmingErase, titleVisibility: .visible) {
            Button("Erase Everything", role: .destructive, action: eraseEverything)
        } message: {
            Text("This permanently deletes every expense, card, merchant rule and your own categories from this iPhone. It can't be undone, and there is no other copy unless you exported one.\n\nThe automation in the Shortcuts app is not removed. Delete it there if you want Kira to stop logging payments.")
        }
        .alert("Couldn't erase", isPresented: $eraseFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Something went wrong and your data may not have been fully erased. Please try again.")
        }
        .sensoryFeedback(.warning, trigger: eraseCount)
    }
}

/// The app's version as shown to the user and asked for in bug reports, e.g. "1.0.0 (12)".
enum AppVersion {
    static var display: String {
        let info = Bundle.main.infoDictionary
        guard let version = info?["CFBundleShortVersionString"] as? String else { return "–" }
        guard let build = info?["CFBundleVersion"] as? String else { return version }
        return "\(version) (\(build))"
    }
}

extension SettingsView {
    private func eraseEverything() {
        // Leave any screen that is showing an expense before the expenses go away.
        router.homePath = []
        router.transactionsPath = []
        router.settingsPath = []
        do {
            try DataEraser.eraseAll(in: context)
            DataEraser.clearNotifications()
            notificationsEnabled = AppSettings.confirmationNotificationsEnabled
            liveActivityEnabled = AppSettings.liveActivityEnabled
            SpendingSnapshotWriter.refresh(from: context)
            Task { await PaymentActivity.endAll() }
            eraseCount += 1
            // Back to how a fresh install starts.
            router.tab = .home
            router.isShowingOnboarding = true
        } catch {
            eraseFailed = true
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack { SettingsView() }
        .environment(AppRouter())
        .modelContainer(SampleData.previewContainer)
}
#endif
