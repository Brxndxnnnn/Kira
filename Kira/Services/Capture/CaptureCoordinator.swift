import Foundation
import OSLog
import SwiftData

/// Entry point used by App Intents: run the pipeline against the shared store,
/// confirm with a notification, and hand back the dialog text. It never throws:
/// if the store is unavailable the capture goes to the journal instead.
enum CaptureCoordinator {
    private nonisolated static let log = Logger(subsystem: "app.kira.Kira", category: "capture")

    static let deferredDialog = "Saved. Kira will finish logging this payment when you next open it."

    static func handle(_ capture: RawCapture) async -> String {
        do {
            let context = try KiraStore.container().mainContext
            return await handle(capture, in: context)
        } catch {
            log.error("Store unavailable during capture: \(error.localizedDescription, privacy: .public)")
            CaptureJournal.shared.append(capture)
            return deferredDialog
        }
    }

    static func handle(
        _ capture: RawCapture,
        in context: ModelContext,
        journal: CaptureJournal = .shared,
        notify: Bool = true
    ) async -> String {
        do {
            let result = try CapturePipeline().ingest(capture, in: context)
            if notify { await CaptureNotifier.postIfEnabled(for: result) }
            return result.dialog
        } catch {
            log.error("Capture could not be saved: \(error.localizedDescription, privacy: .public)")
            context.rollback()
            journal.append(capture)
            return deferredDialog
        }
    }
}
