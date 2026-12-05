import SwiftData
import SwiftUI

@main
struct KiraApp: App {
    private let container: ModelContainer
    @Environment(\.scenePhase) private var scenePhase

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

    var body: some Scene {
        WindowGroup {
            RootView()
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
