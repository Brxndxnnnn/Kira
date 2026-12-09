import Foundation
import OSLog
import SwiftData

/// Last line of defence for "never lose a transaction". If a capture cannot be
/// saved to the store (it failed to open, or the save threw), the raw capture
/// is appended to a plain file next to the store and replayed through the
/// pipeline the next time the app starts.
nonisolated struct CaptureJournal: Sendable {
    let fileURL: URL

    private static let log = Logger(subsystem: "sg.kiraapp.Kira", category: "capture")

    static var shared: CaptureJournal {
        CaptureJournal(fileURL: KiraStore.storeURL().deletingLastPathComponent().appending(path: "pending-captures.jsonl"))
    }

    /// Appends one capture as a line of JSON. Returns false only if even this fails.
    @discardableResult
    func append(_ capture: RawCapture) -> Bool {
        do {
            var line = try JSONEncoder().encode(capture)
            line.append(0x0A)
            if let handle = try? FileHandle(forWritingTo: fileURL) {
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: line)
            } else {
                try line.write(to: fileURL, options: .atomic)
            }
            return true
        } catch {
            Self.log.fault("Could not journal a capture: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    func pending() -> [RawCapture] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        let decoder = JSONDecoder()
        return data.split(separator: 0x0A).compactMap { try? decoder.decode(RawCapture.self, from: $0) }
    }

    /// Discards everything waiting in the journal. Used by Erase All Data.
    func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    /// Replays journaled captures into the store. Captures that still fail stay in the journal.
    /// Returns how many were saved.
    @MainActor @discardableResult
    func drain(into context: ModelContext, pipeline: CapturePipeline = CapturePipeline()) -> Int {
        let captures = pending()
        guard !captures.isEmpty else { return 0 }

        var failed: [RawCapture] = []
        for capture in captures {
            do {
                try pipeline.ingest(capture, in: context)
            } catch {
                failed.append(capture)
            }
        }
        try? FileManager.default.removeItem(at: fileURL)
        failed.forEach { append($0) }
        return captures.count - failed.count
    }
}
