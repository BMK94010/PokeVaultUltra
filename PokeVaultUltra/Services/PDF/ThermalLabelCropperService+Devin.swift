import PDFKit
import UIKit

extension ThermalLabelCropperService {
    /// One small JPEG per page, sent to Devin so it can locate the label.
    static func pageJPEGs(sourceData: Data, maxDimension: CGFloat = 1024) -> [Data] {
        guard let document = PDFDocument(data: sourceData) else { return [] }
        return (0..<document.pageCount).compactMap { index in
            guard let page = document.page(at: index) else { return nil }
            let bounds = page.bounds(for: .mediaBox)
            let scale = maxDimension / max(bounds.width, bounds.height, 1)
            return render(page: page, scale: scale).jpegData(compressionQuality: 0.6)
        }
    }

    /// Crops each page with Devin's box; a page without box uses the carrier preset.
    static func cropPDFToThermal(sourceData: Data, boxes: [DevinLabelBox?], fallbackPreset: ThermalCarrierPreset,
                                 adjustments: ThermalCropAdjustments) -> Data? {
        guard let document = PDFDocument(data: sourceData), document.pageCount > 0 else { return nil }
        var labels: [UIImage] = []
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            if index < boxes.count, let box = boxes[index], let image = crop(page: page, box: box) {
                labels.append(image)
            } else if let image = previewImage(sourceData: sourceData, pageIndex: index, preset: fallbackPreset, adjustments: adjustments) {
                labels.append(image)
            }
        }
        guard !labels.isEmpty else { return nil }
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: thermalPageSize))
        return renderer.pdfData { context in
            for label in labels {
                context.beginPage()
                UIColor.white.setFill()
                context.fill(CGRect(origin: .zero, size: thermalPageSize))
                let target = CGRect(origin: .zero, size: thermalPageSize).insetBy(dx: 6, dy: 6)
                label.draw(in: aspectFitRect(for: label.size, inside: target))
            }
        }
    }

    static func crop(page: PDFPage, box: DevinLabelBox) -> UIImage? {
        let full = render(page: page, scale: 3)
        guard let cgImage = full.cgImage else { return nil }
        let pixels = CGRect(x: box.rect.minX * CGFloat(cgImage.width), y: box.rect.minY * CGFloat(cgImage.height),
                            width: box.rect.width * CGFloat(cgImage.width), height: box.rect.height * CGFloat(cgImage.height)).integral
        guard let cropped = cgImage.cropping(to: pixels) else { return nil }
        var image = UIImage(cgImage: cropped)
        for _ in 0..<(box.rotation / 90) { image = rotateImage90(image) }
        // The printed label is always 100 wide × 150 high.
        if image.size.width > image.size.height { image = rotateImage90(image) }
        return image
    }

    private static func render(page: PDFPage, scale: CGFloat) -> UIImage {
        let bounds = page.bounds(for: .mediaBox)
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            context.cgContext.translateBy(x: 0, y: size.height)
            context.cgContext.scaleBy(x: scale, y: -scale)
            page.draw(with: .mediaBox, to: context.cgContext)
        }
    }
}
