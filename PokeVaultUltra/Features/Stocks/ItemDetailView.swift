import SwiftUI
import SwiftData
import Charts
import PhotosUI
import UIKit

struct ItemDetailView: View {
    @Environment(\.modelContext) var modelContext
    @Environment(AppContainer.self) var container
    let item: StockItem

    @State var showEdit = false
    @State var showQuickSale = false
    @State var showVintedListing = false
    @State var showVintedBridge = false
    @State var showPhotoStudio = false
    @State var showDirectCamera = false
    @State var photoRotationTick = 0
    @State var pickedPhotoItems: [PhotosPickerItem] = []
    @State var photoToast: String?
    @State var showFlipCompare = false
    @State var showVideoRecorder = false
    @State var showLabelPhotosSheet = false
    @StateObject var labelStore = CardLabelLinkStore.shared
    @StateObject var photoGallery = VaultPhotoGalleryStore.shared
    @State var showcaseShareURL: URL?
    @State var gradingCompany: GradingCompany = .psa
    @State var estimatedGradedPrice: Double = 0
    @State var ambient: Color? = nil
    @State var stageHasSale = false
    @State var stageIsShipped = false
    @Environment(\.kards) var k

    var body: some View {
        KardsScreen(ambient: ambient, spacing: KardsMetrics.s5) {
            if item.quantity == 0 && !item.activeListedPlatforms.isEmpty {
                doubleSaleWarning
            }
            heroImage
            identity
            KardsStageLine(stage: itemStage).kardsCard(padding: KardsMetrics.s3)
            vintedPhotosSection
            if item.itemType != .sealedProduct {
                KardsItemQuotePanel(item: item)
            }
            figures
            priceHistory
            if item.itemType == .singleCard {
                KardsDisclosure("Rentabilité du grading", isOpen: false) { gradingSimulator }
            }
        } actionBar: {
            detailActionBar
        }
        .task(id: item.id) {
            ambient = await KardsAmbient.tint(urlString: item.imageURLString, localFilename: item.localImageFilename)
        }
        .task(id: item.quantity) { refreshSaleStage() }
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in refreshSaleStage() }
        .sheet(isPresented: $showFlipCompare) { KardsCardFlipAndCompareView(item: item) }
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { exportShowcaseImage() } label: { Image(systemName: "square.and.arrow.up") }
                    .accessibilityLabel("Partager la fiche en image")
            }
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
        .fullScreenCover(isPresented: $showVideoRecorder) { LiveVideoRecorderAndOBSView() }
        .sheet(isPresented: $showPhotoStudio) { LiveCardPhotoStudioView(preselectedItem: item) }
        .fullScreenCover(isPresented: $showDirectCamera) {
            NativeCameraCaptureView(sourceType: .camera) { image in
                Task { @MainActor in
                    await attachCapturedPhoto(image)
                }
            }
        }
        .onChange(of: pickedPhotoItems) { _, newItems in
            guard !newItems.isEmpty else { return }
            Task { @MainActor in
                var added = 0
                for pickerItem in newItems {
                    guard let data = try? await pickerItem.loadTransferable(type: Data.self) else { continue }
                    let decoded = await Task.detached(priority: .userInitiated) {
                        ImageCacheManager.downsampledImage(from: data, maxDimension: ImageCacheManager.photoMaxDimension)
                    }.value
                    if let uiImage = decoded {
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

    // MARK: - Sections

    var doubleSaleWarning: some View {
        HStack(alignment: .top, spacing: KardsMetrics.s3) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(k.warn)
            Text("Quantité à 0 mais encore en ligne sur \(item.activeListedPlatforms.map(\.label).joined(separator: ", ")). Retire l'annonce.")
                .kardsText(.callout)
                .foregroundStyle(k.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kardsCard(tint: k.warn)
    }

    /// The picture takes the top of the screen: a card at 70 % of the width, a sealed product as a flat photo.
    @ViewBuilder var heroImage: some View {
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

    var identity: some View {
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
                        KardsPersistence.save(modelContext)
                    }
                    .accessibilityHint("Bascule l'article dans l'autre univers")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
