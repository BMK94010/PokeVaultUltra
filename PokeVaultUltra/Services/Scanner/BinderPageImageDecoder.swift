import CoreGraphics
import ImageIO
import UIKit

/// Une case découpée d'une page de classeur : `crop` (résolution OCR) et `thumbnail` (vignette autonome).
struct BinderPageCell: @unchecked Sendable {
    let row: Int
    let col: Int
    let crop: CGImage
    let thumbnail: UIImage
}

/// Décodage sous-échantillonné (ImageIO) et découpage d'une photo de classeur, à appeler hors MainActor.
enum BinderPageImageDecoder {
    static let ocrMaxPixelSize = 3000
    static let thumbnailMaxPixelSize: CGFloat = 240

    static func downsample(_ data: Data, maxPixelSize: Int = ocrMaxPixelSize) -> CGImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    }

    /// Redessine la case dans un bitmap indépendant pour que le buffer source puisse être libéré.
    static func thumbnail(of image: CGImage, maxPixelSize: CGFloat = thumbnailMaxPixelSize) -> UIImage {
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        let scale = min(1, maxPixelSize / max(width, height, 1))
        let size = CGSize(width: max(1, (width * scale).rounded()), height: max(1, (height * scale).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIImage(cgImage: image).draw(in: CGRect(origin: .zero, size: size))
        }
    }

    static func cells(from data: Data, cols: Int, rows: Int) -> [BinderPageCell] {
        guard cols > 0, rows > 0, let page = downsample(data) else { return [] }
        let cellW = page.width / cols
        let cellH = page.height / rows
        var cells: [BinderPageCell] = []
        cells.reserveCapacity(cols * rows)
        for r in 0..<rows {
            for c in 0..<cols {
                let rect = CGRect(x: c * cellW, y: r * cellH, width: cellW, height: cellH)
                guard let crop = page.cropping(to: rect) else { continue }
                cells.append(BinderPageCell(row: r, col: c, crop: crop, thumbnail: thumbnail(of: crop)))
            }
        }
        return cells
    }
}
