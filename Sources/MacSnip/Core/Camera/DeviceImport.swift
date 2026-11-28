import AppKit
import CoreGraphics
import ImageIO

/// Turns what "Import from iPhone or iPad" puts on the pasteboard (photos or scanned PDF documents) into images.
enum DeviceImport {
    static let maximumBytes = 50 * 1024 * 1024
    static let maximumPages = 50
    static let maximumEdge = 4000
    static let acceptedTypes: [NSPasteboard.PasteboardType] = [.pdf, .png, .tiff,
        NSPasteboard.PasteboardType("public.jpeg"), NSPasteboard.PasteboardType("public.heic")]

    static func images(from pasteboard: NSPasteboard) -> [ImageBox] {
        if let pdf = pasteboard.data(forType: .pdf) { return pages(ofPDF: pdf) }
        for type in acceptedTypes {
            if let data = pasteboard.data(forType: type), data.count <= maximumBytes,
               let box = ImageBox.decode(data) { return [box] }
        }
        return []
    }

    /// Every page as an image at about 200 dpi.
    static func pages(ofPDF data: Data) -> [ImageBox] {
        guard data.count <= maximumBytes, let provider = CGDataProvider(data: data as CFData),
              let document = CGPDFDocument(provider), document.numberOfPages > 0 else { return [] }
        return (1...min(document.numberOfPages, maximumPages)).compactMap { number in
            guard let page = document.page(at: number) else { return nil }
            let box = page.getBoxRect(.cropBox)
            let sideways = page.rotationAngle % 180 != 0
            let size = sideways ? CGSize(width: box.height, height: box.width) : box.size
            guard size.width > 0, size.height > 0 else { return nil }
            let scale = min(200.0 / 72.0, CGFloat(maximumEdge) / max(size.width, size.height))
            let width = max(Int(size.width * scale), 1), height = max(Int(size.height * scale), 1)
            guard let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.scaleBy(x: scale, y: scale)
            // Applies the crop box and the page rotation.
            context.concatenate(page.getDrawingTransform(.cropBox, rect: CGRect(origin: .zero, size: size),
                                                         rotate: 0, preserveAspectRatio: true))
            context.drawPDFPage(page)
            return context.makeImage().map { ImageBox(image: $0) }
        }
    }
}
