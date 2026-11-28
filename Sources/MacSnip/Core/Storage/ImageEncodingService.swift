import CoreGraphics
import Foundation
import ImageIO

/// A CGImage plus capture metadata. CGImage is immutable, so sharing it across tasks is safe.
struct CapturedImage: @unchecked Sendable {
    let image: CGImage
    let mode: CaptureMode
    let displayID: UInt32
    let date: Date
    var width: Int { image.width }
    var height: Int { image.height }
}

protocol ImageEncoding: Sendable {
    func encode(_ image: CGImage, format: ImageFormat, jpegQuality: Double) throws -> Data
    func supports(_ format: ImageFormat) -> Bool
}

struct ImageEncodingService: ImageEncoding {
    func supports(_ format: ImageFormat) -> Bool {
        let ids = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
        return ids.contains(format.utiIdentifier)
    }

    func encode(_ image: CGImage, format: ImageFormat, jpegQuality: Double) throws -> Data {
        // Fall back to PNG when HEIC is not available on this machine.
        let effective: ImageFormat = supports(format) ? format : .png
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, effective.utiIdentifier as CFString, 1, nil) else {
            throw StorageError.encodingFailed
        }
        var props: [CFString: Any] = [:]
        switch effective {
        case .jpeg, .heic: props[kCGImageDestinationLossyCompressionQuality] = jpegQuality
        case .tiff: props[kCGImagePropertyTIFFDictionary] = [kCGImagePropertyTIFFCompression: 5] // LZW
        case .png: break
        }
        // Keep the source color profile: the CGImage's color space is embedded by ImageIO.
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw StorageError.encodingFailed }
        return data as Data
    }
}
