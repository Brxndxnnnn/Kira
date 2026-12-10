import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Settings: capture status and setup, the things Kira organises expenses by
/// (categories, merchant rules, cards), and the user's data (export, back up,
/// restore, erase).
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
    @State private var isPickingBackup = false
    /// A backup that has been read and checked, waiting for the user to confirm the restore.
    @State private var pendingRestore: KiraBackup?
    @State private var restoreError: String?
    @State private var restoredCount: Int?
    @Query(filter: #Predicate<Expense> { $0.statusRaw == "needsReview" }) private var needingReview: [Expense]
    @State private var notificationsEnabled = AppSettings.confirmationNotificationsEnabled
    @State private var liveActivityEnabled = AppSettings.liveActivityEnabled
    /// What iOS allows, which the switch alone doesn't show.
    @State private var notificationAccess: NotificationAccess = .allowed
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppSettings.Key.appearance, store: KiraShared.defaults)
    private var appearance: AppSettings.Appearance = .system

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
                if notificationsEnabled && notificationAccess != .allowed {
                    // The switch is on but iOS isn't letting anything through.
                    Button {
                        if notificationAccess == .notAsked {
                            Task {
                                await CaptureNotifier.requestAuthorization()
                                notificationAccess = await .current()
                            }
                        } else {
                            NotificationAccess.openSettings()
                        }
                    } label: {
                        Label(notificationAccess == .notAsked ? "Allow Notifications" : "Turn On in Settings",
                              systemImage: "bell.slash.fill")
                            .foregroundStyle(.orange)
                    }
                }
                Toggle("Live Activity", systemImage: "platter.filled.top.iphone", isOn: $liveActivityEnabled)
            } header: {
                Text("Apple Pay Capture")
            } footer: {
                Text(Self.captureFooter(confirmationsOn: notificationsEnabled, access: notificationAccess))
            }
            .onChange(of: liveActivityEnabled) { _, enabled in
                AppSettings.liveActivityEnabled = enabled
                if !enabled { Task { await PaymentActivity.endAll() } }
            }
            .onChange(of: notificationsEnabled) { _, enabled in
                AppSettings.confirmationNotificationsEnabled = enabled
                if enabled {
                    Task {
                        await CaptureNotifier.requestAuthorization()
                        notificationAccess = await .current()
                    }
                }
            }
            .task(id: scenePhase) {
                // Again on coming back from the Settings app, where it may have changed.
                guard scenePhase == .active else { return }
                notificationAccess = await .current()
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

                Button {
                    do {
                        export = try BackupService.write(from: context)
                    } catch {
                        exportFailed = true
                    }
                } label: {
                    Label("Back Up Data", systemImage: "externaldrive.badge.checkmark")
                }
                .disabled(expenses.isEmpty)

                Button {
                    isPickingBackup = true
                } label: {
                    Label("Restore from Backup", systemImage: "arrow.counterclockwise")
                }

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
                    ? "There is nothing to export or back up yet. Restore from Backup brings back data from another iPhone or an earlier install."
                    : "Export as CSV makes a spreadsheet of every expense. Back Up Data saves everything, including categories, cards, rules and split bills, in a file Restore from Backup can bring back on a new iPhone.")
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
        .fileImporter(isPresented: $isPickingBackup, allowedContentTypes: [.json]) { result in
            do {
                pendingRestore = try BackupService.read(fileAt: result.get())
            } catch let error as KiraBackup.ReadError {
                restoreError = error.errorDescription
            } catch {
                restoreError = "Kira couldn't open that file. Try saving it to On My iPhone in Files first."
            }
        }
        .confirmationDialog(
            "Restore this backup?",
            isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }),
            titleVisibility: .visible,
            presenting: pendingRestore
        ) { backup in
            Button("Replace with Backup", role: .destructive) { restore(backup) }
        } message: { backup in
            Text(Self.restoreMessage(backup, replacing: expenses.count))
        }
        .alert("Backup restored", isPresented: Binding(get: { restoredCount != nil }, set: { if !$0 { restoredCount = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("\(restoredCount == 1 ? "1 payment is" : "\(restoredCount ?? 0) payments are") back, with their categories, cards, rules and split bills.")
        }
        .alert("Couldn't restore", isPresented: Binding(get: { restoreError != nil }, set: { if !$0 { restoreError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(restoreError ?? "")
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
    /// Says what Confirm Each Payment does, or why nothing is arriving.
    static func captureFooter(confirmationsOn: Bool, access: NotificationAccess) -> String {
        switch (confirmationsOn, access) {
        case (true, .notAsked):
            "Kira hasn't been allowed to send notifications yet, so it can't confirm payments or ask what a transfer was for."
        case (true, .denied):
            "Notifications are off for Kira in the Settings app, so it can't confirm payments or ask what a transfer was for."
        default:
            "Confirm Each Payment shows a notification when a payment is logged, and asks what a transfer was for. The Live Activity puts the payment on the Lock Screen and in the Dynamic Island for a few minutes."
        }
    }

    /// Says what the backup holds and what it replaces, before anything changes.
    static func restoreMessage(_ backup: KiraBackup, replacing existing: Int) -> String {
        let count = backup.paymentCount == 1 ? "1 payment" : "\(backup.paymentCount) payments"
        var held = "The backup has \(count)"
        if let range = backup.dateRange {
            let style = Date.FormatStyle.dateTime.day().month(.abbreviated).year()
            held += " from \(range.lowerBound.formatted(style)) to \(range.upperBound.formatted(style))"
        }
        held += ", made on \(backup.createdAt.formatted(date: .abbreviated, time: .omitted))."
        guard existing > 0 else { return held }
        let current = existing == 1 ? "the 1 payment" : "the \(existing) payments"
        return held + " It replaces \(current), categories, cards and rules on this iPhone, which can't be undone."
    }

    private func restore(_ backup: KiraBackup) {
        router.homePath = []
        router.transactionsPath = []
        router.settingsPath = []
        do {
            try BackupService.restore(backup, into: context)
            SpendingSnapshotWriter.refresh(from: context)
            restoredCount = backup.paymentCount
        } catch {
            context.rollback()
            restoreError = "Something went wrong, so nothing was changed. Please try again."
        }
    }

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
