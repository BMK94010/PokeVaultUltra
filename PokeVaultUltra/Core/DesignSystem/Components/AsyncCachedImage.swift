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
            PVTheme.bgElevated
            if let image = syncCachedImage {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .transition(.opacity.animation(.easeOut(duration: 0.16)))
            } else if isLoading {
                PVShimmerView()
            } else {
                VStack(spacing: 5) {
                    Image(systemName: "sparkles.rectangle.stack")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(PVTheme.textSecondary.opacity(0.75))
                    Text(initials(from: fallbackText))
                        .font(PVTypography.micro)
                        .foregroundStyle(PVTheme.textSecondary)
                        .lineLimit(1)
                }
                .padding(8)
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
        if let localFilename,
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

    private func initials(from text: String) -> String {
        let words = text.split(separator: " ").prefix(2)
        let result = words.compactMap { $0.first }.map(String.init).joined()
        return result.isEmpty ? "PKM" : result.uppercased()
    }
}
