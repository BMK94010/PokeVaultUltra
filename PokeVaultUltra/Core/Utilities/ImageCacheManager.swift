import Foundation
import CryptoKit
import ImageIO
import UIKit

actor ImageCacheManager {
    static let shared = ImageCacheManager()

    /// Longest side, in pixels, of the downsampled variants kept for grids and lists. Larger requests get the full picture.
    nonisolated static let thumbnailBuckets: [Int] = [256, 512, 1024]

    // NSCache is thread-safe; nonisolated(unsafe) enables instant frame-0 synchronous hits during 120Hz scroll
    private nonisolated(unsafe) let memoryCache = NSCache<NSString, UIImage>()
    private var inFlight: [NSString: Task<UIImage?, Never>] = [:]
    private let fileManager = FileManager.default
    private let cacheDirectory: URL
    private let localPhotosDirectory: URL

    init() {
        memoryCache.totalCostLimit = 180 * 1024 * 1024 // 180 MB of decoded bitmaps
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

    /// `maxPixelSize`: longest side actually displayed, in pixels. Nil keeps the full resolution.
    nonisolated func cachedImageSync(urlString: String?, localFilename: String?, maxPixelSize: CGFloat? = nil) -> UIImage? {
        let bucket = Self.bucket(forPixelSize: maxPixelSize)
        if let localFilename, !localFilename.isEmpty {
            // The user's own photo always wins over the catalogue image.
            return cachedImage(base: Self.localKey(localFilename), bucket: bucket)
        }
        if let urlString, !urlString.isEmpty {
            return cachedImage(base: urlString, bucket: bucket)
        }
        return nil
    }

    func image(for urlString: String, maxPixelSize: CGFloat? = nil) async -> UIImage? {
        let bucket = Self.bucket(forPixelSize: maxPixelSize)
        if let cached = cachedImage(base: urlString, bucket: bucket) {
            return cached
        }
        let fileURL = diskURL(for: urlString)
        return await decodeOnce(key: Self.cacheKey(urlString, bucket: bucket)) {
            if let data = try? Data(contentsOf: fileURL), let img = Self.decode(data, bucket: bucket) {
                return img
            }
            guard let url = URL(string: urlString) else { return nil }
            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                      let img = Self.decode(data, bucket: bucket) else {
                    return nil
                }
                try? data.write(to: fileURL, options: .atomic)
                return img
            } catch {
                return nil
            }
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
        storeLocal(prepared, filename: targetName)
        return targetName
    }

    /// `maxPixelSize`: longest side actually displayed, in pixels. Nil keeps the full resolution.
    func loadLocalImage(filename: String, maxPixelSize: CGFloat? = nil) async -> UIImage? {
        let bucket = Self.bucket(forPixelSize: maxPixelSize)
        let base = Self.localKey(filename)
        if let cached = cachedImage(base: base, bucket: bucket) {
            return cached
        }
        let url = localPhotosDirectory.appendingPathComponent(filename)
        return await decodeOnce(key: Self.cacheKey(base, bucket: bucket)) {
            guard let data = try? Data(contentsOf: url) else { return nil }
            return Self.decode(data, bucket: bucket)
        }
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
        storeLocal(turned, filename: filename)
        return true
    }

    /// Decodes straight to an upright bitmap capped at `maxDimension` px (ImageIO), never the full-resolution one.
    nonisolated static func downsampledImage(from data: Data, maxDimension: CGFloat) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(maxDimension)
        ] as CFDictionary
        let primary = CGImageSourceGetPrimaryImageIndex(source)
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, primary, thumbnailOptions) else { return nil }
        return UIImage(cgImage: cg, scale: 1, orientation: .up)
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

    /// Full-resolution entry for a freshly written photo; drops its stale downsampled variants.
    private func storeLocal(_ image: UIImage, filename: String) {
        let base = Self.localKey(filename)
        for bucket in Self.thumbnailBuckets {
            memoryCache.removeObject(forKey: Self.cacheKey(base, bucket: bucket))
        }
        memoryCache.setObject(image, forKey: base as NSString, cost: Self.decodedCost(of: image))
    }

    /// Decodes in a detached task so loads are not serialized on the actor; concurrent requests for one key share it.
    private func decodeOnce(key: NSString, _ work: @escaping @Sendable () async -> UIImage?) async -> UIImage? {
        if let running = inFlight[key] {
            return await running.value
        }
        let task = Task.detached(priority: .userInitiated, operation: work)
        inFlight[key] = task
        let image = await task.value
        inFlight[key] = nil
        if let image {
            memoryCache.setObject(image, forKey: key, cost: Self.decodedCost(of: image))
        }
        return image
    }

    /// A requested variant, or the full picture when it is already in memory (always sharp enough).
    private nonisolated func cachedImage(base: String, bucket: Int?) -> UIImage? {
        if let bucket, let variant = memoryCache.object(forKey: Self.cacheKey(base, bucket: bucket)) {
            return variant
        }
        return memoryCache.object(forKey: base as NSString)
    }

    nonisolated static func bucket(forPixelSize maxPixelSize: CGFloat?) -> Int? {
        guard let maxPixelSize, maxPixelSize > 0 else { return nil }
        return thumbnailBuckets.first { CGFloat($0) >= maxPixelSize }
    }

    private nonisolated static func localKey(_ filename: String) -> String {
        "local:" + filename
    }

    private nonisolated static func cacheKey(_ base: String, bucket: Int?) -> NSString {
        guard let bucket else { return base as NSString }
        // A newline never appears in a URL or a photo filename, so a variant key cannot equal another full-size key.
        return "\(base)\n\(bucket)px" as NSString
    }

    /// Memory held by the decoded bitmap, not by the compressed file.
    nonisolated static func decodedCost(of image: UIImage) -> Int {
        if let cgImage = image.cgImage {
            return cgImage.bytesPerRow * cgImage.height
        }
        return Int(image.size.width * image.scale * image.size.height * image.scale) * 4
    }

    /// Full decode when `bucket` is nil, otherwise an ImageIO thumbnail whose longest side is at most `bucket` pixels.
    nonisolated static func decode(_ data: Data, bucket: Int?) -> UIImage? {
        guard let bucket else {
            guard let raw = UIImage(data: data) else { return nil }
            return raw.preparingForDisplay() ?? raw
        }
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: bucket
        ] as CFDictionary
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions) else { return nil }
        return UIImage(cgImage: thumbnail)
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
