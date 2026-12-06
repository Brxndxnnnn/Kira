import CoreGraphics
import Foundation
import Vision

/// Reads receipts with Vision's document reader (iOS 26 and later), which sees a
/// page's structure rather than loose pieces of text. When a receipt is laid out
/// as a table, each row comes back with its cells (name | qty | price) already
/// together, which is where the plain text reader most often goes wrong.
///
/// Still entirely on the device: no network, no key, no cost. Falls back to
/// `VisionReceiptExtractor` if the document reader fails or finds nothing.
@available(iOS 26.0, *)
nonisolated struct DocumentReceiptExtractor: ReceiptExtractor {
    var fallback: any ReceiptExtractor = VisionReceiptExtractor()

    func extract(imageData: Data) async throws -> RawExtraction {
        var request = RecognizeDocumentsRequest()
        // Language correction "fixes" prices and codes into words.
        request.textRecognitionOptions.useLanguageCorrection = false
        request.textRecognitionOptions.automaticallyDetectLanguage = true
        let supported = request.supportedRecognitionLanguages
        let wanted = VisionReceiptExtractor.preferredLanguages
            .map { Locale.Language(identifier: $0) }
            .filter(supported.contains)
        if !wanted.isEmpty { request.textRecognitionOptions.recognitionLanguages = wanted }

        guard let documents = try? await request.perform(on: imageData) else {
            return try await fallback.extract(imageData: imageData)
        }
        let lines = Self.lines(from: documents)
        guard !lines.isEmpty else { return try await fallback.extract(imageData: imageData) }
        return ReceiptTextParser.parse(lines: lines)
    }

    /// Table rows as single lines, plus every other line of text, in printed order.
    static func lines(from documents: [DocumentObservation]) -> [String] {
        var positioned: [(text: String, midY: CGFloat)] = []
        for observation in documents {
            let document = observation.document
            let tableBoxes = document.tables.map { rect($0.boundingRegion.boundingBox) }
            for table in document.tables {
                for row in table.rows {
                    let cells = row
                        .map { $0.content.text.transcript.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces) }
                        .filter { !$0.isEmpty }
                    guard !cells.isEmpty else { continue }
                    let heights = row.map { rect($0.content.boundingRegion.boundingBox).midY }
                    positioned.append((cells.joined(separator: "  "), heights.reduce(0, +) / CGFloat(heights.count)))
                }
            }
            // Everything outside the tables (header, totals printed below them, footer).
            let fragments = document.text.lines.compactMap { line -> RecognizedFragment? in
                let box = rect(line.boundingBox)
                if tableBoxes.contains(where: { $0.contains(CGPoint(x: box.midX, y: box.midY)) }) { return nil }
                guard let candidate = line.topCandidates(1).first else { return nil }
                return RecognizedFragment(text: candidate.string, box: box, confidence: candidate.confidence)
            }
            positioned += ReceiptLineBuilder.positionedLines(from: fragments)
        }
        return positioned.sorted { $0.midY > $1.midY }.map(\.text)
    }

    private static func rect(_ normalized: NormalizedRect) -> CGRect {
        CGRect(origin: normalized.origin, size: CGSize(width: normalized.width, height: normalized.height))
    }
}

/// The best reader this iPhone has.
nonisolated enum ReceiptExtractors {
    static func best() -> any ReceiptExtractor {
        if #available(iOS 26.0, *) {
            DocumentReceiptExtractor()
        } else {
            VisionReceiptExtractor()
        }
    }
}
