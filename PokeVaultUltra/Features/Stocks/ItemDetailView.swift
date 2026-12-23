import SwiftUI
import SwiftData
import PhotosUI
import UIKit

struct ItemDetailView: View {
    @Environment(\.modelContext) var modelContext
    @Environment(\.kards) var k
    let item: StockItem

    @State var showEdit = false
    @State var showQuickSale = false
    @State var showVintedListing = false
    @State var showVintedBridge = false
    @State var showPhotoStudio = false
    @State var showDirectCamera = false
    @State var pickedPhotoItems: [PhotosPickerItem] = []
    @State var photoToast: String?
    @State var showFlipCompare = false
    @State var showLabelPhotosSheet = false
    @StateObject var labelStore = CardLabelLinkStore.shared
    @StateObject var photoGallery = VaultPhotoGalleryStore.shared
    @State var showcaseShareURL: URL?
    @State var gradingCompany: GradingCompany = .psa
    @State var estimatedGradedPrice: Double = 0
    @State var ambient: Color? = nil

    var body: some View {
        KardsScreen(ambient: ambient, spacing: KardsMetrics.s5) {
            if item.quantity == 0 && !item.activeListedPlatforms.isEmpty {
                doubleSaleWarning
            }
            heroImage
            identity
            quickActionsStrip
            ItemDetailPhotosSection(
                item: item,
                photoGallery: photoGallery,
                pickedPhotoItems: $pickedPhotoItems,
                photoToast: $photoToast,
                onTakePhoto: { showDirectCamera = true }
            )
            if item.itemType != .sealedProduct {
                KardsItemQuotePanel(item: item)
            }
            figures
            priceHistory
            if item.itemType == .singleCard {
                KardsDisclosure("Rentabilité du grading", isOpen: false) { gradingSimulator }
            }
            KardsDisclosure("Vendre sur Vinted") { vintedActions }
            KardsDisclosure("Étiquette QR et partage") { mediaActions }
        } actionBar: {
            if item.quantity > 0 {
                KardsActionBar(primary: .init("Vendre", icon: "eurosign") { showQuickSale = true })
            }
        }
        .task(id: item.id) {
            ambient = await KardsAmbient.tint(urlString: item.imageURLString, localFilename: item.localImageFilename)
        }
        .sheet(isPresented: $showFlipCompare) { KardsCardFlipAndCompareView(item: item) }
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("Modifier") { showEdit = true } }
        }
        .onAppear {
            if estimatedGradedPrice == 0 {
                estimatedGradedPrice = (item.effectiveValuationUnit * 2.5).rounded()
            }
        }
        .sheet(isPresented: $showEdit) { EditItemSheet(existingItem: item) }
        .sheet(isPresented: $showQuickSale) { QuickSaleSheet(item: item) }
        .sheet(isPresented: $showVintedListing) { VintedListingGeneratorSheet(item: item) }
        .sheet(isPresented: $showVintedBridge) { VintedBridgeView(item: item) }
        .sheet(isPresented: $showPhotoStudio) { LiveCardPhotoStudioView(preselectedItem: item) }
        .fullScreenCover(isPresented: $showDirectCamera) {
            NativeCameraCaptureView(sourceType: .camera) { image in
                Task { @MainActor in await attachCapturedPhoto(image) }
            }
        }
        .onChange(of: pickedPhotoItems) { _, newItems in
            guard !newItems.isEmpty else { return }
            Task { @MainActor in
                var added = 0
                for pickerItem in newItems {
                    if let data = try? await pickerItem.loadTransferable(type: Data.self),
                       let uiImage = UIImage(data: data) {
                        await attachCapturedPhoto(uiImage)
                        added += 1
                    }
                }
                pickedPhotoItems = []
                if added > 0 {
                    photoToast = "\(added) photo\(added > 1 ? "s" : "") associée\(added > 1 ? "s" : "") pour Vinted"
                }
            }
        }
        .sheet(isPresented: $showLabelPhotosSheet) {
            LabelLinkedCardPhotosSheet(
                item: item,
                scannedCode: labelStore.links(for: item.id).first?.code ?? "PV-\(item.id.uuidString.prefix(6).uppercased())",
                onRelinkOtherCard: {}
            )
        }
        .sheet(item: Binding(
            get: { showcaseShareURL.map { ShareableURL(url: $0) } },
            set: { if $0 == nil { showcaseShareURL = nil } }
        )) { ShareSheet(activityItems: [$0.url]) }
    }

    private var doubleSaleWarning: some View {
        HStack(alignment: .top, spacing: KardsMetrics.s3) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(k.warn)
            Text("Quantité à 0 mais encore en ligne sur \(item.activeListedPlatforms.map(\.label).joined(separator: ", ")). Retire l'annonce.")
                .kardsText(.callout)
                .foregroundStyle(k.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kardsCard(tint: k.warn)
    }

    @ViewBuilder private var heroImage: some View {
        if item.itemType == .sealedProduct {
            KardsSealedPhotoView(name: item.name, imageURLString: item.imageURLString,
                                 localFilename: item.localImageFilename, theme: KardsTokens.theme)
        } else {
            Button {
                Haptics.selection()
                showFlipCompare = true
            } label: {
                KardsCardImage(urlString: item.imageURLString, localFilename: item.localImageFilename,
                               name: item.name, size: .hero)
                    .containerRelativeFrame(.horizontal) { width, _ in width * 0.7 }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, KardsMetrics.s3)
            }
            .buttonStyle(KardsPressStyle(scale: 0.98))
            .accessibilityHint("Affiche la carte en grand, recto et verso")
        }
    }

    private var identity: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            Text(item.name)
                .kardsText(.display)
                .foregroundStyle(k.text)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
            Text("\(item.setName)\(item.cardNumber.map { " · n° \($0)" } ?? "")")
                .kardsText(.body)
                .foregroundStyle(k.textMuted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: KardsMetrics.s2) {
                    KardsChip(item.condition.code)
                    KardsChip(item.language.shortCode)
                    KardsChip("Quantité \(item.quantity)")
                    KardsChip(item.stockBucket.label)
                    if !item.storageLocation.isEmpty { KardsChip(item.storageLocation, icon: "mappin") }
                    KardsChip(item.isPersonal ? "Perso" : "Pro", icon: "arrow.left.arrow.right",
                              tint: k.accent(item.isPersonal ? .perso : .pro)) {
                        item.isPersonal.toggle()
                        item.updatedAt = Date()
                        try? modelContext.save()
                    }
                    .accessibilityHint("Bascule l'article dans l'autre univers")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var quickActionsStrip: some View {
        let vintedTeal = Color(kardsHex: 0x09B1BA)
        return HStack(spacing: 10) {
            quickActionButton(icon: "camera.fill", title: "Photo", tint: KardsTokens.accent()) { showDirectCamera = true }
            quickActionButton(icon: "tag.fill", title: "Publier Vinted", tint: vintedTeal) { showVintedBridge = true }
            quickActionButton(icon: "eurosign", title: "Vendre", tint: k.gain) { showQuickSale = true }
            quickActionButton(icon: "plus", title: "Qté +1", tint: k.info) {
                item.quantity += 1
                item.updatedAt = Date()
                try? modelContext.save()
                Haptics.selection()
            }
        }
    }

    private func quickActionButton(icon: String, title: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 34, height: 34)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(k.text)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .kardsCard(padding: 10, radius: 16, tint: tint.opacity(0.35))
        }
        .buttonStyle(KardsPressStyle())
    }

    @MainActor
    private func attachCapturedPhoto(_ image: UIImage) async {
        if let entry = await photoGallery.addPhoto(image, linkedItem: item, note: "Vinted") {
            if (item.localImageFilename ?? "").isEmpty {
                item.localImageFilename = entry.filename
            }
            item.updatedAt = Date()
            try? modelContext.save()
            Haptics.success()
            let total = photoGallery.photoFilenames(for: item).count
            photoToast = "Photo enregistrée (\(total) prête\(total > 1 ? "s" : "") pour Vinted)"
        }
    }
}
