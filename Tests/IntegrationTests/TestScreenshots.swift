import AppKit
import XCTest

/// Stores images as XCTest attachments and, when MACSNIP_SCREENSHOTS is set, as PNG files.
@MainActor
extension XCTestCase {
    func record(_ image: CGImage, _ name: String) {
        guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            return XCTFail("screenshot \(name) could not be encoded")
        }
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let folder = ProcessInfo.processInfo.environment["MACSNIP_SCREENSHOTS"] else { return }
        let url = URL(fileURLWithPath: folder).appendingPathComponent("\(name).png")
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try png.write(to: url)
        } catch { XCTFail("screenshot \(name) not written: \(error)") }
    }
}
