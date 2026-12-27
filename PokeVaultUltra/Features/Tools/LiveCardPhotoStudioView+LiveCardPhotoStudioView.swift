import SwiftUI
import SwiftData
import PhotosUI
import UIKit

/// Dedicated In-App Photo, Gallery & Card Association Studio
struct LiveCardPhotoStudioView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \StockItem.updatedAt, order: .reverse) private var stockItems: [StockItem]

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
    @State private var multiShareImages: [UIImage] = []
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

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                // Top capture bar: Live Camera + Multi-Import Gallery
                HStack(spacing: 10) {
                    Button {
                        showCamera = true
                        Haptics.impact(.medium)
                    } label: {
                        Label("Photo Live", systemImage: "camera.fill")
                            .font(KardsFont.cardTitle)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                            .foregroundStyle(.white)
                    }

                    PhotosPicker(selection: $pickerItems, maxSelectionCount: 20, matching: .images) {
                        Label("Importer", systemImage: "photo.on.rectangle.angled")
                            .font(KardsFont.cardTitle)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                            .foregroundStyle(KardsTokens.text)
                    }

                    // #19 Guided Recto -> Verso burst button
                    Button {
                        rectoVersoStep = 1
                        showCamera = true
                        Haptics.impact(.medium)
                    } label: {
                        Label("R/V", systemImage: "rectangle.portrait.on.rectangle.portrait.angled.fill")
                            .font(KardsFont.cardTitle)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 12)
                            .background(KardsTokens.info, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                            .foregroundStyle(.white)
                    }
                }
                .padding(.horizontal, 16)

                if isMultiSelectMode && !selectedPhotoIds.isEmpty {
                    HStack {
                        Text("\(selectedPhotoIds.count) sélectionnée(s)").font(KardsFont.caption.bold())
                        Spacer()
                        Button("Partager / Enregistrer Photos") {
                            Task {
                                var imgs: [UIImage] = []
                                for p in gallery.photos where selectedPhotoIds.contains(p.id) {
                                    if let img = await ImageCacheManager.shared.loadLocalImage(filename: p.filename) {
                                        imgs.append(img)
                                    }
                                }
                                multiShareImages = imgs
                                showMultiShare = !imgs.isEmpty
                            }
                        }
                        .buttonStyle(KardsProminentStyle())
                        .controlSize(.small)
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

                // Filter segmented control + counters
                Picker("Filtre", selection: $filter) {
                    Text("Toutes (\(gallery.photos.count))").tag(GalleryFilter.all)
                    Text("À associer (\(gallery.photos.filter { $0.linkedStockItemId == nil }.count))").tag(GalleryFilter.unlinked)
                    Text("Associées (\(gallery.photos.filter { $0.linkedStockItemId != nil }.count))").tag(GalleryFilter.linked)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)

                if let msg = statusBanner {
                    Text(msg)
                        .font(KardsFont.caption.bold())
                        .foregroundStyle(KardsTokens.gain)
                        .padding(.horizontal, 16)
                }

                if filteredPhotos.isEmpty {
                    VStack(spacing: 12) {
                        Spacer()
                        Image(systemName: "photo.stack")
                            .kardsFont(46)
                            .foregroundStyle(KardsTokens.textSecondary.opacity(0.6))
                        Text("Galerie Photo dédiée vide")
                            .font(KardsFont.cardTitle)
                        Text("Prends tes photos en direct (ou importe un lot) puis tape sur une photo pour l'associer en 1 clic à une carte de ton stock.")
                            .font(KardsFont.caption)
                            .foregroundStyle(KardsTokens.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                        Spacer()
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 8) {
                            ForEach(filteredPhotos) { photo in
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
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 20)
                    }
                }
            }
            .padding(.top, 8)
            .navigationTitle("Studio photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isMultiSelectMode ? "OK" : "Sélect.") {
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
                            if let pre = preselectedItem, rectoVersoStep != 2 {
                                gallery.link(photoId: saved.id, to: pre, context: modelContext)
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
                                statusBanner = preselectedItem != nil
                                    ? "Photo enregistrée et associée à « \(preselectedItem!.name) » !"
                                    : "Photo ajoutée à ta galerie dédiée — tape dessus pour l'associer."
                            }
                            Haptics.notification(.success)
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
                        if let data = try? await item.loadTransferable(type: Data.self),
                           let img = UIImage(data: data),
                           let saved = await gallery.addPhoto(img, linkedItem: preselectedItem) {
                            if let pre = preselectedItem {
                                gallery.link(photoId: saved.id, to: pre, context: modelContext)
                            }
                            imported += 1
                        }
                    }
                    pickerItems = []
                    if imported > 0 {
                        statusBanner = "\(imported) photo(s) importée(s) dans ta galerie dédiée."
                        Haptics.notification(.success)
                    }
                }
            }
            .sheet(item: $selectedPhotoForLinking) { photo in
                PhotoCardLinkerSheet(
                    photo: photo,
                    stockItems: stockItems.filter { $0.quantity > 0 },
                    onLink: { item in
                        gallery.link(photoId: photo.id, to: item, context: modelContext)
                        statusBanner = "Photo associée à « \(item.name) » !"
                        selectedPhotoForLinking = nil
                        Haptics.notification(.success)
                    },
                    onDelete: {
                        gallery.delete(photoId: photo.id)
                        selectedPhotoForLinking = nil
                        Haptics.selection()
                    }
                )
            }
        }
    }
}
