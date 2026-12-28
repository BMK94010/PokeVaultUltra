import SwiftUI
import SwiftData
import Charts
import PhotosUI
import UIKit

extension ItemDetailView {
    var vintedPhotosSection: some View {
        let linkedPhotos = photoGallery.photos(for: item.id)
        let filenames = photoGallery.photoFilenames(for: item)
        let vintedTeal = KardsTokens.vinted

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Photos Vinted (\(filenames.count))")
                        .kardsFont(15, weight: .bold)
                        .foregroundStyle(k.text)
                    Text("La première photo sert de couverture")
                        .kardsFont(11)
                        .foregroundStyle(k.textMuted)
                }
                Spacer()
                PhotosPicker(selection: $pickedPhotoItems, maxSelectionCount: 10, matching: .images) {
                    Label("Galerie", systemImage: "photo.on.rectangle.angled")
                        .kardsFont(11.5, weight: .bold)
                        .foregroundStyle(KardsTokens.accent())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(KardsTokens.accent().opacity(0.14), in: Capsule())
                        .frame(minWidth: KardsMetrics.touch, minHeight: KardsMetrics.touch)
                        .contentShape(Rectangle())
                }
                .disabled(!pickedPhotoItems.isEmpty)
                .accessibilityLabel("Importer des photos pour \(item.name)")
            }

            if let photoToast {
                Text(photoToast)
                    .kardsFont(11.5, weight: .semibold)
                    .foregroundStyle(k.gain)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    // 1-tap Camera capture tile
                    Button {
                        Haptics.impact(.medium)
                        showDirectCamera = true
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "camera.fill")
                                .kardsFont(20, weight: .bold)
                                .foregroundStyle(vintedTeal)
                            Text("Prendre\nphoto")
                                .kardsFont(10.5, weight: .bold)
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
                            AsyncCachedImage(urlString: nil, localFilename: filename, fallbackText: item.name, maxPointSize: 108)
                                .id("\(filename)#\(photoRotationTick)")
                                .frame(width: 82, height: 108)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(idx == 0 ? vintedTeal : Color.white.opacity(0.14), lineWidth: idx == 0 ? 2 : 1)
                                )

                            Text(idx == 0 ? "1 · Une" : "\(idx + 1)")
                                .kardsFont(9.5, weight: .bold, design: .rounded)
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
                                KardsPersistence.save(modelContext)
                                Haptics.success()
                            }
                            Button("Tourner la photo", systemImage: "rotate.right") {
                                Task { @MainActor in
                                    if await ImageCacheManager.shared.rotateLocalImage(filename: filename) {
                                        item.updatedAt = Date()
                                        KardsPersistence.save(modelContext)
                                        photoRotationTick += 1
                                        Haptics.selection()
                                    }
                                }
                            }
                            if let entry = linkedPhotos.first(where: { $0.filename == filename }) {
                                Button("Retirer cette photo", systemImage: "trash", role: .destructive) {
                                    photoToRemove = entry
                                }
                            }
                        }
                    }
                }
            }
        }
        .kardsCard(padding: 14, radius: 20, tint: filenames.isEmpty ? nil : vintedTeal.opacity(0.3))
        .confirmationDialog("Retirer cette photo de la fiche et de la galerie ?", isPresented: Binding(
            get: { photoToRemove != nil }, set: { if !$0 { photoToRemove = nil } }
        ), titleVisibility: .visible, presenting: photoToRemove) { entry in
            Button("Retirer", role: .destructive) {
                guard photoGallery.delete(photoId: entry.id) else {
                    photoToast = "Impossible de mettre à jour la galerie."
                    return
                }
                if item.localImageFilename == entry.filename {
                    item.localImageFilename = photoGallery.photos(for: item.id).first?.filename
                    KardsPersistence.save(modelContext, onError: { photoToast = $0 })
                }
            }
            Button("Annuler", role: .cancel) {}
        }
    }

    @MainActor
    @discardableResult
    func attachCapturedPhoto(_ image: UIImage) async -> Bool {
        if let entry = await photoGallery.addPhoto(image, linkedItem: item, note: "Vinted") {
            if (item.localImageFilename ?? "").isEmpty {
                item.localImageFilename = entry.filename
            }
            item.updatedAt = Date()
            KardsPersistence.save(modelContext)
            Haptics.success()
            let total = photoGallery.photoFilenames(for: item).count
            photoToast = "Photo enregistrée (\(total) prête\(total > 1 ? "s" : "") pour Vinted)"
            return true
        }
        photoToast = "Enregistrement impossible. Réessaie."
        return false
    }
}
