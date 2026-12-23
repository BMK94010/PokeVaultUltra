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
                GenericCardBack(label: fallbackText)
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
}

/// Generic Pokémon-style card back shown when no scan exists, instead of a broken image.
struct GenericCardBack: View {
    let label: String

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                RoundedRectangle(cornerRadius: side * 0.06, style: .continuous)
                    .fill(Color(red: 0.16, green: 0.33, blue: 0.70))
                RoundedRectangle(cornerRadius: side * 0.05, style: .continuous)
                    .strokeBorder(Color(red: 0.95, green: 0.80, blue: 0.25), lineWidth: max(1, side * 0.03))
                    .padding(side * 0.05)
                ZStack {
                    Circle().fill(.white)
                    Circle().trim(from: 0.5, to: 1).fill(Color(red: 0.85, green: 0.15, blue: 0.15))
                    Rectangle().fill(.black).frame(height: side * 0.04)
                    Circle().fill(.white).frame(width: side * 0.16, height: side * 0.16)
                    Circle().strokeBorder(.black, lineWidth: max(1, side * 0.03)).frame(width: side * 0.16, height: side * 0.16)
                    Circle().strokeBorder(.black, lineWidth: max(1, side * 0.03))
                }
                .frame(width: side * 0.5, height: side * 0.5)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .accessibilityLabel(label.isEmpty ? "Image indisponible" : "\(label), image indisponible")
    }
}
