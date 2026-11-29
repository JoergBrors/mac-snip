import CoreGraphics
import CoreImage
import CoreText
import Foundation
import Vision

/// A recognized line with its position as fractions of the page, origin bottom left.
struct PDFTextLine: Equatable, Sendable {
    var text: String
    var box: CGRect
}

/// On-device clean-up of scanned pages and creation of searchable PDF files.
enum DocumentProcessor {
    /// Cuts out and straightens a sheet that clearly lies on a larger background; otherwise unchanged.
    static func straightened(_ image: CGImage) -> CGImage {
        let request = VNDetectDocumentSegmentationRequest()
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        guard let found = request.results?.first, found.confidence > 0.8 else { return image }
        let area = found.boundingBox.width * found.boundingBox.height
        guard area > 0.15, area < 0.95 else { return image }
        let size = CGSize(width: image.width, height: image.height)
        func point(_ p: CGPoint) -> CIVector { CIVector(x: p.x * size.width, y: p.y * size.height) }
        let corrected = CIImage(cgImage: image).applyingFilter("CIPerspectiveCorrection", parameters: [
            "inputTopLeft": point(found.topLeft), "inputTopRight": point(found.topRight),
            "inputBottomLeft": point(found.bottomLeft), "inputBottomRight": point(found.bottomRight),
        ])
        return CIContext().createCGImage(corrected, from: corrected.extent) ?? image
    }

    static func process(_ page: ScannedPage, straighten: Bool, rotate: Bool) -> ScannedPage {
        var result = page
        var image = page.box.image
        if straighten { image = straightened(image) }
        if rotate {
            let turns = Orientation.detect(image)
            if turns != 0, let turned = Orientation.rotated(image, turns: turns) { image = turned }
        }
        result.box = ImageBox(image: image)
        return result
    }

    static func recognize(_ image: CGImage) -> [PDFTextLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        return (request.results ?? []).compactMap { observation in
            observation.topCandidates(1).first.map { PDFTextLine(text: $0.string, box: observation.boundingBox) }
        }
    }

    /// One PDF page per image, in the scanned size, with invisible text behind which the picture can be searched.
    static func searchablePDF(_ pages: [(page: ScannedPage, lines: [PDFTextLine])]) -> Data? {
        let data = NSMutableData()
        guard !pages.isEmpty, let consumer = CGDataConsumer(data: data),
              let context = CGContext(consumer: consumer, mediaBox: nil, nil) else { return nil }
        for (page, lines) in pages {
            let dpi = CGFloat(max(page.dpi, 1))
            var media = CGRect(x: 0, y: 0, width: CGFloat(page.box.image.width) * 72 / dpi,
                               height: CGFloat(page.box.image.height) * 72 / dpi)
            let info = [kCGPDFContextMediaBox as String: Data(bytes: &media, count: MemoryLayout<CGRect>.size)]
            context.beginPDFPage(info as CFDictionary)
            context.draw(page.box.image, in: media)
            context.setTextDrawingMode(.invisible)
            for line in lines {
                let box = CGRect(x: line.box.minX * media.width, y: line.box.minY * media.height,
                                 width: line.box.width * media.width, height: line.box.height * media.height)
                let font = CTFontCreateWithName("Helvetica" as CFString, max(box.height * 0.8, 1), nil)
                let text = NSAttributedString(string: line.text, attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): font])
                let typeset = CTLineCreateWithAttributedString(text)
                let width = CGFloat(CTLineGetTypographicBounds(typeset, nil, nil, nil))
                guard width > 0 else { continue }
                context.saveGState()
                context.translateBy(x: box.minX, y: box.minY + box.height * 0.2)
                context.scaleBy(x: box.width / width, y: 1) // as wide as the printed line
                context.textPosition = .zero
                CTLineDraw(typeset, context)
                context.restoreGState()
            }
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }
}
