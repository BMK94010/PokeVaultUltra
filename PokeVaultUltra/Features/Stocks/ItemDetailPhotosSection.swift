import SwiftUI
import SwiftData
import PhotosUI
import UIKit

struct ItemDetailPhotosSection: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.kards) private var k
    let item: StockItem
    @ObservedObject var photoGallery: VaultPhotoGalleryStore
    @Binding var pickedPhotoItems: [PhotosPickerItem]
    @Binding var photoToast: String?
    let onTakePhoto: () -> Void

    var body: some View {
        let linkedPhotos = photoGallery.photos(for: item.id)
        let filenames = photoGallery.photoFilenames(for: item)
        let vintedTeal = Color(kardsHex: 0x09B1BA)

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Photos Vinted (\(filenames.count))")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(k.text)
                    Text("Injectées automatiquement lors de la publication")
                        .font(.system(size: 11))
                        .foregroundStyle(k.textMuted)
                }
                Spacer()
                PhotosPicker(selection: $pickedPhotoItems, maxSelectionCount: 10, matching: .images) {
                    Label("Galerie", systemImage: "photo.on.rectangle.angled")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(KardsTokens.accent())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(KardsTokens.accent().opacity(0.14), in: Capsule())
                }
            }

            if let photoToast {
                Text(photoToast)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(k.gain)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    Button {
                        Haptics.impact(.medium)
                        onTakePhoto()
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "camera.fill")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(vintedTeal)
                            Text("Prendre\nphoto")
                                .font(.system(size: 10.5, weight: .bold))
                                .multilineTextAlignment(.center)
                                .foregroundStyle(k.text)
                        }
                        .frame(width: 82, height: 108)
                        .background(vintedTeal.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(vintedTeal.opacity(0.45), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                        )
                    }
                    .buttonStyle(KardsPressStyle())

                    ForEach(Array(filenames.enumerated()), id: \.element) { idx, filename in
                        ZStack(alignment: .topLeading) {
                            AsyncCachedImage(urlString: nil, localFilename: filename, fallbackText: item.name)
                                .frame(width: 82, height: 108)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(idx == 0 ? vintedTeal : Color.white.opacity(0.14), lineWidth: idx == 0 ? 2 : 1)
                                )

                            Text(idx == 0 ? "1 · Une" : "\(idx + 1)")
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(idx == 0 ? vintedTeal : Color.black.opacity(0.65), in: Capsule())
                                .padding(5)
                        }
                        .contextMenu {
                            Button("Mettre en photo principale", systemImage: "star.fill") {
                                item.localImageFilename = filename
                                item.updatedAt = Date()
                                try? modelContext.save()
                                Haptics.success()
                            }
                            if let entry = linkedPhotos.first(where: { $0.filename == filename }) {
                                Button("Retirer cette photo", systemImage: "trash", role: .destructive) {
                                    photoGallery.delete(photoId: entry.id)
                                    if item.localImageFilename == filename {
                                        item.localImageFilename = photoGallery.photos(for: item.id).first?.filename
                                        try? modelContext.save()
                                    }
                                    Haptics.selection()
                                }
                            }
                        }
                    }
                }
            }
        }
        .kardsCard(padding: 14, radius: 20, tint: filenames.isEmpty ? nil : vintedTeal.opacity(0.3))
    }
}
