import UIKit
import ImageIO
import Photos

enum PhotoStudioAspect: String, CaseIterable, Identifiable {
    case square = "1:1"
    case portrait45 = "4:5"

    var id: String { rawValue }
    var ratio: CGFloat { self == .square ? 1.0 : 0.8 }
}

enum PhotoStudioService {
    static func process(
        image: UIImage,
        aspect: PhotoStudioAspect,
        watermarkText: String?
    ) -> UIImage {
        let targetWidth: CGFloat = 1080
        let targetHeight: CGFloat = targetWidth / aspect.ratio
        let targetSize = CGSize(width: targetWidth, height: targetHeight)

        let renderer = UIGraphicsImageRenderer(size: targetSize)
        return renderer.image { ctx in
            UIColor.black.setFill()
            ctx.fill(CGRect(origin: .zero, size: targetSize))

            let scale = max(targetSize.width / image.size.width, targetSize.height / image.size.height)
            let drawW = image.size.width * scale
            let drawH = image.size.height * scale
            let drawRect = CGRect(
                x: (targetSize.width - drawW) / 2,
                y: (targetSize.height - drawH) / 2,
                width: drawW,
                height: drawH
            )
            image.draw(in: drawRect)

            if let watermarkText, !watermarkText.isEmpty {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 34, weight: .bold),
                    .foregroundColor: UIColor.white.withAlphaComponent(0.55)
                ]
                let nsText = watermarkText as NSString
                let size = nsText.size(withAttributes: attrs)
                nsText.draw(
                    at: CGPoint(x: targetSize.width - size.width - 28, y: targetSize.height - size.height - 24),
                    withAttributes: attrs
                )
            }
        }
    }

    /// Decodes `data` directly at ≤ `maxPixelSize` px (EXIF orientation applied) without
    /// materialising a larger bitmap; `nil` decodes at the original resolution.
    /// Safe to call off the main thread.
    static func downsampledImage(from data: Data, maxPixelSize: Int?) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        var thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true
        ]
        if let maxPixelSize {
            thumbnailOptions[kCGImageSourceThumbnailMaxPixelSize] = maxPixelSize
        }
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }

    static func saveToVintedAlbum(_ image: UIImage) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw AppError.exportFailed("Permission Photos refusée.")
        }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAsset(from: image)
        }
    }
}
