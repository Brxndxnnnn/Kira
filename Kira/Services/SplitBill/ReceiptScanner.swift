import Foundation
import OSLog
import SwiftData

/// Runs one receipt photo through preflight, extraction and the checks, then
/// saves the bill. Every failure comes back as a reason the screen can show
/// next to a manual-entry button; nothing is guessed.
///
/// The photo is only ever held in memory: it is never written to disk, so
/// there is nothing to delete afterwards.
struct ReceiptScanner {
    enum Outcome {
        case created(SplitBill)
        /// The photo failed a check before any recognition ran.
        case rejected(String)
        /// Recognition ran but produced nothing usable.
        case failed(String)
    }

    var extractor: any ReceiptExtractor = ReceiptExtractors.best()

    private static let log = Logger(subsystem: "app.kira.Kira", category: "receipt")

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
            Self.log.info("receipt read lines=\(raw.lines.count) items=\(raw.items.count) ms=\(elapsed.components.seconds * 1000 + elapsed.components.attoseconds / 1_000_000_000_000_000)")
            return .read(raw, image: prepared)
        } catch {
            Self.log.error("receipt extraction failed: \(String(describing: error), privacy: .public)")
            return .failed("Kira couldn't read that receipt. Try a sharper, flatter photo, or enter the items yourself.")
        }
    }

    /// Saves a read (and possibly corrected) receipt as a bill for `expense`.
    @discardableResult
    func save(_ raw: RawExtraction, for expense: Expense, in context: ModelContext) -> SplitBill {
        let cleaned = raw.sanitized()
        let bill = SplitBillEditor.makeBill(
            for: expense, from: cleaned, itemCountBeforeSanitising: raw.items.count, in: context
        )
        // Counts and codes only: never item names, amounts or image bytes.
        Self.log.info("""
            receipt saved status=\(bill.statusRaw, privacy: .public) \
            items=\(cleaned.items.count) charges=\(cleaned.charges.count) \
            warnings=\(bill.warningCodes.joined(separator: ","), privacy: .public)
            """)
        return bill
    }

    /// Reads and saves in one go, without the check-the-scan step.
    func scan(_ imageData: Data, for expense: Expense, in context: ModelContext) async -> Outcome {
        switch await read(imageData) {
        case .read(let raw, _): .created(save(raw, for: expense, in: context))
        case .rejected(let reason): .rejected(reason)
        case .failed(let reason): .failed(reason)
        }
    }
}
