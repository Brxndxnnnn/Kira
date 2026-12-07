import CoreGraphics
import Foundation
import Vision

/// Reads receipts with Vision's document reader (iOS 26 and later), which reads
/// text more accurately than the plain recogniser.
///
/// Its own guess at the receipt's table is not used: on receipts that print each
/// price at the top of its box (Mufiz) it pairs every price with the line above
/// and merges two items into one. Its lines, with their positions, go through
/// `ReceiptLineBuilder` like any other text.
///
/// The plain recogniser also runs when this reading doesn't add up, and the
/// reading closer to adding up wins. Still entirely on the device.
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
        let reading = ReceiptTextParser.parse(lines: lines)
        guard reading.reconciliationDelta != 0, let other = try? await fallback.extract(imageData: imageData) else {
            return reading
        }
        return ReceiptReconciler.closerToAddingUp(reading, other)
    }

    /// Every line of text with its position, rebuilt into printed rows.
    static func lines(from documents: [DocumentObservation]) -> [String] {
        ReceiptLineBuilder.lines(from: fragments(from: documents))
    }

    static func fragments(from documents: [DocumentObservation]) -> [RecognizedFragment] {
        documents.flatMap { observation in
            observation.document.text.lines.compactMap { line -> RecognizedFragment? in
                guard let candidate = line.topCandidates(1).first else { return nil }
                return RecognizedFragment(text: candidate.string, box: rect(line.boundingBox), confidence: candidate.confidence)
            }
        }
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
