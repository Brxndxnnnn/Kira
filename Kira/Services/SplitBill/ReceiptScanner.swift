import Foundation
import OSLog

/// Runs one receipt photo through preflight and extraction. Every failure comes
/// back as a reason the screen can show; nothing is guessed. Saves nothing: the
/// checked items go to the Split Bill sheet, which saves only the shares.
///
/// The photo is only ever held in memory: it is never written to disk, so
/// there is nothing to delete afterwards.
struct ReceiptScanner {
    var extractor: any ReceiptExtractor = ReceiptExtractors.best()

    private static let log = Logger(subsystem: "sg.kiraapp.Kira", category: "receipt")

    enum ReadOutcome {
        /// The receipt was read; nothing is saved until the user confirms it.
        /// `image` is the cleaned JPEG, kept in memory for the check-the-scan screen.
        case read(RawExtraction, image: Data)
        case rejected(String)
        case failed(String)
    }

    /// Preflight and extraction only. Saves nothing.
    func read(_ imageData: Data) async -> ReadOutcome {
        let started = ContinuousClock.now
        let prepared: Data
        do {
            prepared = try ReceiptImagePreflight.prepare(imageData)
        } catch {
            Self.log.notice("receipt rejected before extraction: \(String(describing: error), privacy: .public)")
            return .rejected(error.message)
        }
        do {
            let raw = try await extractor.extract(imageData: prepared)
            let elapsed = ContinuousClock.now - started
            // Shapes and counts only, never names, amounts bought or the image: enough to
            // see which readings are winning and how often receipts fail to add up.
            let included = raw.lines.filter { $0.kind == .includedCharge }.count
            let delta = raw.reconciliationDelta.map { "\($0)" } ?? "none"
            Self.log.info("""
                receipt read lines=\(raw.lines.count) items=\(raw.items.count) \
                convention=\(raw.priceConvention.rawValue, privacy: .public) included_tax=\(included) \
                delta=\(delta, privacy: .public) printed_count=\(raw.printedItemCount ?? -1) \
                ms=\(elapsed.components.seconds * 1000 + elapsed.components.attoseconds / 1_000_000_000_000_000)
                """)
            return .read(raw, image: prepared)
        } catch {
            Self.log.error("receipt extraction failed: \(String(describing: error), privacy: .public)")
            return .failed("Kira couldn't read that receipt. Try a sharper, flatter photo, or enter the items yourself.")
        }
    }
}
