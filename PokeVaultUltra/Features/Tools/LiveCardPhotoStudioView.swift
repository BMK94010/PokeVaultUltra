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
    private var byItem: [UUID: [VaultGalleryPhoto]] = [:]
    private let indexURL: URL
    private var canWrite = false

    init(indexURL: URL = URL.documentsDirectory.appendingPathComponent("pokevault_photo_gallery.json")) {
        self.indexURL = indexURL
        load()
    }

    func load() {
        do {
            let data = try Data(contentsOf: indexURL)
            let decoded = try JSONDecoder().decode([VaultGalleryPhoto].self, from: data)
            updateIndex(decoded.sorted { $0.capturedAt > $1.capturedAt })
            canWrite = true
        } catch CocoaError.fileReadNoSuchFile {
            updateIndex([])
            canWrite = true
        } catch {
            canWrite = false
            NSLog("Galerie illisible, écriture suspendue : %@", error.localizedDescription)
        }
    }

    private func updateIndex(_ entries: [VaultGalleryPhoto]) {
        var groups: [UUID: [VaultGalleryPhoto]] = [:]
        for entry in entries.reversed() {
            if let id = entry.linkedStockItemId { groups[id, default: []].append(entry) }
        }
        byItem = groups
        photos = entries
    }

    @discardableResult
    private func persist(_ entries: [VaultGalleryPhoto]) -> Bool {
        guard canWrite else { return false }
        do {
            try JSONEncoder().encode(entries).write(to: indexURL, options: .atomic)
            updateIndex(entries)
            return true
        } catch {
            NSLog("Galerie non enregistrée : %@", error.localizedDescription)
            return false
        }
    }

    @MainActor
    @discardableResult
    func addPhoto(_ image: UIImage, linkedItem: StockItem? = nil, note: String = "") async -> VaultGalleryPhoto? {
        guard let entry = await prepareEntry(image, linkedItem: linkedItem, note: note),
              persist([entry] + photos) else { return nil }
        return entry
    }

    @MainActor
    private func prepareEntry(_ image: UIImage, linkedItem: StockItem?, note: String) async -> VaultGalleryPhoto? {
        guard canWrite else { return nil }
        let autoCrop = QoLPreferences.autoCrop63x88Enabled
        let handle = QoLPreferences.watermarkEnabled ? QoLPreferences.watermarkHandle : ""
        let processed = await Task.detached(priority: .userInitiated) {
            Self.prepareForGallery(image, autoCrop: autoCrop, watermarkHandle: handle)
        }.value
        let id = UUID()
        let filename = "gallery_\(id.uuidString).jpg"
        let saved: String
        do {
            saved = try await ImageCacheManager.shared.saveLocalImage(processed, filename: filename)
        } catch {
            NSLog("Photo non enregistrée : %@", error.localizedDescription)
            return nil
        }
        return VaultGalleryPhoto(
            id: id,
            filename: saved,
            capturedAt: Date(),
            linkedStockItemId: linkedItem?.id,
            linkedCardName: linkedItem?.name,
            note: note
        )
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

    @discardableResult
    func link(photoId: UUID, to item: StockItem, context: ModelContext) -> Bool {
        guard let idx = photos.firstIndex(where: { $0.id == photoId }) else { return false }
        if photos[idx].linkedStockItemId != item.id || photos[idx].linkedCardName != item.name {
            var updated = photos
            updated[idx].linkedStockItemId = item.id
            updated[idx].linkedCardName = item.name
            guard persist(updated) else { return false }
        }
        item.localImageFilename = photos[idx].filename
        item.updatedAt = Date()
        return KardsPersistence.save(context)
    }

    /// Saves a front and a back photo. With an item, both are attached and the front becomes its main photo.
    @MainActor
    @discardableResult
    func addPair(front: UIImage, back: UIImage, to item: StockItem?, context: ModelContext) async -> Bool {
        guard let savedFront = await prepareEntry(front, linkedItem: item, note: "Devant"),
              let savedBack = await prepareEntry(back, linkedItem: item, note: "Dos"),
              persist([savedBack, savedFront] + photos) else { return false }
        if let item {
            return link(photoId: savedFront.id, to: item, context: context)
        }
        return true
    }

    func unlink(photoId: UUID) {
        guard let idx = photos.firstIndex(where: { $0.id == photoId }) else { return }
        var updated = photos
        updated[idx].linkedStockItemId = nil
        updated[idx].linkedCardName = nil
        persist(updated)
    }

    @discardableResult
    func delete(photoId: UUID) -> Bool {
        persist(photos.filter { $0.id != photoId })
    }

    /// All gallery photos explicitly linked to a given StockItem, ordered oldest-first (recto -> verso -> détails).
    func photos(for itemId: UUID) -> [VaultGalleryPhoto] {
        byItem[itemId] ?? []
    }

    func primaryPhoto(for item: StockItem) -> String? {
        if let name = item.localImageFilename, !name.isEmpty { return name }
        return byItem[item.id]?.first { !$0.filename.isEmpty }?.filename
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
