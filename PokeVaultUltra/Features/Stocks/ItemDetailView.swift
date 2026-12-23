import SwiftUI
import SwiftData
import Charts
import PhotosUI
import UIKit

struct ItemDetailView: View {
    @Environment(\.modelContext) private var modelContext
    let item: StockItem

    @State private var showEdit = false
    @State private var showQuickSale = false
    @State private var showVintedListing = false
    @State private var showVintedBridge = false
    @State private var showPhotoStudio = false
    @State private var showDirectCamera = false
    @State private var pickedPhotoItems: [PhotosPickerItem] = []
    @State private var photoToast: String?
    @State private var showFlipCompare = false
    @State private var showLabelPhotosSheet = false
    @StateObject private var labelStore = CardLabelLinkStore.shared
    @StateObject private var photoGallery = VaultPhotoGalleryStore.shared
    @State private var showcaseShareURL: URL?
    @State private var gradingCompany: GradingCompany = .psa
    @State private var estimatedGradedPrice: Double = 0
    @State private var ambient: Color? = nil
    @Environment(\.kards) private var k

    var body: some View {
        KardsScreen(ambient: ambient, spacing: KardsMetrics.s5) {
            if item.quantity == 0 && !item.activeListedPlatforms.isEmpty {
                doubleSaleWarning
            }
            heroImage
            identity
            quickActionsStrip
            vintedPhotosSection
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
            ToolbarItem(placement: .topBarTrailing) {
                Button("Modifier") { showEdit = true }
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

    // MARK: - Sections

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

    /// The picture takes the top of the screen: a card at 70 % of the width, a sealed product as a flat photo.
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
                        KardsPersistence.save(modelContext)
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
            quickActionButton(icon: "camera.fill", title: "Photo", tint: KardsTokens.accent()) {
                showDirectCamera = true
            }
            quickActionButton(icon: "tag.fill", title: "Publier Vinted", tint: vintedTeal) {
                showVintedBridge = true
            }
            quickActionButton(icon: "eurosign", title: "Vendre", tint: k.gain) {
                showQuickSale = true
            }
            quickActionButton(icon: "plus", title: "Qté +1", tint: k.info) {
                item.quantity += 1
                item.updatedAt = Date()
                KardsPersistence.save(modelContext)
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
                    .kardsFont(15, weight: .bold)
                    .foregroundStyle(tint)
                    .frame(width: 34, height: 34)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text(title)
                    .kardsFont(11, weight: .semibold)
                    .foregroundStyle(k.text)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .kardsCard(padding: 10, radius: 16, tint: tint.opacity(0.35))
        }
        .buttonStyle(KardsPressStyle())
    }

    private var vintedPhotosSection: some View {
        let linkedPhotos = photoGallery.photos(for: item.id)
        let filenames = photoGallery.photoFilenames(for: item)
        let vintedTeal = Color(kardsHex: 0x09B1BA)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Photos Vinted (\(filenames.count))")
                        .kardsFont(15, weight: .bold)
                        .foregroundStyle(k.text)
                    Text("Injectées automatiquement lors de la publication")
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
                }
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
                            AsyncCachedImage(urlString: nil, localFilename: filename, fallbackText: item.name)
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
                            if let entry = linkedPhotos.first(where: { $0.filename == filename }) {
                                Button("Retirer cette photo", systemImage: "trash", role: .destructive) {
                                    photoGallery.delete(photoId: entry.id)
                                    if item.localImageFilename == filename {
                                        item.localImageFilename = photoGallery.photos(for: item.id).first?.filename
                                        KardsPersistence.save(modelContext)
                                    }
                                    Haptics.selection()
                                }
                            }
                        }
                    }
                }
            }
        }
        .kardsCard(padding: 14, radius: 20, tint: filenames.isEmpty ? nil : vintedTeal.opacity(0.3))
    }

    @MainActor
    private func attachCapturedPhoto(_ image: UIImage) async {
        if let entry = await photoGallery.addPhoto(image, linkedItem: item, note: "Vinted") {
            if (item.localImageFilename ?? "").isEmpty {
                item.localImageFilename = entry.filename
            }
            item.updatedAt = Date()
            KardsPersistence.save(modelContext)
            Haptics.success()
            let total = photoGallery.photoFilenames(for: item).count
            photoToast = "Photo enregistrée (\(total) prête\(total > 1 ? "s" : "") pour Vinted)"
        }
    }

    private var figures: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsHeroNumber(label: "Prix de vente", value: item.effectiveSalePriceUnit.formattedEUR()) {
                if item.purchasePriceUnit > 0 {
                    KardsDelta(
                        text: "\(item.unrealizedProfitTotal.formattedSignedEUR()) · \(item.unrealizedProfitPercent.formattedSignedPercent())",
                        direction: item.unrealizedProfitTotal > 0 ? 1 : (item.unrealizedProfitTotal < 0 ? -1 : 0)
                    )
                }
            }
            KardsAdaptiveStack {
                KardsStatTile(label: "Prix d'achat", value: item.purchasePriceUnit.formattedEUR())
                KardsStatTile(label: "Cote", value: item.marketQuoteUnit > 0 ? item.marketQuoteUnit.formattedEUR() : "Pas de cote")
            }
            if item.itemType != .singleCard {
                let days = Calendar.current.dateComponents([.day], from: item.purchaseDate, to: Date()).day ?? 0
                Text("Acheté le \(item.purchaseDate.formatted(date: .abbreviated, time: .omitted)) · gardé \(days) j\(item.purchasePriceUnit > 0 ? " · plus-value \(item.unrealizedProfitTotal.formattedSignedEUR())" : "")")
                    .font(.footnote)
                    .foregroundStyle(KardsTokens.textSecondary)
            }
        }
    }

    @ViewBuilder private var priceHistory: some View {
        if let history = item.priceHistory, history.count >= 2 {
            VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                KardsSection("Historique de cote")
                Chart(history.sorted { $0.date < $1.date }) { snapshot in
                    LineMark(x: .value("Date", snapshot.date), y: .value("Cote", snapshot.valueEUR))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(KardsTokens.accent())
                    AreaMark(x: .value("Date", snapshot.date), y: .value("Cote", snapshot.valueEUR))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(LinearGradient(colors: [KardsTokens.accent().opacity(0.25), .clear],
                                                        startPoint: .top, endPoint: .bottom))
                }
                .frame(height: 160)
                .accessibilityLabel("Courbe de l'historique de cote")
            }
        }
    }

    private var gradingSimulator: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            Picker("Société", selection: $gradingCompany) {
                ForEach(GradingCompany.allCases) { company in Text(company.label).tag(company) }
            }
            .pickerStyle(.segmented)

            HStack {
                Text("Valeur estimée une fois gradée")
                    .kardsText(.callout)
                    .foregroundStyle(k.textMuted)
                Spacer()
                TextField("0", value: $estimatedGradedPrice, format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .kardsText(.amountS)
                    .padding(.horizontal, KardsMetrics.s3)
                    .frame(width: 110, height: KardsMetrics.touch)
                    .background(k.surfaceRaised, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                    .accessibilityLabel("Valeur estimée une fois gradée, en euros")
            }

            let roi = GradingROICalculator.evaluate(
                rawValueEUR: item.effectiveValuationUnit,
                estimatedGradedValueEUR: estimatedGradedPrice,
                company: gradingCompany
            )
            HStack {
                Text("Gain net estimé : \(roi.netGainEUR.formattedSignedEUR())")
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .kardsText(.bodyStrong)
                    .foregroundStyle(roi.isWorthGrading ? k.gain : k.loss)
                    .currencyStyle()
                Spacer()
                KardsPill(text: roi.isWorthGrading ? "Rentable" : "À éviter", tint: roi.isWorthGrading ? k.gain : k.loss)
            }
        }
    }

    private var vintedActions: some View {
        VStack(spacing: KardsMetrics.s2) {
            KardsButton("Ouvrir dans Vinted", icon: "arrow.up.forward.app", kind: .secondary) {
                QoLClipboardHelper.launchDirectInVintedApp(item: item)
            }
            KardsButton("Générer l'annonce", icon: "doc.text", kind: .secondary) { showVintedListing = true }
            KardsButton("Assistant Vinted", icon: "safari", kind: .secondary) { showVintedBridge = true }
        }
    }

    private var mediaActions: some View {
        let linkedLabels = labelStore.links(for: item.id)
        return VStack(spacing: KardsMetrics.s2) {
            KardsButton("Prendre une photo", icon: "camera", kind: .secondary) { showPhotoStudio = true }
            KardsButton(linkedLabels.isEmpty ? "Créer une étiquette QR" : "Étiquette \(linkedLabels.first?.code ?? "")",
                        icon: "qrcode.viewfinder", kind: .secondary) {
                if linkedLabels.isEmpty {
                    labelStore.link(code: "PV-\(item.id.uuidString.prefix(6).uppercased())", to: item)
                }
                showLabelPhotosSheet = true
            }
            KardsButton("Exporter la fiche en image", icon: "square.and.arrow.up", kind: .secondary) { exportShowcaseImage() }
        }
    }

    @MainActor
    private func exportShowcaseImage() {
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
