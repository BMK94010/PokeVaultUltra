import CoreImage.CIFilterBuiltins
import PDFKit
import UIKit

/// Ready-made 100 × 150 mm portrait labels (800 × 1200 dots) for the Bluetooth thermal printer.
enum ThermalLabelTemplates {
    static let size = CGSize(width: ThermalPrinterCommands.labelWidthDots, height: ThermalPrinterCommands.labelHeightDots)
    private static let margin: CGFloat = 48

    /// Renders every PDF page at thermal resolution, keeping its own aspect (the raster step rotates landscape pages).
    static func pageImages(fromPDF data: Data) -> [UIImage] {
        guard let document = PDFDocument(data: data) else { return [] }
        return (0..<document.pageCount).compactMap { index in
            guard let page = document.page(at: index) else { return nil }
            let bounds = page.bounds(for: .mediaBox)
            guard bounds.width > 0, bounds.height > 0 else { return nil }
            let scale = size.height / max(bounds.width, bounds.height)
            let canvas = CGSize(width: bounds.width * scale, height: bounds.height * scale)
            return render(canvas) { cg in
                cg.translateBy(x: 0, y: canvas.height)
                cg.scaleBy(x: scale, y: -scale)
                page.draw(with: .mediaBox, to: cg)
            }
        }
    }

    static func packingSlip(recipient: String, summary: String, carrier: String, tracking: String, message: String) -> UIImage {
        render(size) { _ in
            frame()
            var y = margin + 10
            y = text("BON DE COLIS", at: y, size: 64, bold: true)
            y = text(Date().formatted(date: .long, time: .omitted), at: y + 6, size: 34)
            rule(at: y + 20); y += 50
            y = text("Pour", at: y, size: 32)
            y = text(recipient.isEmpty ? "Acheteur Vinted" : recipient, at: y, size: 56, bold: true)
            y = text("\(carrier)\(tracking.isEmpty ? "" : " · \(tracking)")", at: y + 8, size: 32)
            rule(at: y + 20); y += 50
            y = text("Contenu", at: y, size: 32)
            y = text(summary.isEmpty ? "Carte Pokémon" : summary, at: y, size: 44, bold: true, maxHeight: 360)
            rule(at: y + 20); y += 50
            _ = text(message, at: y, size: 36, maxHeight: 220)
            checkbox("Sleeve + toploader", at: size.height - margin - 140)
            checkbox("Carton rigide / bulle", at: size.height - margin - 70)
        }
    }

    static func thankYou(message: String, shopName: String) -> UIImage {
        render(size) { _ in
            frame()
            var y = size.height * 0.22
            y = text("MERCI !", at: y, size: 140, bold: true, centered: true)
            y = text(message, at: y + 40, size: 46, centered: true, maxHeight: 400)
            _ = text(shopName, at: size.height - margin - 120, size: 48, bold: true, centered: true)
        }
    }

    static func productLabel(for item: StockItem) -> UIImage {
        let details = [item.setName, item.cardNumber.map { "n° \($0)" }, item.language.label]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return render(size) { _ in
            frame()
            var y = margin + 10
            y = text(item.name.isEmpty ? "Objet KARDS" : item.name, at: y, size: 66, bold: true, maxHeight: 250)
            y = text(details, at: y + 10, size: 36, maxHeight: 140)
            _ = text(item.effectiveSalePriceUnit.formattedEUR(), at: y + 30, size: 120, bold: true)
            if let qr = qrCode("pokevault://item/\(item.id.uuidString)") {
                let side: CGFloat = 460
                qr.draw(in: CGRect(x: (size.width - side) / 2, y: size.height - margin - side - 60, width: side, height: side))
            }
            _ = text("Scanne pour ouvrir dans KARDS", at: size.height - margin - 50, size: 28, centered: true)
        }
    }

    static func qrCode(_ string: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        guard let cg = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    private static func render(_ canvas: CGSize, _ draw: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: canvas, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvas))
            UIColor.black.set()
            draw(ctx.cgContext)
        }
    }

    private static func frame() {
        let path = UIBezierPath(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 16, dy: 16), cornerRadius: 24)
        path.lineWidth = 6
        path.stroke()
    }

    private static func rule(at y: CGFloat) {
        UIRectFill(CGRect(x: margin, y: y, width: size.width - margin * 2, height: 4))
    }

    private static func checkbox(_ label: String, at y: CGFloat) {
        let box = UIBezierPath(rect: CGRect(x: margin, y: y, width: 44, height: 44))
        box.lineWidth = 5
        box.stroke()
        _ = text(label, at: y, size: 36, x: margin + 70)
    }

    /// Draws wrapped text and returns the y just below it.
    private static func text(_ string: String, at y: CGFloat, size fontSize: CGFloat, bold: Bool = false,
                             centered: Bool = false, x: CGFloat = margin, maxHeight: CGFloat = 200) -> CGFloat {
        let style = NSMutableParagraphStyle()
        style.alignment = centered ? .center : .left
        style.lineBreakMode = .byWordWrapping
        let attributes: [NSAttributedString.Key: Any] = [
            .font: bold ? UIFont.boldSystemFont(ofSize: fontSize) : UIFont.systemFont(ofSize: fontSize),
            .foregroundColor: UIColor.black,
            .paragraphStyle: style
        ]
        let width = size.width - x - margin
        let measured = (string as NSString).boundingRect(with: CGSize(width: width, height: maxHeight),
                                                         options: [.usesLineFragmentOrigin], attributes: attributes, context: nil)
        let height = min(maxHeight, ceil(measured.height))
        (string as NSString).draw(with: CGRect(x: x, y: y, width: width, height: height),
                                  options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attributes, context: nil)
        return y + height
    }
}
