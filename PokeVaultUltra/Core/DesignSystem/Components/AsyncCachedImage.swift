import SwiftUI
import UIKit

struct AsyncCachedImage: View {
    let urlString: String?
    let localFilename: String?
    let fallbackText: String
    var contentMode: ContentMode = .fill

    @State private var loadedImage: UIImage?
    @State private var isLoading: Bool = false

    var body: some View {
        ZStack {
            PVTheme.bgElevated
            if let loadedImage {
                Image(uiImage: loadedImage)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else if isLoading {
                ProgressView()
                    .tint(PVTheme.accentPrimary)
            } else {
                VStack(spacing: 4) {
                    Image(systemName: "sparkles.rectangle.stack")
                        .font(.system(size: 20))
                        .foregroundStyle(PVTheme.textSecondary)
                    Text(initials(from: fallbackText))
                        .font(PVTypography.caption)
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
        loadedImage = await ImageCacheManager.shared.image(for: urlString)
    }

    private func initials(from text: String) -> String {
        let words = text.split(separator: " ").prefix(2)
        let result = words.compactMap { $0.first }.map(String.init).joined()
        return result.isEmpty ? "PKM" : result.uppercased()
    }
}
