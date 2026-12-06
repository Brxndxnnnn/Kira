import Foundation
import OSLog
import SwiftData

/// Owns the SwiftData stack. The store lives in the App Group container so that
/// widgets and extensions added later can open the same file.
enum KiraStore {
    nonisolated static let appGroupID = KiraShared.appGroupID

    private nonisolated static let log = Logger(subsystem: "app.kira.Kira", category: "store")

    static var schema: Schema {
        Schema([
            Expense.self, Category.self, MerchantRule.self, Card.self,
            SplitBill.self, SplitBillItem.self, SplitBillCharge.self, SplitBillParticipant.self,
        ])
    }

    /// Opened once per process and reused by the UI and by App Intents.
    private static let opened: Result<ModelContainer, Error> = Result {
        let container = try makeContainer()
        try Seeder.ensureDefaults(in: container.mainContext)
        return container
    }

    /// The single on-disk container. Throws instead of crashing, so a capture
    /// arriving while the store is unusable can be journaled rather than lost.
    static func container() throws -> ModelContainer {
        try opened.get()
    }

    /// The container for the UI, which cannot run without it.
    static var shared: ModelContainer {
        do {
            return try container()
        } catch {
            fatalError("Kira could not open its data store: \(error)")
        }
    }

    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let configuration: ModelConfiguration
        if inMemory {
            // A unique name keeps separate in-memory containers fully isolated.
            configuration = ModelConfiguration(UUID().uuidString, schema: schema, isStoredInMemoryOnly: true)
        } else {
            configuration = ModelConfiguration(schema: schema, url: storeURL())
        }
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    nonisolated static func storeURL() -> URL {
        let fileManager = FileManager.default
        let directory: URL
        if let group = fileManager.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            directory = group.appending(path: "Library/Application Support", directoryHint: .isDirectory)
        } else {
            // Only reachable if the App Group entitlement is missing from the build.
            log.error("App Group container unavailable; falling back to the app sandbox.")
            directory = URL.applicationSupportDirectory
        }
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appending(path: "Kira.store")
    }
}
