import SwiftUI
import SwiftData
import Charts
import PhotosUI
import UIKit

extension ItemDetailView {
    /// Bottom bar: the main action follows the stock state, everything else is one tap away in « Plus ».
    var detailActionBar: some View {
        KardsDetailActionBar(
            primary: item.quantity > 0
                ? .init("Vendre", icon: "eurosign") { showQuickSale = true }
                : .init("Remettre en stock", icon: "plus") { addOneToStock() },
            shortcuts: [
                .init("Photo", icon: "camera.fill") { showDirectCamera = true },
                .init("Étiquette", icon: "qrcode") { openLabel() }
            ],
            more: [
                .init("Vendre", [
                    .init("Publier sur Vinted", icon: "tag.fill", detail: "Assistant de publication") { showVintedBridge = true },
                    .init("Ouvrir dans Vinted", icon: "arrow.up.forward.app") {
                        QoLClipboardHelper.launchDirectInVintedApp(item: item)
                    },
                    .init("Générer l'annonce", icon: "doc.text", detail: "Titre, description et prix") { showVintedListing = true }
                ]),
                .init("Vidéo", [
                    .init("Faire une vidéo", icon: "video.fill", detail: "Caméra 9:16, légende TikTok copiée") { startVideo() }
                ]),
                .init("Photos", [
                    .init("Studio photo", icon: "camera.aperture", detail: "Galerie et photos de cette carte") { showPhotoStudio = true },
                    .init("Retourner et comparer", icon: "rectangle.on.rectangle.angled") { showFlipCompare = true }
                ]),
                .init("Fiche", [
                    .init("Modifier la fiche", icon: "pencil") { showEdit = true },
                    .init("Ajouter 1 au stock", icon: "plus.circle", detail: "Quantité actuelle : \(item.quantity)") { addOneToStock() },
                    .init("Partager la fiche en image", icon: "square.and.arrow.up") { exportShowcaseImage() }
                ])
            ]
        )
    }

    /// Caption for TikTok and YouTube Shorts: name, extension, price, hashtags.
    static func videoCaption(name: String, setName: String, price: Double) -> String {
        let tags = ["pokemon", "pokemontcg", "cartepokemon", "vinted"]
            + [name, setName].map { $0.lowercased().filter { $0.isLetter || $0.isNumber } }.filter { !$0.isEmpty }
        let head = [name, setName].filter { !$0.isEmpty }.joined(separator: " · ")
        let priceText = price > 0 ? " · \(price.formattedEUR())" : ""
        return "\(head)\(priceText)\n" + tags.map { "#\($0)" }.joined(separator: " ")
    }

    func startVideo() {
        UIPasteboard.general.string = Self.videoCaption(name: item.name, setName: item.setName,
                                                        price: item.vintedPriceEUR ?? item.effectiveValuationUnit)
        container.toastMessage = "Légende copiée : colle-la dans TikTok ou YouTube"
        showVideoRecorder = true
    }

    func addOneToStock() {
        item.quantity += 1
        item.updatedAt = Date()
        KardsPersistence.save(modelContext)
        Haptics.selection()
    }

    func openLabel() {
        if labelStore.links(for: item.id).isEmpty {
            labelStore.link(code: "PV-\(item.id.uuidString.prefix(6).uppercased())", to: item)
        }
        showLabelPhotosSheet = true
    }

    @MainActor
    func exportShowcaseImage() {
        let cardView = VStack(spacing: 16) {
            Text("KARDS")
                .kardsFont(12, weight: .bold)
                .tracking(2)
                .foregroundStyle(.white.opacity(0.65))

            AsyncCachedImage(
                urlString: item.imageURLString,
                localFilename: item.localImageFilename,
                fallbackText: item.name
            )
            .frame(width: 240, height: 335)
            .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
            .shadow(color: KardsTokens.accent().opacity(0.4), radius: 20, y: 10)

            VStack(spacing: 6) {
                Text(item.name)
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                Text("\(item.setName)\(item.cardNumber.map { " · #\($0)" } ?? "") · \(item.language.shortCode) · \(item.condition.code)")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.75))
                if item.effectiveSalePriceUnit > 0 {
                    Text(item.effectiveSalePriceUnit.formattedEUR())
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .kardsFont(28, weight: .black, design: .rounded)
                        .foregroundStyle(KardsTokens.gain)
                        .padding(.top, 4)
                }
            }
        }
        .padding(32)
        .frame(width: 420, height: 640)
        .background(
            LinearGradient(
                colors: [Color(red: 0.05, green: 0.05, blue: 0.09), Color(red: 0.11, green: 0.12, blue: 0.22)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )

        let renderer = ImageRenderer(content: cardView)
        renderer.scale = 3.0
        if let uiImage = renderer.uiImage, let data = uiImage.pngData() {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Vitrine_\(item.name.replacingOccurrences(of: " ", with: "_")).png")
            try? data.write(to: url, options: .atomic)
            showcaseShareURL = url
            Haptics.notification(.success)
        }
    }
}

extension ItemDetailView {
    /// Where this card stands in the chain scan → photo → annonce → vente → colis.
    var itemStage: KardsItemStage {
        KardsNextStep.stage(hasPhoto: item.localImageFilename != nil,
                            isListed: !item.activeListedPlatforms.isEmpty,
                            isSold: item.quantity == 0 && stageHasSale,
                            isShipped: item.quantity == 0 && stageIsShipped)
    }

    /// Sale/parcel lookups for `itemStage`, run off the body path (on appear, quantity change and SwiftData saves).
    func refreshSaleStage() {
        let itemID: UUID? = item.id
        let sales: [SaleRecord]
        do {
            sales = try modelContext.fetch(FetchDescriptor<SaleRecord>(predicate: #Predicate { $0.itemId == itemID }))
        } catch {
            stageHasSale = false
            stageIsShipped = false
            return
        }
        stageHasSale = !sales.isEmpty
        let parcelIDs = Array(Set(sales.compactMap(\.parcelId)))
        guard item.quantity == 0, !parcelIDs.isEmpty else {
            stageIsShipped = false
            return
        }
        let shipped = [ParcelStatus.shipped.rawValue, ParcelStatus.delivered.rawValue]
        var descriptor = FetchDescriptor<Parcel>(predicate: #Predicate { parcelIDs.contains($0.id) && shipped.contains($0.statusRaw) })
        descriptor.fetchLimit = 1
        stageIsShipped = ((try? modelContext.fetchCount(descriptor)) ?? 0) > 0
    }
}
