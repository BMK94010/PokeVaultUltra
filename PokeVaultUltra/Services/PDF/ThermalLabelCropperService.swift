import Foundation
import PDFKit
import UIKit

enum ThermalCarrierPreset: String, CaseIterable, Identifiable {
    case autoTight = "Auto (Encre)"
    case mondialRelay = "Mondial Relay"
    case shop2Shop = "Shop2Shop"
    case vintedGo = "Vinted Go"
    case colissimo = "Colissimo"
    case relaisColis = "Relais Colis"

    var id: String { rawValue }

    /// Normalized crop box (origin top-left: x, y, width, height in 0...1) isolating ONLY the shipping label on standard Vinted A4 PDFs.
    var normalizedTopLeftCrop: CGRect {
        switch self {
        case .autoTight:
            return CGRect(x: 0.02, y: 0.02, width: 0.96, height: 0.52)
        case .mondialRelay:
            // Standard Vinted Mondial Relay A4: label occupies top-left half (excludes bottom folding/cutting instructions)
            return CGRect(x: 0.03, y: 0.03, width: 0.48, height: 0.48)
        case .shop2Shop:
            // Chronopost Shop2Shop A4: label occupies top-right or top half
            return CGRect(x: 0.04, y: 0.03, width: 0.92, height: 0.47)
        case .vintedGo:
            // Vinted Go / UPS A4: shipping label in top half
            return CGRect(x: 0.04, y: 0.03, width: 0.50, height: 0.49)
        case .colissimo:
            // Colissimo / La Poste A4: label occupies top-left / top half
            return CGRect(x: 0.03, y: 0.03, width: 0.50, height: 0.48)
        case .relaisColis:
            // Relais Colis A4: shipping label in top half
            return CGRect(x: 0.04, y: 0.03, width: 0.92, height: 0.46)
        }
    }

    var defaultRotate90: Bool {
        switch self {
        case .shop2Shop, .relaisColis: return true
        default: return false
        }
    }
}

struct ThermalCropAdjustments: Equatable {
    var topTrim: CGFloat = 0
    var bottomTrim: CGFloat = 0
    var leftTrim: CGFloat = 0
    var rightTrim: CGFloat = 0
    var rotate90: Bool = false
}

enum ThermalLabelCropperService {
    /// Standard 100×150 mm (4×6 in) thermal printer page size in PDF points (72 pt/in)
    static let thermalPageSize = CGSize(width: 288, height: 432)

    /// Crops every page of a Vinted A4 PDF down to ONLY the shipping label and outputs a crisp 100×150 mm thermal PDF.
    /// Auto-detects the carrier from the PDF text content (Mondial Relay, Shop2Shop, Vinted Go, Colissimo, Relais Colis).
    static func detectCarrier(from sourceData: Data) -> ThermalCarrierPreset? {
        guard let doc = PDFDocument(data: sourceData),
              let text = doc.string?.lowercased() else { return nil }
        if text.contains("mondial relay") || text.contains("point relais") { return .mondialRelay }
        if text.contains("shop2shop") || text.contains("chronopost") { return .shop2Shop }
        if text.contains("vinted go") { return .vintedGo }
        if text.contains("colissimo") || text.contains("la poste") { return .colissimo }
        if text.contains("relais colis") { return .relaisColis }
        return nil
    }

    static func cropPDFToThermal(
        sourceData: Data,
        preset: ThermalCarrierPreset,
        adjustments: ThermalCropAdjustments
    ) -> Data? {
        guard let document = PDFDocument(data: sourceData), document.pageCount > 0 else {
            return nil
        }

        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: thermalPageSize))
        return renderer.pdfData { ctx in
            for idx in 0..<document.pageCount {
                guard let page = document.page(at: idx),
                      let labelImage = renderCroppedLabelImage(page: page, preset: preset, adjustments: adjustments) else {
                    continue
                }
                ctx.beginPage()
                UIColor.white.setFill()
                ctx.fill(CGRect(origin: .zero, size: thermalPageSize))

                let margin: CGFloat = 6
                let targetRect = CGRect(
                    x: margin,
                    y: margin,
                    width: thermalPageSize.width - margin * 2,
                    height: thermalPageSize.height - margin * 2
                )
                let fitted = aspectFitRect(for: labelImage.size, inside: targetRect)
                labelImage.draw(in: fitted)
            }
        }
    }

    static func previewImage(
        sourceData: Data,
        pageIndex: Int = 0,
        preset: ThermalCarrierPreset,
        adjustments: ThermalCropAdjustments
    ) -> UIImage? {
        guard let document = PDFDocument(data: sourceData),
              let page = document.page(at: min(max(0, pageIndex), max(0, document.pageCount - 1))) else {
            return nil
        }
        return renderCroppedLabelImage(page: page, preset: preset, adjustments: adjustments)
    }

    private static func renderCroppedLabelImage(
        page: PDFPage,
        preset: ThermalCarrierPreset,
        adjustments: ThermalCropAdjustments
    ) -> UIImage? {
        let bounds = page.bounds(for: .mediaBox)
        let dpiScale: CGFloat = 3.0 // 216+ DPI crisp barcodes for thermal printing
        let fullSize = CGSize(width: bounds.width * dpiScale, height: bounds.height * dpiScale)

        let fullRenderer = UIGraphicsImageRenderer(size: fullSize)
        let fullImage = fullRenderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: fullSize))
            ctx.cgContext.translateBy(x: 0, y: fullSize.height)
            ctx.cgContext.scaleBy(x: dpiScale, y: -dpiScale)
            page.draw(with: .mediaBox, to: ctx.cgContext)
        }

        guard let cgFull = fullImage.cgImage else { return nil }
        let baseNorm = preset.normalizedTopLeftCrop

        let x = min(0.85, max(0.0, baseNorm.origin.x + adjustments.leftTrim))
        let y = min(0.85, max(0.0, baseNorm.origin.y + adjustments.topTrim))
        let w = max(0.10, min(1.0 - x, baseNorm.width - adjustments.leftTrim - adjustments.rightTrim))
        let h = max(0.10, min(1.0 - y, baseNorm.height - adjustments.topTrim - adjustments.bottomTrim))

        let cropPixels = CGRect(
            x: x * CGFloat(cgFull.width),
            y: y * CGFloat(cgFull.height),
            width: w * CGFloat(cgFull.width),
            height: h * CGFloat(cgFull.height)
        ).integral

        guard let croppedCG = cgFull.cropping(to: cropPixels) else { return fullImage }
        let tightenedCG = (preset == .autoTight) ? (tightInkBoundingCrop(croppedCG) ?? croppedCG) : croppedCG

        var result = UIImage(cgImage: tightenedCG)
        if adjustments.rotate90 {
            result = rotateImage90(result)
        }
        return result
    }

    /// Scans pixels to trim excess white margins around the shipping label (keeps only ink: barcodes & addresses).
    private static func tightInkBoundingCrop(_ cgImage: CGImage) -> CGImage? {
        let width = cgImage.width
        let height = cgImage.height
        guard width > 20, height > 20 else { return nil }

        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        var raw = [UInt8](repeating: 255, count: height * bytesPerRow)

        guard let ctx = CGContext(
            data: &raw,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        var minX = width, minY = height, maxX = 0, maxY = 0
        let step = 2
        for y in stride(from: 0, to: height, by: step) {
            for x in stride(from: 0, to: width, by: step) {
                let offset = y * bytesPerRow + x * bytesPerPixel
                let r = raw[offset], g = raw[offset + 1], b = raw[offset + 2]
                if r < 235 || g < 235 || b < 235 {
                    if x < minX { minX = x }
                    if x > maxX { maxX = x }
                    if y < minY { minY = y }
                    if y > maxY { maxY = y }
                }
            }
        }

        guard maxX > minX + 10, maxY > minY + 10 else { return nil }
        let pad = 12
        let tightRect = CGRect(
            x: max(0, minX - pad),
            y: max(0, minY - pad),
            width: min(width - max(0, minX - pad), (maxX - minX) + pad * 2),
            height: min(height - max(0, minY - pad), (maxY - minY) + pad * 2)
        )
        return cgImage.cropping(to: tightRect)
    }

    private static func rotateImage90(_ image: UIImage) -> UIImage {
        let newSize = CGSize(width: image.size.height, height: image.size.width)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { ctx in
            ctx.cgContext.translateBy(x: newSize.width / 2, y: newSize.height / 2)
            ctx.cgContext.rotate(by: .pi / 2)
            image.draw(in: CGRect(x: -image.size.width / 2, y: -image.size.height / 2, width: image.size.width, height: image.size.height))
        }
    }

    private static func aspectFitRect(for imageSize: CGSize, inside container: CGRect) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return container }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(
            x: container.midX - w / 2,
            y: container.midY - h / 2,
            width: w,
            height: h
        )
    }
}
