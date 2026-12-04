import SwiftData
import SwiftUI

@main
struct KiraApp: App {
    private let container: ModelContainer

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
    }
}
