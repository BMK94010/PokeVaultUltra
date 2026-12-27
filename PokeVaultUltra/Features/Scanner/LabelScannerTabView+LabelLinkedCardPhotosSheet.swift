import SwiftUI
import SwiftData
import AVFoundation
import Vision
import CoreImage.CIFilterBuiltins
import PhotosUI
import UIKit

struct LabelLinkedCardPhotosSheet: View {
    let item: StockItem
    let scannedCode: String
    let onRelinkOtherCard: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @StateObject private var galleryStore = VaultPhotoGalleryStore.shared
    @StateObject private var labelStore = CardLabelLinkStore.shared

    @State private var loadedImages: [LinkedPhoto] = []
    @State private var selectedFilename: String?
    @State private var showCameraCapture = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showShareSheet = false
    @State private var showCardDetail = false
    @State private var showQRSticker = false

    private var allPhotoFilenames: [String] {
        var list: [String] = []
        if let main = item.localImageFilename, !main.isEmpty {
            list.append(main)
        }
        for photo in galleryStore.photos where photo.linkedStockItemId == item.id {
            if !list.contains(photo.filename) {
                list.append(photo.filename)
            }
        }
        return list
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Header card summary + label badge
                    HStack(spacing: 12) {
                        CardPhotoThumbnailView(item: item, size: 58)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Label(scannedCode, systemImage: "tag.fill")
                                    .font(.caption.bold())
                                    .foregroundStyle(KardsTokens.accent())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(KardsTokens.accent().opacity(0.15), in: Capsule())

                                Text(item.isPersonal ? "Perso" : "Pro")
                                    .font(.caption.bold())
                                    .foregroundStyle(item.isPersonal ? KardsTokens.info : KardsTokens.gain)
                            }
                            Text(item.name)
                                .font(.headline)
                                .foregroundStyle(KardsTokens.text)
                            Text("\(item.setName) \(item.cardNumber ?? "") • \(item.condition.label) • \(String(format: "%.2f €", item.effectiveValuationUnit))")
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .font(.footnote)
                                .foregroundStyle(KardsTokens.textSecondary)
                        }
                        Spacer()
                    }
                    .padding(14)
                    .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))

                    // Direct Photos Carousel
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Photos liées (\(loadedImages.count))")
                                .font(.subheadline.bold())
                            Spacer()
                            if !loadedImages.isEmpty {
                                Button {
                                    showShareSheet = true
                                } label: {
                                    Label("Partager", systemImage: "square.and.arrow.up")
                                        .font(.footnote.bold())
                                }
                            }
                        }

                        if loadedImages.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: "camera.on.rectangle")
                                    .font(.largeTitle)
                                    .foregroundStyle(KardsTokens.textSecondary)
                                Text("Aucune photo locale associée à cette carte")
                                    .font(.subheadline)
                                    .foregroundStyle(KardsTokens.textSecondary)
                                Button {
                                    showCameraCapture = true
                                } label: {
                                    Label("Prendre la 1ʳᵉ photo maintenant", systemImage: "camera.fill")
                                        .font(.subheadline.bold())
                                        .foregroundStyle(KardsTokens.onAccent)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .background(KardsTokens.accent(), in: Capsule())
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 28)
                            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
                        } else {
                            TabView(selection: $selectedFilename) {
                                ForEach(loadedImages) { entry in
                                    Image(uiImage: entry.image)
                                        .resizable()
                                        .scaledToFit()
                                        .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
                                        .padding(.horizontal, 4)
                                        .tag(Optional(entry.filename))
                                }
                            }
                            .tabViewStyle(.page(indexDisplayMode: .automatic))
                            .frame(height: 320)
                            .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
                        }

                        // Quick Photo Actions
                        HStack(spacing: 10) {
                            Button {
                                showCameraCapture = true
                            } label: {
                                Label("Prendre photo", systemImage: "camera.fill")
                                    .font(.footnote.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                                    .foregroundStyle(KardsTokens.onAccent)
                            }

                            PhotosPicker(selection: $pickerItems, maxSelectionCount: 6, matching: .images) {
                                Label("Importer Photos", systemImage: "photo.badge.plus")
                                    .font(.footnote.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                                    .foregroundStyle(KardsTokens.text)
                            }
                        }
                    }

                    // Direct Vinted + Card Detail + QR Sticker Actions
                    VStack(spacing: 10) {
                        Button {
                            QoLClipboardHelper.launchDirectInVintedApp(item: item)
                            Haptics.notification(.success)
                        } label: {
                            Label("Ouvrir direct dans Vinted (texte + photo prêts)", systemImage: "arrow.up.forward.app.fill")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(KardsTokens.info, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                                .foregroundStyle(.white)
                        }

                        HStack(spacing: 10) {
                            Button {
                                showCardDetail = true
                            } label: {
                                Label("Fiche complète", systemImage: "doc.text.magnifyingglass")
                                    .font(.footnote.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                                    .foregroundStyle(KardsTokens.text)
                            }

                            Button {
                                showQRSticker = true
                            } label: {
                                Label("QR Étiquette", systemImage: "qrcode")
                                    .font(.footnote.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                                    .foregroundStyle(KardsTokens.text)
                            }
                        }

                        HStack(spacing: 10) {
                            Button {
                                onRelinkOtherCard()
                            } label: {
                                Label("Changer la carte liée", systemImage: "arrow.triangle.2.circlepath")
                                    .font(.footnote.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                                    .foregroundStyle(KardsTokens.accent())
                            }

                            Button(role: .destructive) {
                                labelStore.unlink(code: scannedCode)
                                Haptics.impact(.light)
                                dismiss()
                            } label: {
                                Label("Dissocier", systemImage: "link.badge.minus")
                                    .font(.footnote.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(KardsTokens.loss.opacity(0.14), in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                                    .foregroundStyle(KardsTokens.loss)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .navigationTitle("Photos de l'étiquette")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .task(id: allPhotoFilenames) {
                await reloadPhotos()
            }
            .fullScreenCover(isPresented: $showCameraCapture) {
                NativeCameraCaptureView(sourceType: .camera) { image in
                    Task {
                        if let saved = await galleryStore.addPhoto(image, linkedItem: item, note: "Étiquette \(scannedCode)") {
                            if item.localImageFilename == nil || item.localImageFilename?.isEmpty == true {
                                item.localImageFilename = saved.filename
                                item.updatedAt = Date()
                                KardsPersistence.save(modelContext)
                            }
                            Haptics.notification(.success)
                            await reloadPhotos()
                        }
                    }
                }
                .ignoresSafeArea()
            }
            .onChange(of: pickerItems) { _, newItems in
                guard !newItems.isEmpty else { return }
                Task {
                    for p in newItems {
                        if let data = try? await p.loadTransferable(type: Data.self),
                           let ui = UIImage(data: data) {
                            if let saved = await galleryStore.addPhoto(ui, linkedItem: item, note: "Étiquette \(scannedCode)"),
                               (item.localImageFilename == nil || item.localImageFilename?.isEmpty == true) {
                                item.localImageFilename = saved.filename
                                item.updatedAt = Date()
                                KardsPersistence.save(modelContext)
                            }
                        }
                    }
                    pickerItems = []
                    Haptics.notification(.success)
                    await reloadPhotos()
                }
            }
            .sheet(isPresented: $showShareSheet) {
                ShareSheet(activityItems: loadedImages.map { $0.image })
            }
            .sheet(isPresented: $showCardDetail) {
                NavigationStack {
                    ItemDetailView(item: item)
                }
            }
            .sheet(isPresented: $showQRSticker) {
                LabelQRStickerSheet(code: scannedCode, cardName: item.name)
            }
        }
    }

    @MainActor
    private func reloadPhotos() async {
        var result: [LinkedPhoto] = []
        for fname in allPhotoFilenames {
            if let img = await ImageCacheManager.shared.loadLocalImage(filename: fname) {
                result.append(LinkedPhoto(filename: fname, image: img))
            }
        }
        loadedImages = result
        if !result.contains(where: { $0.filename == selectedFilename }) {
            selectedFilename = result.first?.filename
        }
    }
}

private struct LinkedPhoto: Identifiable {
    let filename: String
    let image: UIImage
    var id: String { filename }
}

// MARK: - Printable QR Sticker Sheet

struct LabelQRStickerSheet: View {
    let code: String
    let cardName: String
    @Environment(\.dismiss) private var dismiss
    @State private var showShare = false

    private var qrImage: UIImage? {
        CardLabelLinkStore.generateQRCodeImage(for: code)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                if let qr = qrImage {
                    Image(uiImage: qr)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 220, height: 220)
                        .padding(16)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
                }

                Text(code)
                    .font(.title3.monospacedDigit().bold())
                Text(cardName)
                    .font(.subheadline)
                    .foregroundStyle(KardsTokens.textSecondary)

                if let qr = qrImage {
                    Button {
                        showShare = true
                    } label: {
                        Label("Imprimer / Partager l'étiquette QR", systemImage: "printer.fill")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                            .foregroundStyle(KardsTokens.onAccent)
                    }
                    .padding(.horizontal, 24)
                    .sheet(isPresented: $showShare) {
                        ShareSheet(activityItems: [qr])
                    }
                }
            }
            .padding()
            .navigationTitle("Étiquette QR")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}
