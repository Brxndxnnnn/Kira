import Foundation
import OSLog
import SwiftData

/// Entry point used by App Intents: run the pipeline against the shared store,
/// update the widget, confirm with a notification and a Live Activity, and hand
/// back the dialog text. It never throws:
/// if the store is unavailable the capture goes to the journal instead.
enum CaptureCoordinator {
    private nonisolated static let log = Logger(subsystem: "sg.kiraapp.Kira", category: "capture")

    static let deferredDialog = "Saved. Kira will finish logging this payment when you next open it."
    static let ignoredDialog = "Not a payment, so Kira left it alone."

    /// For the Notification automation: reads the notification and logs it if it's
    /// a payment. Most notifications from these apps aren't, and those never open the store.
    static func handle(_ notification: PaymentNotification, now: Date = .now) async -> String {
        let reading = NotificationReader.read(notification, now: now)
        guard let capture = RawCapture(reading, from: notification, receivedAt: now) else {
            log.info("Notification ignored: not a payment")
            return ignoredDialog
        }
        return await handle(capture)
    }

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
                if result.expense.isReceived {
                    // Money in gets a plain notification: the payment card and Live
                    // Activity are about spending and this month's total.
                    await CaptureNotifier.postIfEnabled(for: result)
                } else {
                    let summary = PaymentSummary(result: result, snapshot: snapshot)
                    await CaptureNotifier.postIfEnabled(for: result, summary: summary)
                    if result.outcome != .duplicate { await PaymentActivity.show(summary) }
                }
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
