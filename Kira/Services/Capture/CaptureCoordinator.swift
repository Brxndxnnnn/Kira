import Foundation
import OSLog
import SwiftData

/// Entry point used by App Intents: run the pipeline against the shared store,
/// update the widget, confirm with a notification and a Live Activity, and hand
/// back the dialog text. It never throws:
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
        notify: Bool = true // also covers the widget refresh and the Live Activity
    ) async -> String {
        do {
            let result = try CapturePipeline().ingest(capture, in: context)
            if notify {
                let snapshot = SpendingSnapshotWriter.refresh(from: context)
                let summary = PaymentSummary(result: result, snapshot: snapshot)
                await CaptureNotifier.postIfEnabled(for: result, summary: summary)
                if result.outcome != .duplicate { await PaymentActivity.show(summary) }
            }
            return result.dialog
        } catch {
            log.error("Capture could not be saved: \(error.localizedDescription, privacy: .public)")
            context.rollback()
            journal.append(capture)
            return deferredDialog
        }
    }
}
