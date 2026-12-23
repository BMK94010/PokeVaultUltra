import Foundation
import CryptoKit
import UIKit

actor ImageCacheManager {
    static let shared = ImageCacheManager()

    // NSCache is thread-safe; nonisolated(unsafe) enables instant frame-0 synchronous hits during 120Hz scroll
    private nonisolated(unsafe) let memoryCache = NSCache<NSString, UIImage>()
    private let fileManager = FileManager.default
    private let cacheDirectory: URL
    private let localPhotosDirectory: URL

    init() {
        memoryCache.totalCostLimit = 180 * 1024 * 1024 // 180 MB RAM
        memoryCache.countLimit = 400

        let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        cacheDirectory = caches.appendingPathComponent("PokeVaultImages", isDirectory: true)

        let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? caches
        localPhotosDirectory = docs.appendingPathComponent("PokeVaultLocalPhotos", isDirectory: true)

        try? fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        try? fileManager.createDirectory(at: localPhotosDirectory, withIntermediateDirectories: true)
    }

    nonisolated func cachedImageSync(urlString: String?, localFilename: String?) -> UIImage? {
        if let localFilename,
           let cached = memoryCache.object(forKey: ("local:" + localFilename) as NSString) {
            return cached
        }
        if let urlString, !urlString.isEmpty,
           let cached = memoryCache.object(forKey: urlString as NSString) {
            return cached
        }
        return nil
    }

    func image(for urlString: String) async -> UIImage? {
        let key = urlString as NSString
        if let cached = memoryCache.object(forKey: key) {
            return cached
        }

        let fileURL = diskURL(for: urlString)
        if let data = try? Data(contentsOf: fileURL), let img = decodeOffMain(data) {
            memoryCache.setObject(img, forKey: key, cost: data.count)
            return img
        }

        guard let url = URL(string: urlString) else { return nil }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let img = decodeOffMain(data) else {
                return nil
            }
            try? data.write(to: fileURL, options: .atomic)
            memoryCache.setObject(img, forKey: key, cost: data.count)
            return img
        } catch {
            return nil
        }
    }

    func saveLocalImage(_ image: UIImage, filename: String? = nil) throws -> String {
        let targetName = filename ?? "\(UUID().uuidString).jpg"
        guard var data = image.jpegData(compressionQuality: 0.85) else {
            throw AppError.exportFailed("Impossible d'encoder l'image en JPEG.")
        }
        if data.count > 2_000_000, let smaller = Self.downscaledJPEG(image, maxDimension: 2048, quality: 0.72) {
            data = smaller
        }
        let targetURL = localPhotosDirectory.appendingPathComponent(targetName)
        try data.write(to: targetURL, options: .atomic)
        let prepared = image.preparingForDisplay() ?? image
        memoryCache.setObject(prepared, forKey: ("local:" + targetName) as NSString, cost: data.count)
        return targetName
    }

    func loadLocalImage(filename: String) -> UIImage? {
        let key = ("local:" + filename) as NSString
        if let cached = memoryCache.object(forKey: key) {
            return cached
        }
        let url = localPhotosDirectory.appendingPathComponent(filename)
        guard let data = try? Data(contentsOf: url), let img = decodeOffMain(data) else {
            return nil
        }
        memoryCache.setObject(img, forKey: key, cost: data.count)
        return img
    }

    /// Photos > 2 Mo are re-encoded at 2048 px max so the library stays light.
    nonisolated static func downscaledJPEG(_ image: UIImage, maxDimension: CGFloat, quality: CGFloat) -> Data? {
        let longest = max(image.size.width, image.size.height)
        guard longest > 0 else { return nil }
        let scale = min(1, maxDimension / longest)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: quality)
    }

    /// Disk space used by the user's own photos (PokeVaultLocalPhotos).
    func localPhotosSizeMB() -> Double {
        guard let files = try? fileManager.contentsOfDirectory(
            at: localPhotosDirectory,
            includingPropertiesForKeys: [.fileSizeKey]
        ) else {
            return 0
        }
        let totalBytes = files.reduce(Int64(0)) { partial, url in
            partial + Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return Double(totalBytes) / (1024.0 * 1024.0)
    }

    func cacheSizeMB() -> Double {
        guard let files = try? fileManager.contentsOfDirectory(
            at: cacheDirectory,
            includingPropertiesForKeys: [.fileSizeKey]
        ) else {
            return 0
        }
        let totalBytes = files.reduce(Int64(0)) { partial, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return partial + Int64(size)
        }
        return Double(totalBytes) / (1024.0 * 1024.0)
    }

    func clearCache() {
        memoryCache.removeAllObjects()
        if let files = try? fileManager.contentsOfDirectory(at: cacheDirectory, includingPropertiesForKeys: nil) {
            for file in files {
                try? fileManager.removeItem(at: file)
            }
        }
    }

    private func decodeOffMain(_ data: Data) -> UIImage? {
        guard let raw = UIImage(data: data) else { return nil }
        return raw.preparingForDisplay() ?? raw
    }

    private func diskURL(for urlString: String) -> URL {
        let digest = SHA256.hash(data: Data(urlString.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return cacheDirectory.appendingPathComponent(hex + ".img")
    }
}
