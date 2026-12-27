import SwiftUI
import SwiftData
import PhotosUI
import UIKit

/// Persistent metadata for photos captured or imported into the dedicated in-app Photo Studio Gallery
struct VaultGalleryPhoto: Codable, Identifiable, Equatable {
    let id: UUID
    let filename: String
    let capturedAt: Date
    var linkedStockItemId: UUID?
    var linkedCardName: String?
    var note: String
}

/// Persistent local store for the dedicated in-app Photo Gallery (0 € local JSON + JPEG in Documents)
final class VaultPhotoGalleryStore: ObservableObject {
    static let shared = VaultPhotoGalleryStore()

    @Published private(set) var photos: [VaultGalleryPhoto] = []

    private var indexURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent("pokevault_photo_gallery.json")
    }

    init() {
        load()
    }

    func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([VaultGalleryPhoto].self, from: data) else {
            photos = []
            return
        }
        photos = decoded.sorted { $0.capturedAt > $1.capturedAt }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(photos) {
            try? data.write(to: indexURL, options: .atomic)
        }
    }

    @MainActor
    @discardableResult
    func addPhoto(_ image: UIImage, linkedItem: StockItem? = nil, note: String = "") async -> VaultGalleryPhoto? {
        let autoCrop = QoLPreferences.autoCrop63x88Enabled
        let handle = QoLPreferences.watermarkEnabled ? QoLPreferences.watermarkHandle : ""
        let processed = await Task.detached(priority: .userInitiated) {
            Self.prepareForGallery(image, autoCrop: autoCrop, watermarkHandle: handle)
        }.value
        let id = UUID()
        let filename = "gallery_\(id.uuidString).jpg"
        guard let saved = try? await ImageCacheManager.shared.saveLocalImage(processed, filename: filename) else {
            return nil
        }
        let entry = VaultGalleryPhoto(
            id: id,
            filename: saved,
            capturedAt: Date(),
            linkedStockItemId: linkedItem?.id,
            linkedCardName: linkedItem?.name,
            note: note
        )
        photos.insert(entry, at: 0)
        persist()
        return entry
    }

    /// Bitmap work (resize, crop, watermark) meant to run off the main thread.
    static func prepareForGallery(_ image: UIImage, autoCrop: Bool, watermarkHandle: String) -> UIImage {
        var processed = image.kardsUpright(maxDimension: ImageCacheManager.photoMaxDimension)
        if autoCrop {
            processed = QoLImageProcessor.cropToCard63x88(processed)
        }
        if !watermarkHandle.isEmpty {
            processed = QoLImageProcessor.applyWatermark(processed, handle: watermarkHandle)
        }
        return processed
    }

    func link(photoId: UUID, to item: StockItem, context: ModelContext) {
        guard let idx = photos.firstIndex(where: { $0.id == photoId }) else { return }
        photos[idx].linkedStockItemId = item.id
        photos[idx].linkedCardName = item.name
        item.localImageFilename = photos[idx].filename
        item.updatedAt = Date()
        KardsPersistence.save(context)
        persist()
    }

    /// Saves a front and a back photo. With an item, both are attached and the front becomes its main photo.
    @MainActor
    @discardableResult
    func addPair(front: UIImage, back: UIImage, to item: StockItem?, context: ModelContext) async -> Bool {
        guard let savedFront = await addPhoto(front, linkedItem: item, note: "Devant") else { return false }
        let savedBack = await addPhoto(back, linkedItem: item, note: "Dos")
        if let item {
            link(photoId: savedFront.id, to: item, context: context)
        }
        return savedBack != nil
    }

    func unlink(photoId: UUID) {
        guard let idx = photos.firstIndex(where: { $0.id == photoId }) else { return }
        photos[idx].linkedStockItemId = nil
        photos[idx].linkedCardName = nil
        persist()
    }

    func delete(photoId: UUID) {
        photos.removeAll { $0.id == photoId }
        persist()
    }

    /// All gallery photos explicitly linked to a given StockItem, ordered oldest-first (recto -> verso -> détails).
    func photos(for itemId: UUID) -> [VaultGalleryPhoto] {
        photos
            .filter { $0.linkedStockItemId == itemId }
            .sorted { $0.capturedAt < $1.capturedAt }
    }

    /// Ordered, deduplicated local image filenames for a StockItem (main photo first, then every associated gallery photo).
    func photoFilenames(for item: StockItem) -> [String] {
        var result: [String] = []
        if let main = item.localImageFilename, !main.isEmpty {
            result.append(main)
        }
        for p in photos(for: item.id) where !result.contains(p.filename) {
            result.append(p.filename)
        }
        return result
    }
}

/// Native UIKit Camera Wrapper for instant in-app photo capture (falls back to photo library on Simulator)
struct NativeCameraCaptureView: UIViewControllerRepresentable {
    var sourceType: UIImagePickerController.SourceType = .camera
    let onImageCaptured: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(sourceType) ? sourceType : .photoLibrary
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onImageCaptured: onImageCaptured, dismiss: dismiss)
    }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let onImageCaptured: (UIImage) -> Void
        let dismiss: DismissAction

        init(onImageCaptured: @escaping (UIImage) -> Void, dismiss: DismissAction) {
            self.onImageCaptured = onImageCaptured
            self.dismiss = dismiss
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = (info[.editedImage] ?? info[.originalImage]) as? UIImage {
                onImageCaptured(img)
            }
            dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            dismiss()
        }
    }
}
