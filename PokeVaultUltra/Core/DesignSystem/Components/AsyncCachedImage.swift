import SwiftUI
import UIKit

struct AsyncCachedImage: View {
    let urlString: String?
    let localFilename: String?
    let fallbackText: String
    var contentMode: ContentMode = .fill

    @State private var loadedImage: UIImage?
    @State private var isLoading: Bool = false

    private var syncCachedImage: UIImage? {
        loadedImage ?? ImageCacheManager.shared.cachedImageSync(urlString: urlString, localFilename: localFilename)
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
                    Text(fallbackText)
                        .font(.caption2)
                        .foregroundStyle(KardsTokens.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
                .padding(6)
            }
        }
        .task(id: "\(urlString ?? "")|\(localFilename ?? "")") {
            await load()
        }
    }

    private func load() async {
        if let cached = ImageCacheManager.shared.cachedImageSync(urlString: urlString, localFilename: localFilename) {
            if loadedImage !== cached {
                loadedImage = cached
            }
            return
        }
        if let localFilename, !localFilename.isEmpty,
           let local = await ImageCacheManager.shared.loadLocalImage(filename: localFilename) {
            loadedImage = local
            return
        }
        guard let urlString, !urlString.isEmpty else {
            loadedImage = nil
            return
        }
        isLoading = true
        defer { isLoading = false }
        let fetched = await ImageCacheManager.shared.image(for: urlString)
        if !Task.isCancelled {
            loadedImage = fetched
        }
    }
}
