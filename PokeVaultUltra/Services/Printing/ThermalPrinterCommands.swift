import UIKit

/// Command language spoken by the Bluetooth label printer. Most 100×150 mm BLE printers accept TSPL; receipt-style ones use ESC/POS.
enum ThermalPrinterLanguage: String, CaseIterable, Codable, Sendable, Identifiable {
    case tspl
    case escpos

    var id: String { rawValue }

    var label: String {
        switch self {
        case .tspl: return "TSPL"
        case .escpos: return "ESC/POS"
        }
    }
}

/// 1-bit raster, row-major, MSB first, bit set = black dot.
struct ThermalBitmap: Equatable, Sendable {
    let widthDots: Int
    let heightDots: Int
    let packed: [UInt8]

    var bytesPerRow: Int { widthDots / 8 }
}

/// User-tunable print settings, persisted by `KardsPrintQueue`.
struct ThermalPrintOptions: Codable, Equatable, Sendable {
    var density: Int = 8
    var copies: Int = 1
    var offsetXMM: Double = 0
    var offsetYMM: Double = 0

    static let densityRange = 1...15
    static let copiesRange = 1...50
    static let offsetRange = -5.0...5.0
}

enum ThermalPrinterCommands {
    /// Portrait 100 mm wide × 150 mm high at 203 dpi (8 dots/mm).
    static let labelWidthDots = 800
    static let labelHeightDots = 1200
    static let dotsPerMM = 8.0

    static func job(for images: [UIImage], language: ThermalPrinterLanguage, options: ThermalPrintOptions = ThermalPrintOptions()) -> Data? {
        let offset = CGSize(width: options.offsetXMM * dotsPerMM, height: options.offsetYMM * dotsPerMM)
        let bitmaps = images.compactMap { bitmap(from: $0, offset: offset) }
        guard !bitmaps.isEmpty else { return nil }
        let copies = min(max(options.copies, ThermalPrintOptions.copiesRange.lowerBound), ThermalPrintOptions.copiesRange.upperBound)
        let density = min(max(options.density, ThermalPrintOptions.densityRange.lowerBound), ThermalPrintOptions.densityRange.upperBound)
        var data = Data()
        for bitmap in bitmaps {
            for _ in 0..<copies {
                switch language {
                case .tspl: data.append(tspl(bitmap, density: density))
                case .escpos: data.append(escpos(bitmap))
                }
            }
        }
        return data
    }

    static func bitmap(from image: UIImage,
                       widthDots: Int = labelWidthDots,
                       heightDots: Int = labelHeightDots,
                       offset: CGSize = .zero,
                       threshold: UInt8 = 160) -> ThermalBitmap? {
        guard widthDots > 0, widthDots % 8 == 0, heightDots > 0, image.size.width > 0, image.size.height > 0 else { return nil }
        let canvas = CGSize(width: widthDots, height: heightDots)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rotate = (image.size.width > image.size.height) != (canvas.width > canvas.height)
        let upright = UIGraphicsImageRenderer(size: canvas, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvas))
            let source = rotate ? CGSize(width: image.size.height, height: image.size.width) : image.size
            let scale = min(canvas.width / source.width, canvas.height / source.height)
            let fitted = CGSize(width: source.width * scale, height: source.height * scale)
            let cg = ctx.cgContext
            cg.translateBy(x: canvas.width / 2 + offset.width, y: canvas.height / 2 + offset.height)
            if rotate { cg.rotate(by: .pi / 2) }
            let drawSize = rotate ? CGSize(width: fitted.height, height: fitted.width) : fitted
            image.draw(in: CGRect(x: -drawSize.width / 2, y: -drawSize.height / 2, width: drawSize.width, height: drawSize.height))
        }
        guard let cgImage = upright.cgImage else { return nil }

        var gray = [UInt8](repeating: 255, count: widthDots * heightDots)
        let drawn: Bool = gray.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: widthDots, height: heightDots,
                                          bitsPerComponent: 8, bytesPerRow: widthDots,
                                          space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.draw(cgImage, in: CGRect(origin: .zero, size: canvas))
            return true
        }
        guard drawn else { return nil }

        let bytesPerRow = widthDots / 8
        var packed = [UInt8](repeating: 0, count: bytesPerRow * heightDots)
        for y in 0..<heightDots {
            for x in 0..<widthDots where gray[y * widthDots + x] < threshold {
                packed[y * bytesPerRow + x / 8] |= UInt8(0x80 >> (x % 8))
            }
        }
        return ThermalBitmap(widthDots: widthDots, heightDots: heightDots, packed: packed)
    }

    /// TSPL BITMAP mode 0: a 0 bit prints black, so the raster is inverted.
    static func tspl(_ bitmap: ThermalBitmap, density: Int = 8) -> Data {
        let widthMM = bitmap.widthDots / 8
        let heightMM = bitmap.heightDots / 8
        var data = Data("""
        SIZE \(widthMM) mm,\(heightMM) mm\r
        GAP 2 mm,0 mm\r
        DIRECTION 0,0\r
        REFERENCE 0,0\r
        DENSITY \(density)\r
        CLS\r
        BITMAP 0,0,\(bitmap.bytesPerRow),\(bitmap.heightDots),0,
        """.utf8)
        data.append(contentsOf: bitmap.packed.map { ~$0 })
        data.append(Data("\r\nPRINT 1,1\r\n".utf8))
        return data
    }

    /// ESC/POS raster (GS v 0) sent in bands so small printer buffers do not overflow.
    static func escpos(_ bitmap: ThermalBitmap, bandRows: Int = 128) -> Data {
        var data = Data([0x1B, 0x40])
        let bytesPerRow = bitmap.bytesPerRow
        var y = 0
        while y < bitmap.heightDots {
            let rows = min(bandRows, bitmap.heightDots - y)
            data.append(contentsOf: [0x1D, 0x76, 0x30, 0x00,
                                     UInt8(bytesPerRow & 0xFF), UInt8(bytesPerRow >> 8),
                                     UInt8(rows & 0xFF), UInt8(rows >> 8)])
            let start = y * bytesPerRow
            data.append(contentsOf: bitmap.packed[start..<(start + rows * bytesPerRow)])
            y += rows
        }
        data.append(contentsOf: [0x1B, 0x64, 0x04])
        return data
    }

    static func testPage(printerName: String) -> UIImage {
        let size = CGSize(width: labelWidthDots, height: labelHeightDots)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            UIColor.black.setStroke()
            let border = UIBezierPath(rect: CGRect(origin: .zero, size: size).insetBy(dx: 12, dy: 12))
            border.lineWidth = 8
            border.stroke()
            let title: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 96), .foregroundColor: UIColor.black]
            let body: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 44), .foregroundColor: UIColor.black]
            NSString(string: "KARDS").draw(at: CGPoint(x: 60, y: 80), withAttributes: title)
            NSString(string: "Test imprimante").draw(at: CGPoint(x: 60, y: 220), withAttributes: body)
            NSString(string: printerName).draw(at: CGPoint(x: 60, y: 290), withAttributes: body)
            NSString(string: "100 × 150 mm · 203 dpi").draw(at: CGPoint(x: 60, y: 360), withAttributes: body)
            for index in 0..<24 {
                let width: CGFloat = index.isMultiple(of: 3) ? 12 : 6
                UIColor.black.setFill()
                ctx.fill(CGRect(x: 60 + CGFloat(index) * 28, y: 520, width: width, height: 260))
            }
        }
    }
}
