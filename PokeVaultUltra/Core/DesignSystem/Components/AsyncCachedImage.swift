import SwiftUI
import UIKit

struct AsyncCachedImage: View {
    let urlString: String?
    let localFilename: String?
    let fallbackText: String
    var contentMode: ContentMode = .fill
    /// Longest displayed side in points; the picture is then decoded downsampled. Nil keeps the full resolution.
    var maxPointSize: CGFloat? = nil

    @Environment(\.displayScale) private var displayScale
    @State private var loadedImage: UIImage?
    @State private var isLoading: Bool = false

    private var syncCachedImage: UIImage? {
        loadedImage ?? ImageCacheManager.shared.cachedImageSync(
            urlString: urlString, localFilename: localFilename, maxPixelSize: maxPixelSize
        )
    }

    private var maxPixelSize: CGFloat? {
        maxPointSize.map { $0 * displayScale }
    }

    var body: some View {
        ZStack {
            KardsTokens.surfaceElevated
            if let image = syncCachedImage {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .transition(.opacity.kardsAnimation(.easeOut(duration: 0.16)))
            } else if isLoading {
                KardsSkeleton()
            } else {
                VStack(spacing: 4) {
                    Image(systemName: "rectangle.portrait.slash")
                        .font(.body.weight(.medium))
                        .foregroundStyle(KardsTokens.textTertiary)
                    if !fallbackText.isEmpty {
                        Text(fallbackText)
                            .font(.caption2)
                            .foregroundStyle(KardsTokens.textSecondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(6)
            }
        }
        .task(id: "\(urlString ?? "")|\(localFilename ?? "")|\(ImageCacheManager.bucket(forPixelSize: maxPixelSize) ?? 0)") {
            await load()
        }
    }

    private func load() async {
        let maxPixelSize = maxPixelSize
        if let cached = ImageCacheManager.shared.cachedImageSync(
            urlString: urlString, localFilename: localFilename, maxPixelSize: maxPixelSize
        ) {
            if loadedImage !== cached {
                loadedImage = cached
            }
            return
        }
        if let localFilename, !localFilename.isEmpty,
           let local = await ImageCacheManager.shared.loadLocalImage(filename: localFilename, maxPixelSize: maxPixelSize) {
            loadedImage = local
            return
        }
        guard let urlString, !urlString.isEmpty else {
            loadedImage = nil
            return
        }
        isLoading = true
        defer { isLoading = false }
        let fetched = await ImageCacheManager.shared.image(for: urlString, maxPixelSize: maxPixelSize)
        if !Task.isCancelled {
            loadedImage = fetched
        }
    }
}
