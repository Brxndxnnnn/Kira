import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Checks a receipt image before any text recognition runs, and re-encodes it.
///
/// The checks look at the bytes themselves, never at a file name or a declared
/// type. Re-encoding decodes the picture and writes a fresh JPEG with no
/// metadata: location and other EXIF data are dropped, and a file that is only
/// pretending to be an image (a polyglot or a malformed one) never reaches the
/// recogniser.
nonisolated enum ReceiptImagePreflight {
    enum Format: Equatable {
        case jpeg, png, webp, heic
    }

    enum Rejection: Error, Equatable {
        case notAnImage
        case tooLarge(bytes: Int)
        case tooSmall(longEdge: Int)
        case tooBig(longEdge: Int)
        case unreadable

        var message: String {
            switch self {
            case .notAnImage: "That file isn't a photo Kira can read. Use a JPEG, PNG, HEIC or WebP image."
            case .tooLarge: "That photo is over 40 MB. Try a smaller one."
            case .tooSmall: "That photo is too small to read. Take it closer to the receipt."
            case .tooBig: "That photo is too large to read. Try a smaller one."
            case .unreadable: "Kira couldn't open that photo."
            }
        }
    }

    /// Generous on purpose: a 48 MP photo saved as JPEG is often 12–20 MB, and it
    /// is scaled down when re-encoded, so only the pixel size really matters.
    static let maxBytes = 40 * 1024 * 1024
    static let minLongEdge = 200
    static let maxLongEdge = 8192
    /// Larger pictures are scaled down when re-encoded; text recognition gains nothing above this.
    static let encodeLongEdge = 4096

    /// The real format, read from the file's first bytes.
    static func format(of data: Data) -> Format? {
        let bytes = [UInt8](data.prefix(16))
        guard bytes.count >= 12 else { return nil }
        if bytes.starts(with: [0xFF, 0xD8, 0xFF]) { return .jpeg }
        if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { return .png }
        if bytes[0..<4] == [0x52, 0x49, 0x46, 0x46], bytes[8..<12] == [0x57, 0x45, 0x42, 0x50] { return .webp }
        // ISO base media file: a size, then "ftyp", then the brand.
        if bytes[4..<8] == [0x66, 0x74, 0x79, 0x70] {
            let brand = String(decoding: bytes[8..<12], as: UTF8.self)
            if ["heic", "heix", "hevc", "hevx", "heim", "heis", "mif1", "msf1"].contains(brand) { return .heic }
        }
        return nil
    }

    /// Runs every check in order and returns a clean JPEG ready for an extractor.
    static func prepare(_ data: Data) throws(Rejection) -> Data {
        guard format(of: data) != nil else { throw .notAnImage }
        guard data.count <= maxBytes else { throw .tooLarge(bytes: data.count) }

        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options),
              CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, options) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { throw .unreadable }

        let longEdge = max(width, height)
        guard longEdge >= minLongEdge else { throw .tooSmall(longEdge: longEdge) }
        guard longEdge <= maxLongEdge else { throw .tooBig(longEdge: longEdge) }

        // Decoding through a thumbnail applies the EXIF orientation to the pixels,
        // so dropping the metadata afterwards doesn't leave the receipt sideways.
        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(longEdge, encodeLongEdge),
            kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions) else { throw .unreadable }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw .unreadable }
        // Only the pixels go in: no properties are copied from the source.
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw .unreadable }
        return output as Data
    }
}
