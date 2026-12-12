import Foundation
import UIKit
import PDFKit
import CoreImage.CIFilterBuiltins

enum LabelPaperFormat: String, CaseIterable, Identifiable {
    case a4Grid3x8 = "Planche A4 (3×8)"
    case thermal50x30 = "Thermique 50×30 mm"

    var id: String { rawValue }
}

enum LabelPDFGenerator {
    static func generatePDF(items: [StockItem], format: LabelPaperFormat) -> Data {
        let renderer: UIGraphicsPDFRenderer
        let pageRect: CGRect

        switch format {
        case .a4Grid3x8:
            pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8) // A4 72 dpi
            renderer = UIGraphicsPDFRenderer(bounds: pageRect)
            return renderer.pdfData { ctx in
                let cols = 3
                let rows = 8
                let perPage = cols * rows
                let marginX: CGFloat = 24
                let marginY: CGFloat = 28
                let cellW = (pageRect.width - marginX * 2) / CGFloat(cols)
                let cellH = (pageRect.height - marginY * 2) / CGFloat(rows)

                for (index, item) in items.enumerated() {
                    if index % perPage == 0 { ctx.beginPage() }
                    let localIdx = index % perPage
                    let col = localIdx % cols
                    let row = localIdx / cols
                    let rect = CGRect(
                        x: marginX + CGFloat(col) * cellW + 4,
                        y: marginY + CGFloat(row) * cellH + 4,
                        width: cellW - 8,
                        height: cellH - 8
                    )
                    drawLabel(item: item, in: rect)
                }
            }

        case .thermal50x30:
            // 50mm x 30mm at 72 dpi = 141.7 x 85.0 pt
            pageRect = CGRect(x: 0, y: 0, width: 141.7, height: 85.0)
            renderer = UIGraphicsPDFRenderer(bounds: pageRect)
            return renderer.pdfData { ctx in
                for item in items {
                    ctx.beginPage()
                    drawLabel(item: item, in: pageRect.insetBy(dx: 4, dy: 4))
                }
            }
        }
    }

    private static func drawLabel(item: StockItem, in rect: CGRect) {
        UIColor.systemGray4.setStroke()
        let border = UIBezierPath(roundedRect: rect, cornerRadius: 4)
        border.lineWidth = 0.5
        border.stroke()

        let qrSize = min(rect.height - 10, 52)
        let qrRect = CGRect(x: rect.maxX - qrSize - 4, y: rect.minY + (rect.height - qrSize) / 2, width: qrSize, height: qrSize)
        if let qrImg = makeQRCode(from: "pokevault://item/\(item.id.uuidString)") {
            qrImg.draw(in: qrRect)
        }

        let textMaxW = rect.width - qrSize - 12
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.boldSystemFont(ofSize: 8.5),
            .foregroundColor: UIColor.black
        ]
        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 7),
            .foregroundColor: UIColor.darkGray
        ]
        let priceAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.boldSystemFont(ofSize: 9.5),
            .foregroundColor: UIColor.black
        ]

        let titleRect = CGRect(x: rect.minX + 5, y: rect.minY + 5, width: textMaxW, height: 22)
        (item.name as NSString).draw(in: titleRect, withAttributes: titleAttrs)

        let meta = "\(item.setName) \(item.cardNumber.map { "#\($0)" } ?? "") • \(item.condition.code) • \(item.storageLocation)"
        let metaRect = CGRect(x: rect.minX + 5, y: rect.minY + 28, width: textMaxW, height: 20)
        (meta as NSString).draw(in: metaRect, withAttributes: subAttrs)

        let priceRect = CGRect(x: rect.minX + 5, y: rect.maxY - 18, width: textMaxW, height: 14)
        (item.effectiveSalePriceUnit.formattedEUR() as NSString).draw(in: priceRect, withAttributes: priceAttrs)
    }

    private static func makeQRCode(from string: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 6, y: 6))
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
