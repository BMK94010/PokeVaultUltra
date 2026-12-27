import ImageIO
import UIKit

/// Copy of every photo sent with « File Devin », kept so it can be sent again (40 most recent).
struct DevinSentPhoto: Codable, Identifiable, Equatable {
    enum Status: String, Codable { case pending, done, failed }

    let id: UUID
    let file: String
    let sentAt: Date
    let isSealed: Bool
    let ocrHint: String
    var status: Status
    var cardName: String?

    static let maxCount = 40

    var statusText: String {
        switch status {
        case .pending: return "En attente"
        case .done: return cardName ?? "Identifiée"
        case .failed: return "Échec"
        }
    }

    static var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("KardsDevinSent", isDirectory: true)
    }

    private static var indexURL: URL { directory.appendingPathComponent("index.json") }

    var imageURL: URL { Self.directory.appendingPathComponent(file) }

    func loadImage() -> UIImage? { UIImage(contentsOfFile: imageURL.path) }

    /// Downsampled thumbnail decoded with ImageIO off the main actor (never decodes the full image).
    func loadThumbnail(maxPixelSize: Int) async -> UIImage? {
        let url = imageURL
        return await Task.detached(priority: .utility) {
            Self.downsample(url, maxPixelSize: maxPixelSize)
        }.value
    }

    private static func downsample(_ url: URL, maxPixelSize: Int) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions) else { return nil }
        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ] as CFDictionary
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions) else { return nil }
        return UIImage(cgImage: thumbnail)
    }

    static func store(_ image: UIImage, isSealed: Bool, ocrHint: String) throws -> DevinSentPhoto {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let record = DevinSentPhoto(
            id: UUID(), file: "\(UUID().uuidString).jpg", sentAt: Date(),
            isSealed: isSealed, ocrHint: ocrHint, status: .pending, cardName: nil
        )
        guard let jpeg = DevinCardExpertService.compressForLowACU(image: image, maxDimension: 1024, quality: 0.75) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try jpeg.write(to: record.imageURL, options: .atomic)
        return record
    }

    static func load() -> [DevinSentPhoto] {
        guard let data = try? Data(contentsOf: indexURL) else { return [] }
        return (try? JSONDecoder().decode([DevinSentPhoto].self, from: data)) ?? []
    }

    static func save(_ records: [DevinSentPhoto]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(records).write(to: indexURL, options: .atomic)
    }
}
