import SwiftUI
import SwiftData
import PhotosUI
import UIKit

/// Dedicated In-App Photo, Gallery & Card Association Studio
struct LiveCardPhotoStudioView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<StockItem> { $0.quantity > 0 }, sort: \StockItem.updatedAt, order: .reverse)
    private var stockItems: [StockItem]

    @ObservedObject private var gallery = VaultPhotoGalleryStore.shared

    var preselectedItem: StockItem? = nil

    enum GalleryFilter: String, CaseIterable, Identifiable {
        case all = "Toutes"
        case unlinked = "À associer"
        case linked = "Associées"
        var id: String { rawValue }
    }

    @State private var filter: GalleryFilter = .all
    @State private var showCamera = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var selectedPhotoForLinking: VaultGalleryPhoto?
    @State private var statusBanner: String?
    @State private var rectoVersoStep: Int = 0 // 0 = off, 1 = capturing recto, 2 = capturing verso
    @State private var isMultiSelectMode: Bool = false
    @State private var selectedPhotoIds: Set<UUID> = []
    @State private var multiShareImages: [URL] = []
    @State private var showMultiShare = false

    private var filteredPhotos: [VaultGalleryPhoto] {
        switch filter {
        case .all: return gallery.photos
        case .unlinked: return gallery.photos.filter { $0.linkedStockItemId == nil }
        case .linked: return gallery.photos.filter { $0.linkedStockItemId != nil }
        }
    }

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    private func tile(_ title: String, icon: String, primary: Bool = false) -> some View {
        VStack(spacing: KardsMetrics.s1) {
            Image(systemName: icon).font(.headline).accessibilityHidden(true)
            Text(title).font(.caption.bold())
        }
        .padding(.vertical, KardsMetrics.s2)
        .frame(maxWidth: .infinity, minHeight: KardsMetrics.touch)
        .foregroundStyle(primary ? KardsTokens.onAccentColor(for: .all) : KardsTokens.text)
        .background(primary ? KardsTokens.accent(.all) : KardsTokens.surfaceRaised,
                    in: RoundedRectangle(cornerRadius: KardsMetrics.rM))
    }

    private var captureBar: some View {
        HStack(spacing: KardsMetrics.s2) {
            Button {
                rectoVersoStep = 0
                showCamera = true
            } label: { tile("Photo", icon: "camera.fill", primary: true) }
            .accessibilityLabel("Prendre une photo")
            PhotosPicker(selection: $pickerItems, maxSelectionCount: 20, matching: .images) {
                tile("Importer", icon: "photo.on.rectangle.angled")
            }
            .disabled(!pickerItems.isEmpty)
            Button {
                rectoVersoStep = 1
                showCamera = true
            } label: { tile("Recto / dos", icon: "rectangle.portrait.on.rectangle.portrait.angled.fill") }
            .accessibilityLabel("Photographier le recto et le verso")
        }
    }

    var body: some View {
        let photos = filteredPhotos
        let unlinked = gallery.photos.lazy.filter { $0.linkedStockItemId == nil }.count
        NavigationStack {
            VStack(spacing: 12) {
                captureBar
                .padding(.horizontal, 16)

                if isMultiSelectMode && !selectedPhotoIds.isEmpty {
                    HStack {
                        Text("Sélection : \(selectedPhotoIds.count)").font(KardsFont.caption.bold())
                        Spacer()
                        Button("Partager") {
                            let files = gallery.photos.filter { selectedPhotoIds.contains($0.id) }.map(\.filename)
                            Task {
                                multiShareImages = await ImageCacheManager.shared.shareablePhotos(files)
                                showMultiShare = !multiShareImages.isEmpty
                                if files.count != multiShareImages.count { statusBanner = "Certaines photos sont introuvables." }
                            }
                        }
                        .buttonStyle(KardsProminentStyle())
                        .frame(minHeight: KardsMetrics.touch)
                    }
                    .padding(.horizontal, 16)
                }

                if let pre = preselectedItem {
                    HStack(spacing: 8) {
                        Image(systemName: "link.circle.fill").foregroundStyle(KardsTokens.gain)
                        Text("Association directe activée pour : **\(pre.name)**")
                            .font(KardsFont.caption)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                }

                KardsSegmented(items: GalleryFilter.allCases, selection: $filter) { option in
                    switch option {
                    case .all: return "Toutes · \(gallery.photos.count)"
                    case .unlinked: return "À associer · \(unlinked)"
                    case .linked: return "Associées · \(gallery.photos.count - unlinked)"
                    }
                }
                .padding(.horizontal, 16)

                if let msg = statusBanner {
                    Text(msg)
                        .font(KardsFont.caption.bold())
                        .foregroundStyle(KardsTokens.gain)
                        .padding(.horizontal, 16)
                }

                if photos.isEmpty {
                    VStack(spacing: 12) {
                        Spacer()
                        Image(systemName: "photo.stack")
                            .kardsFont(46)
                            .foregroundStyle(KardsTokens.textSecondary.opacity(0.6))
                        Text("Aucune photo")
                            .font(KardsFont.cardTitle)
                        Text("Prends ou importe des photos, puis touche une photo pour l’associer à une carte.")
                            .font(KardsFont.caption)
                            .foregroundStyle(KardsTokens.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                        Spacer()
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 8) {
                            ForEach(photos) { photo in
                                Button {
                                    if isMultiSelectMode {
                                        if selectedPhotoIds.contains(photo.id) {
                                            selectedPhotoIds.remove(photo.id)
                                        } else {
                                            selectedPhotoIds.insert(photo.id)
                                        }
                                    } else {
                                        selectedPhotoForLinking = photo
                                    }
                                    Haptics.selection()
                                } label: {
                                    ZStack(alignment: .bottomLeading) {
                                        AsyncCachedImage(
                                            urlString: nil,
                                            localFilename: photo.filename,
                                            fallbackText: photo.linkedCardName ?? "Photo",
                                            maxPointSize: 180
                                        )
                                        .aspectRatio(0.75, contentMode: .fill)
                                        .clipped()
                                        .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))

                                        // Association badge
                                        HStack(spacing: 4) {
                                            Image(systemName: photo.linkedStockItemId != nil ? "checkmark.circle.fill" : "link.badge.plus")
                                                .kardsFont(10, weight: .bold)
                                            Text(photo.linkedCardName ?? "À associer")
                                                .kardsFont(9, weight: .bold)
                                                .lineLimit(1)
                                        }
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 3)
                                        .background(
                                            (photo.linkedStockItemId != nil ? KardsTokens.gain : KardsTokens.warning).opacity(0.9),
                                            in: Capsule()
                                        )
                                        .foregroundStyle(.white)
                                        .padding(5)
                                    }
                                }
                                .buttonStyle(.plain)
                                .overlay(alignment: .topTrailing) {
                                    if isMultiSelectMode {
                                        Image(systemName: selectedPhotoIds.contains(photo.id) ? "checkmark.circle.fill" : "circle")
                                            .font(.title2).padding(KardsMetrics.s1)
                                            .background(KardsTokens.surfaceRaised, in: Circle())
                                            .padding(KardsMetrics.s1)
                                    }
                                }
                                .accessibilityLabel(photo.linkedCardName ?? "Photo à associer")
                                .accessibilityAddTraits(selectedPhotoIds.contains(photo.id) ? .isSelected : [])
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 20)
                    }
                }
            }
            .padding(.top, 8)
            .background(KardsBackdrop())
            .navigationTitle("Galerie")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isMultiSelectMode ? "OK" : "Choisir") {
                        isMultiSelectMode.toggle()
                        if !isMultiSelectMode { selectedPhotoIds.removeAll() }
                    }
                }
            }
            .sheet(isPresented: $showMultiShare) {
                ShareSheet(activityItems: multiShareImages)
            }
            .fullScreenCover(isPresented: $showCamera) {
                NativeCameraCaptureView(sourceType: .camera) { img in
                    Task { @MainActor in
                        let note = rectoVersoStep == 1 ? "Recto" : (rectoVersoStep == 2 ? "Verso" : "")
                        if let saved = await gallery.addPhoto(img, linkedItem: preselectedItem, note: note) {
                            if let pre = preselectedItem, rectoVersoStep != 2,
                               !gallery.link(photoId: saved.id, to: pre, context: modelContext) {
                                statusBanner = "Photo conservée. Impossible de mettre à jour la fiche."
                                return
                            }
                            if rectoVersoStep == 1 {
                                rectoVersoStep = 2
                                statusBanner = "Recto capturé ! Prends maintenant le Verso…"
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                                    showCamera = true
                                }
                            } else if rectoVersoStep == 2 {
                                rectoVersoStep = 0
                                statusBanner = "Recto + Verso enregistrés dans ta galerie dédiée !"
                            } else {
                                statusBanner = preselectedItem.map { "Photo associée à « \($0.name) »." }
                                    ?? "Photo ajoutée. Touche-la pour l’associer."
                            }
                            Haptics.notification(.success)
                        } else {
                            statusBanner = "Photo non enregistrée. Vérifie l’espace disponible."
                        }
                    }
                }
                .ignoresSafeArea()
            }
            .onChange(of: pickerItems) { _, items in
                guard !items.isEmpty else { return }
                Task { @MainActor in
                    var imported = 0
                    for item in items {
                        statusBanner = "Import : \(imported) sur \(items.count)…"
                        let data: Data?
                        do { data = try await item.loadTransferable(type: Data.self) } catch { continue }
                        if let data,
                           let img = await ImageCacheManager.importPhoto(data),
                           let saved = await gallery.addPhoto(img, linkedItem: preselectedItem) {
                            if let pre = preselectedItem, imported == 0,
                               !gallery.link(photoId: saved.id, to: pre, context: modelContext) {
                                statusBanner = "Photo conservée. Impossible de mettre à jour la fiche."
                                pickerItems = []
                                return
                            }
                            imported += 1
                        }
                    }
                    pickerItems = []
                    if imported == 0 {
                        statusBanner = "Aucune photo importée. Vérifie les fichiers et réessaie."
                    } else {
                        statusBanner = "\(imported) photo\(imported > 1 ? "s" : "") sur \(items.count) dans la galerie."
                        Haptics.notification(.success)
                    }
                }
            }
            .sheet(item: $selectedPhotoForLinking) { photo in
                PhotoCardLinkerSheet(
                    photo: photo,
                    stockItems: stockItems,
                    onLink: { item in
                        let saved = gallery.link(photoId: photo.id, to: item, context: modelContext)
                        statusBanner = saved ? "Photo associée à « \(item.name) » !" : "Impossible de mettre à jour la fiche."
                        selectedPhotoForLinking = nil
                        Haptics.notification(saved ? .success : .error)
                    },
                    onDelete: {
                        if !gallery.delete(photoId: photo.id) { statusBanner = "Impossible de modifier la galerie." }
                        selectedPhotoForLinking = nil
                        Haptics.selection()
                    }
                )
            }
        }
    }
}
