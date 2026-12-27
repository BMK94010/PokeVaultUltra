import Foundation
import CryptoKit
import ImageIO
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
        if let localFilename, !localFilename.isEmpty {
            // The user's own photo always wins over the catalogue image.
            return memoryCache.object(forKey: ("local:" + localFilename) as NSString)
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
        let upright = image.kardsUpright(maxDimension: Self.photoMaxDimension)
        guard let data = upright.jpegData(compressionQuality: Self.photoJPEGQuality) else {
            throw AppError.exportFailed("Impossible d'encoder l'image en JPEG.")
        }
        let targetURL = localPhotosDirectory.appendingPathComponent(targetName)
        try data.write(to: targetURL, options: .atomic)
        let prepared = upright.preparingForDisplay() ?? upright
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

    /// Reads and decodes a file once, downsampled (longest side <= maxPixelSize) and upright, off the main thread.
    func thumbnail(atPath path: String, maxPixelSize: CGFloat) -> UIImage? {
        let key = "thumb:\(Int(maxPixelSize)):\(path)" as NSString
        if let cached = memoryCache.object(forKey: key) {
            return cached
        }
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, sourceOptions) else {
            return nil
        }
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
            return nil
        }
        let img = UIImage(cgImage: cg)
        memoryCache.setObject(img, forKey: key, cost: cg.bytesPerRow * cg.height)
        return img
    }

    static let photoMaxDimension: CGFloat = 1600
    static let photoJPEGQuality: CGFloat = 0.8

    /// Rotates a stored photo a quarter turn clockwise and rewrites its file.
    func rotateLocalImage(filename: String) -> Bool {
        let url = localPhotosDirectory.appendingPathComponent(filename)
        guard let data = try? Data(contentsOf: url), let img = UIImage(data: data),
              let cg = img.kardsUpright(maxDimension: Self.photoMaxDimension).cgImage else { return false }
        let turned = UIImage(cgImage: cg, scale: 1, orientation: .right).kardsUpright(maxDimension: Self.photoMaxDimension)
        guard let out = turned.jpegData(compressionQuality: Self.photoJPEGQuality),
              (try? out.write(to: url, options: .atomic)) != nil else { return false }
        memoryCache.setObject(turned, forKey: ("local:" + filename) as NSString, cost: out.count)
        return true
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

extension UIImage {
    /// Pixels redrawn upright (orientation `.up`), longest side capped: what the iPhone Photos app shows, but lighter.
    func kardsUpright(maxDimension: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > 0 else { return self }
        let ratio = min(1, maxDimension / (longest * scale))
        if imageOrientation == .up, ratio >= 1, scale == 1 { return self }
        let target = CGSize(width: (size.width * scale * ratio).rounded(), height: (size.height * scale * ratio).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
