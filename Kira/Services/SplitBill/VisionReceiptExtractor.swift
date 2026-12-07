import Foundation
import Vision

/// Reads receipts on the device with Apple's text recognition. Nothing leaves
/// the phone, so there is no API key, no network call and no per-scan cost.
nonisolated struct VisionReceiptExtractor: ReceiptExtractor {
    func extract(imageData: Data) async throws -> RawExtraction {
        let fragments = try await Task.detached(priority: .userInitiated) {
            try Self.recognize(imageData)
        }.value
        guard !fragments.isEmpty else { throw ReceiptExtractionError.noText }
        return ReceiptTextParser.parse(lines: ReceiptLineBuilder.lines(from: fragments))
    }

    /// Languages found on receipts in Singapore and nearby, English first. Only the
    /// ones this device's Vision supports are used (Tamil, for one, isn't available).
    static let preferredLanguages = [
        "en-US", "zh-Hans", "zh-Hant", "ms-MY", "id-ID", "ja-JP", "ko-KR", "th-TH", "vi-VN",
    ]

    private static func recognize(_ imageData: Data) throws -> [RecognizedFragment] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        // Language correction "fixes" prices and codes into words; receipts read better without it.
        request.usesLanguageCorrection = false
        // Without this Vision reads everything as English, which turns Chinese and other
        // scripts into gibberish. Each line is matched to the language it looks like.
        request.automaticallyDetectsLanguage = true
        let supported = (try? request.supportedRecognitionLanguages()) ?? []
        let wanted = preferredLanguages.filter(supported.contains)
        if !wanted.isEmpty { request.recognitionLanguages = wanted }
        let handler = VNImageRequestHandler(data: imageData, options: [:])
        do {
            try handler.perform([request])
        } catch {
            // Some Vision versions refuse certain language mixes; English alone always works.
            request.recognitionLanguages = ["en-US"]
            do {
                try VNImageRequestHandler(data: imageData, options: [:]).perform([request])
            } catch {
                throw ReceiptExtractionError.unreadableImage
            }
        }
        return (request.results ?? []).compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            return RecognizedFragment(text: candidate.string, box: observation.boundingBox, confidence: candidate.confidence)
        }
    }
}
