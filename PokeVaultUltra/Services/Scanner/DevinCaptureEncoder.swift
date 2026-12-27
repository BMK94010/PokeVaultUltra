import CoreImage
import CoreVideo
import UIKit

/// Off-main-actor image work of the « File Devin » pipeline: one downscale and one JPEG per capture.
enum DevinCaptureEncoder {
    static let maxDimension: CGFloat = 1280
    static let quality: CGFloat = 0.8

    enum Source {
        case image(UIImage)
        case file(URL)
    }

    struct Prepared: Sendable {
        let jpeg: Data
        var queueSaveError: String?
        var history: DevinSentPhoto?
        var historySaveError: String?
    }

    /// On-disk entry of the queue index (Application Support/KardsDevinQueue/queue.json).
    struct StoredPhoto: Codable, Sendable {
        let file: String
        let ocrHint: String
        let isSealed: Bool
        var historyID: UUID?
        var bypassCache: Bool?
    }

    /// Pixel-exact downscale (renderer scale 1, so a 3x screen does not triple the size) and a single JPEG encode.
    static func jpeg(from image: UIImage) -> Data? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1, maxDimension / max(size.width * image.scale, size.height * image.scale)) * image.scale
        let target = CGSize(width: floor(size.width * scale), height: floor(size.height * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: quality)
    }

    /// Upright, downscaled camera frame encoded once.
    static func uprightJPEG(from pixelBuffer: CVPixelBuffer, context: CIContext) async -> Data? {
        let upright = CIImage(cvPixelBuffer: pixelBuffer).oriented(.right)
        let longest = max(upright.extent.width, upright.extent.height)
        guard longest > 0 else { return nil }
        let scale = min(1, maxDimension / longest)
        let scaled = upright.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage).jpegData(compressionQuality: quality)
    }

    /// Encodes the photo once, then writes the same bytes to the queue folder and, for a new photo, to the history.
    static func prepare(
        _ source: Source,
        queueFileURL: URL,
        recordHistory: Bool,
        isSealed: Bool,
        ocrHint: String
    ) async -> Prepared? {
        let data: Data?
        switch source {
        case .image(let image):
            data = jpeg(from: image)
        case .file(let url):
            data = try? Data(contentsOf: url)
        }
        guard let data else { return nil }
        var prepared = Prepared(jpeg: data)
        do {
            try FileManager.default.createDirectory(at: queueFileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: queueFileURL, options: .atomic)
        } catch {
            prepared.queueSaveError = error.localizedDescription
        }
        if recordHistory {
            do {
                prepared.history = try DevinSentPhoto.store(jpeg: data, isSealed: isSealed, ocrHint: ocrHint)
            } catch {
                prepared.historySaveError = error.localizedDescription
            }
        }
        return prepared
    }

    /// Reads the queue saved before the app closed. Returns nil when there is nothing to resume.
    static func loadQueue(indexURL: URL, directory: URL) async -> Result<[(StoredPhoto, Data)], Error>? {
        guard FileManager.default.fileExists(atPath: indexURL.path) else { return nil }
        do {
            let stored = try JSONDecoder().decode([StoredPhoto].self, from: Data(contentsOf: indexURL))
            return .success(stored.compactMap { item -> (StoredPhoto, Data)? in
                guard let jpeg = try? Data(contentsOf: directory.appendingPathComponent(item.file)) else { return nil }
                return (item, jpeg)
            })
        } catch {
            return .failure(error)
        }
    }

    static func downscaledForDevin(_ image: UIImage) async -> Data? {
        DevinCardExpertService.compressForLowACU(image: image, maxDimension: 640, quality: 0.6)
    }
}
