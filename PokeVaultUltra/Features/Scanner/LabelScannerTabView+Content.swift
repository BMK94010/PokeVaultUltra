import SwiftUI
import SwiftData
import AVFoundation
import Vision
import CoreImage.CIFilterBuiltins
import PhotosUI
import UIKit

extension LabelScannerTabView {
    var isCameraPaused: Bool {
        activeSubTab != .scanner || showLinkPickerSheet || showMatchedCardPhotosSheet || pendingSheet != nil || showOCRCamera
    }

    var filteredLinks: [CardLabelLink] {
        let q = searchLinksQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return labelStore.links }
        return labelStore.links.filter {
            $0.code.lowercased().contains(q) || $0.cardName.lowercased().contains(q)
        }
    }

    var scannerContent: some View {
        VStack(spacing: 12) {
            ZStack {
                LabelCameraScannerView(
                    isTorchOn: $isTorchOn,
                    isScanningPaused: .constant(isCameraPaused)
                ) { detected in
                    handleDetectedCode(detected)
                }
                .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous))

                // Reticle frame for label / QR / barcode
                RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous)
                    .stroke(KardsTokens.accent(), lineWidth: 3)
                    .frame(width: 240, height: 150)
                    .overlay(alignment: .bottom) {
                        Text("Vise le QR ou code-barres de l'étiquette")
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(.black.opacity(0.65), in: Capsule())
                            .offset(y: 34)
                    }

                // Top overlay controls
                VStack {
                    HStack {
                        Button {
                            isTorchOn.toggle()
                            Haptics.selection()
                        } label: {
                            Label(isTorchOn ? "Torche ON" : "Torche", systemImage: isTorchOn ? "bolt.fill" : "bolt.slash.fill")
                                .font(.footnote.bold())
                                .foregroundStyle(isTorchOn ? .black : .white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(isTorchOn ? KardsTokens.warning : Color.black.opacity(0.65), in: Capsule())
                        }

                        Spacer()

                        Button {
                            showOCRCamera = true
                            Haptics.impact(.light)
                        } label: {
                            Label("Lire texte (OCR)", systemImage: "text.viewfinder")
                                .font(.footnote.bold())
                                .foregroundStyle(KardsTokens.onAccent)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(KardsTokens.accent().opacity(0.88), in: Capsule())
                        }
                    }
                    .padding(12)
                    Spacer()
                }
            }
            .frame(maxHeight: 360)
            .padding(.horizontal, 16)

            // Manual label input bar (also supports typed SKU / printed sticker codes)
            HStack(spacing: 8) {
                Image(systemName: "tag.fill")
                    .foregroundStyle(KardsTokens.accent())
                TextField("Code étiquette manuel (ex: PV-042, A12…)", text: $manualCodeInput)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit { submitManualCode() }
                if !manualCodeInput.isEmpty {
                    Button {
                        submitManualCode()
                    } label: {
                        Text("Valider")
                            .font(.footnote.bold())
                            .foregroundStyle(KardsTokens.onAccent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(KardsTokens.accent(), in: Capsule())
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
            .padding(.horizontal, 16)

            // Last scanned quick card banner
            if let item = matchedItem {
                let photoCount = photosForItem(item).count
                Button {
                    showMatchedCardPhotosSheet = true
                } label: {
                    HStack(spacing: 12) {
                        CardPhotoThumbnailView(item: item, size: 52)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(item.name)
                                    .font(.subheadline.bold())
                                    .foregroundStyle(KardsTokens.text)
                                    .lineLimit(1)
                                if let code = scannedCode {
                                    Text(code)
                                        .font(.caption.bold())
                                        .foregroundStyle(KardsTokens.accent())
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(KardsTokens.accent().opacity(0.15), in: Capsule())
                                }
                            }
                            Text("\(item.setName) • \(photoCount) photo\(photoCount > 1 ? "s" : "") liée\(photoCount > 1 ? "s" : "")")
                                .font(.footnote)
                                .foregroundStyle(KardsTokens.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Label("Photos", systemImage: "photo.on.rectangle.angled")
                            .font(.footnote.bold())
                            .foregroundStyle(KardsTokens.onAccent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(KardsTokens.gain, in: Capsule())
                    }
                    .padding(12)
                    .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous)
                            .stroke(KardsTokens.gain.opacity(0.45), lineWidth: 1.5)
                    )
                }
                .padding(.horizontal, 16)
            } else {
                HStack(spacing: 10) {
                    Image(systemName: "qrcode.viewfinder")
                        .font(.title3)
                        .foregroundStyle(KardsTokens.accent())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Flux 1-tap Étiquette → Carte → Photos")
                            .font(.footnote.bold())
                            .foregroundStyle(KardsTokens.text)
                        Text("Scanne une étiquette neuve pour la relier à une carte, ou une étiquette déjà liée pour ouvrir instantanément ses photos.")
                            .font(.caption)
                            .foregroundStyle(KardsTokens.textSecondary)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
                .padding(.horizontal, 16)
            }

            Spacer(minLength: 8)
        }
    }

    // MARK: - Linked Labels List

    var linkedLabelsListContent: some View {
        let links = filteredLinks
        let itemsById = Dictionary(allItems.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let galleryFilenamesByItem = galleryFilenamesByItemId()
        return VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(KardsTokens.textSecondary)
                TextField("Rechercher une étiquette ou une carte…", text: $searchLinksQuery)
                    .autocorrectionDisabled()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
            .padding(.horizontal, 16)

            if links.isEmpty {
                ContentUnavailableView(
                    "Aucune étiquette liée",
                    systemImage: "tag.slash",
                    description: Text("Scanne une étiquette QR/code-barres ou saisis un code pour la relier à une carte et ses photos.")
                )
            } else {
                List {
                    Group {
                    ForEach(links) { link in
                        let item = itemsById[link.stockItemId]
                        let count = item.map { photoCount(for: $0, galleryFilenames: galleryFilenamesByItem[$0.id] ?? []) } ?? 0
                        Button {
                            scannedCode = link.code
                            if let item {
                                matchedItem = item
                                showMatchedCardPhotosSheet = true
                            } else {
                                showLinkPickerSheet = true
                            }
                        } label: {
                            HStack(spacing: 12) {
                                if let item {
                                    CardPhotoThumbnailView(item: item, size: 46)
                                } else {
                                    RoundedRectangle(cornerRadius: KardsMetrics.rXS)
                                        .fill(KardsTokens.surface)
                                        .frame(width: 46, height: 62)
                                        .overlay(Image(systemName: "tag").foregroundStyle(KardsTokens.textSecondary))
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(link.code)
                                        .font(.footnote.bold())
                                        .foregroundStyle(KardsTokens.accent())
                                    Text(item?.name ?? link.cardName)
                                        .font(.subheadline.bold())
                                        .foregroundStyle(KardsTokens.text)
                                        .lineLimit(1)
                                    Text("\(count) photo\(count > 1 ? "s" : "") • \(link.linkedAt.formatted(date: .abbreviated, time: .omitted))")
                                        .font(.caption)
                                        .foregroundStyle(KardsTokens.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "photo.stack")
                                    .foregroundStyle(count > 0 ? KardsTokens.gain : KardsTokens.textSecondary)
                            }
                        }
                        .kardsRowActions(
                            primary: .init("Copier le code", icon: "doc.on.doc") { UIPasteboard.general.string = link.code },
                            secondary: nil,
                            menu: [.init("Dissocier", icon: "trash", isDestructive: true) {
                                labelStore.unlink(id: link.id)
                                Haptics.impact(.light)
                                if let item {
                                    container.showKardsToast("Étiquette \(link.code) dissociée") { labelStore.link(code: link.code, to: item) }
                                }
                            }]
                        )
                    }
                }
                    .listRowBackground(KardsListRowBackground())
                }
                .kardsListStyle()
                .listStyle(.plain)
            }
        }
    }

    // MARK: - Actions

    func submitManualCode() {
        let code = manualCodeInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else { return }
        manualCodeInput = ""
        handleDetectedCode(code)
    }

    func handleDetectedCode(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        scannedCode = trimmed

        if let item = labelStore.findItem(for: trimmed, in: allItems) {
            matchedItem = item
            Haptics.notification(.success)
            showMatchedCardPhotosSheet = true
        } else {
            matchedItem = nil
            Haptics.impact(.medium)
            showLinkPickerSheet = true
        }
    }

    func recognizeLabelText(from image: UIImage) {
        guard let cgImage = image.cgImage else { return }
        let request = VNRecognizeTextRequest { req, _ in
            let observations = (req.results as? [VNRecognizedTextObservation]) ?? []
            let lines = observations.compactMap { $0.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let candidate = lines.first(where: { $0.count >= 2 && $0.count <= 32 }) ?? lines.first ?? ""
            DispatchQueue.main.async {
                if !candidate.isEmpty {
                    handleDetectedCode(candidate)
                } else {
                    showToast("Aucun texte d'étiquette lisible détecté")
                }
            }
        }
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        DispatchQueue.global(qos: .userInitiated).async {
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            try? handler.perform([request])
        }
    }

    func photosForItem(_ item: StockItem) -> [String] {
        var filenames: [String] = []
        if let local = item.localImageFilename, !local.isEmpty {
            filenames.append(local)
        }
        for p in galleryStore.photos where p.linkedStockItemId == item.id {
            if !filenames.contains(p.filename) {
                filenames.append(p.filename)
            }
        }
        return filenames
    }

    func galleryFilenamesByItemId() -> [UUID: Set<String>] {
        var result: [UUID: Set<String>] = [:]
        for p in galleryStore.photos {
            guard let id = p.linkedStockItemId else { continue }
            result[id, default: []].insert(p.filename)
        }
        return result
    }

    func photoCount(for item: StockItem, galleryFilenames: Set<String>) -> Int {
        guard let local = item.localImageFilename, !local.isEmpty else { return galleryFilenames.count }
        return galleryFilenames.contains(local) ? galleryFilenames.count : galleryFilenames.count + 1
    }

    func showToast(_ msg: String) {
        KardsMotion.animate { toastMessage = msg }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            KardsMotion.animate {
                if toastMessage == msg { toastMessage = nil }
            }
        }
    }
}

struct CardPhotoThumbnailView: View {
    let item: StockItem
    let size: CGFloat
    @State private var localUIImage: UIImage? = nil

    var body: some View {
        Group {
            if let ui = localUIImage {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
            } else if let urlStr = item.imageURLString, let url = URL(string: urlStr) {
                AsyncImage(url: url) { phase in
                    if let img = phase.image {
                        img.resizable().scaledToFill()
                    } else {
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size * 1.38)
        .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rXS, style: .continuous))
        .task(id: item.localImageFilename) {
            if let fname = item.localImageFilename {
                localUIImage = await ImageCacheManager.shared.loadLocalImage(filename: fname)
            } else {
                localUIImage = nil
            }
        }
    }

    private var placeholder: some View {
        RoundedRectangle(cornerRadius: KardsMetrics.rXS, style: .continuous)
            .fill(KardsTokens.canvas)
            .overlay(Image(systemName: "photo").foregroundStyle(KardsTokens.textSecondary))
    }
}

// MARK: - Sheet 1: Link New Scanned Label to a Card
