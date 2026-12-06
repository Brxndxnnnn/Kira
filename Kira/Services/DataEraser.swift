import Foundation
import SwiftData
import UserNotifications

/// Returns Kira to the state of a fresh install: no expenses, cards or rules,
/// the default categories, default preferences, and nothing left in the
/// capture journal, the export folder or Notification Centre.
///
/// It cannot remove the automation in the Shortcuts app; only the user can.
/// A payment made afterwards is still logged if that automation is left in place.
enum DataEraser {
    static func eraseAll(in context: ModelContext, journal: CaptureJournal = .shared, defaults: UserDefaults = AppSettings.defaults) throws {
        // Deleted one by one rather than with a batch delete, which bypasses the
        // relationship rules between these models.
        try context.fetch(FetchDescriptor<SplitShare>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<Expense>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<MerchantRule>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<Card>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<Category>()).forEach(context.delete)
        try context.save()
        try Seeder.ensureDefaults(in: context)

        journal.clear()
        CSVExporter.removeExportedFiles()
        AppSettings.reset(in: defaults)
        SpendingSnapshotStore.clear(in: defaults)
    }

    /// Removes Kira's notifications, which show merchants and amounts.
    static func clearNotifications() {
        let center = UNUserNotificationCenter.current()
        center.removeAllDeliveredNotifications()
        center.removeAllPendingNotificationRequests()
    }
}
