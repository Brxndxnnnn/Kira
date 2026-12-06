import SwiftData
import SwiftUI

@main
struct KiraApp: App {
    private let container: ModelContainer
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppSettings.Key.appearance, store: KiraShared.defaults)
    private var appearance: AppSettings.Appearance = .system

    init() {
        #if DEBUG
        // `-sampleData` launches against throwaway demo data; `-emptyData` against
        // an empty throwaway store. Neither touches the real store.
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-sampleData") {
            container = SampleData.makeContainer(populated: true)
            return
        }
        if arguments.contains("-emptyData") {
            container = SampleData.makeContainer(populated: false)
            return
        }
        #endif
        container = KiraStore.shared
        // Replay any capture that could not be saved when it arrived.
        CaptureJournal.shared.drain(into: container.mainContext)
    }

    /// Sets light or dark on every window, sheets included. Done on the window
    /// rather than with `preferredColorScheme`, which doesn't go back to
    /// following the iPhone when System is chosen again.
    static func apply(_ appearance: AppSettings.Appearance) {
        let style: UIUserInterfaceStyle = switch appearance {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.windows.forEach { $0.overrideUserInterfaceStyle = style }
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .onChange(of: appearance, initial: true) { _, choice in
                    KiraApp.apply(choice)
                }
        }
        .modelContainer(container)
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                Task { await PaymentActivity.settle() }
                SpendingSnapshotWriter.refresh(from: container.mainContext)
            case .background:
                // Pick up anything added or edited in the app for the widget.
                SpendingSnapshotWriter.refresh(from: container.mainContext)
            default:
                break
            }
        }
    }
}
