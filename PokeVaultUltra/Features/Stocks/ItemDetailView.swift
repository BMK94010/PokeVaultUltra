import SwiftUI
import SwiftData
import Charts

struct ItemDetailView: View {
    @Environment(\.modelContext) private var modelContext
    let item: StockItem

    @State private var showEdit = false
    @State private var showQuickSale = false
    @State private var showVintedListing = false
    @State private var showVintedBridge = false
    @State private var showPhotoStudio = false
    @State private var showFlipCompare = false
    @State private var show3DViewer = false
    @State private var showLabelPhotosSheet = false
    @StateObject private var labelStore = CardLabelLinkStore.shared
    @State private var showcaseShareURL: URL?
    @State private var gradingCompany: GradingCompany = .psa
    @State private var estimatedGradedPrice: Double = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if item.quantity == 0 && !item.activeListedPlatforms.isEmpty {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(PVTheme.warning)
                        Text("Anti-Double Vente : qté 0 mais toujours listée sur \(item.activeListedPlatforms.map(\.label).joined(separator: ", ")).")
                            .font(PVTypography.caption)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(PVTheme.warning.opacity(0.15))
                    .clipShape(RoundedRectangle(cornerRadius: PVTheme.cornerMedium))
                }

                HStack(alignment: .top, spacing: 14) {
                    AsyncCachedImage(
                        urlString: item.imageURLString,
                        localFilename: item.localImageFilename,
                        fallbackText: item.name
                    )
                    .frame(width: 120)
                    .aspectRatio(PVTheme.cardAspectRatio, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: PVTheme.cornerSmall))

                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.name)
                            .font(.title3.bold())
                            .foregroundStyle(PVTheme.textPrimary)
                        Text("\(item.setName)\(item.cardNumber.map { " • #\($0)" } ?? "")")
                            .font(PVTypography.caption)
                            .foregroundStyle(PVTheme.textSecondary)

                        HStack(spacing: 6) {
                            StatusBadge(text: item.condition.code, color: item.condition.badgeColor)
                            StatusBadge(text: item.language.shortCode, color: PVTheme.accentPrimary)
                            if !item.storageLocation.isEmpty {
                                StatusBadge(text: item.storageLocation, color: .purple)
                            }
                        }

                        Spacer()

                        Text("Qté : \(item.quantity) • \(item.stockBucket.label)")
                            .font(PVTypography.caption)
                            .foregroundStyle(PVTheme.textSecondary)
                    }
                    Spacer()
                }
                .pvCardSurface()

                if item.itemType == .sealedProduct {
                    Kards3DSealedBoxView(name: item.name, category: item.sealedCategory ?? .other,
                                         tint: PVTheme.accentPrimary, background: PVTheme.bgElevated)
                        .frame(height: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                } else {
                    KardsItemQuotePanel(item: item)

                    Button {
                        show3DViewer = true
                        Haptics.selection()
                    } label: {
                        Label("Voir la carte en 3D", systemImage: "rotate.3d")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(PVTheme.accentPrimary.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .foregroundStyle(PVTheme.accentPrimary)
                    }
                    .buttonStyle(.plain)
                    .sheet(isPresented: $show3DViewer) {
                        Kards3DCardViewer(title: item.name,
                                          subtitle: "\(item.setName)\(item.cardNumber.map { " · \($0)" } ?? "")",
                                          rarity: item.rarity ?? "",
                                          imageURLString: item.imageURLString,
                                          localFilename: item.localImageFilename)
                    }
                }

                Button {
                    showFlipCompare = true
                    Haptics.selection()
                } label: {
                    Label("Flip 3D Recto/Verso & Comparateur Rideau", systemImage: "rectangle.portrait.and.arrow.right")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(PVTheme.accentPrimary.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(PVTheme.accentPrimary)
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $showFlipCompare) {
                    KardsCardFlipAndCompareView(item: item)
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    MetricCard(title: "PRU unitaire", value: item.purchasePriceUnit.formattedEUR())
                    MetricCard(title: "Cote marché", value: item.marketQuoteUnit.formattedEUR())
                    MetricCard(title: "Prix vente cible", value: item.effectiveSalePriceUnit.formattedEUR())
                    MetricCard(
                        title: "Plus-value latente",
                        value: item.unrealizedProfitTotal.formattedSignedEUR(),
                        deltaText: item.unrealizedProfitPercent.formattedSignedPercent(),
                        deltaPositive: item.unrealizedProfitTotal >= 0
                    )
                }

                if let history = item.priceHistory, history.count >= 2 {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Historique de cote")
                            .font(PVTypography.cardTitle)
                        Chart(history.sorted { $0.date < $1.date }) { snap in
                            LineMark(
                                x: .value("Date", snap.date),
                                y: .value("Cote", snap.valueEUR)
                            )
                            .foregroundStyle(PVTheme.accentPrimary)
                        }
                        .frame(height: 140)
                    }
                    .pvCardSurface()
                }

                // Grading ROI Calculator inline
                if item.itemType == .singleCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Simulateur Rentabilité Grading")
                            .font(PVTypography.cardTitle)
                        Picker("Société", selection: $gradingCompany) {
                            ForEach(GradingCompany.allCases) { g in Text(g.label).tag(g) }
                        }
                        .pickerStyle(.segmented)

                        HStack {
                            Text("Valeur estimée gradée (€)")
                                .font(PVTypography.caption)
                            Spacer()
                            TextField("0", value: $estimatedGradedPrice, format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 90)
                                .textFieldStyle(.roundedBorder)
                        }

                        let roi = GradingROICalculator.evaluate(
                            rawValueEUR: item.effectiveValuationUnit,
                            estimatedGradedValueEUR: estimatedGradedPrice,
                            company: gradingCompany
                        )
                        HStack {
                            Text("Gain net estimé : \(roi.netGainEUR.formattedSignedEUR())")
                                .font(.subheadline.bold())
                                .foregroundStyle(roi.isWorthGrading ? PVTheme.positive : PVTheme.negative)
                                .currencyStyle()
                            Spacer()
                            StatusBadge(
                                text: roi.isWorthGrading ? "Rentable" : "À éviter",
                                color: roi.isWorthGrading ? PVTheme.positive : PVTheme.negative
                            )
                        }
                    }
                    .pvCardSurface()
                }

                // Actions
                VStack(spacing: 10) {

                    HStack(spacing: 10) {
                        Button {
                            showVintedListing = true
                        } label: {
                            Label("Annonce Vinted", systemImage: "doc.text.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            showVintedBridge = true
                        } label: {
                            Label("Pont Vinted", systemImage: "safari.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.teal)
                    }

                    Button {
                        QoLClipboardHelper.launchDirectInVintedApp(item: item)
                    } label: {
                        Label("Ouvrir direct dans l'app Vinted (texte + photo prêts)", systemImage: "arrow.up.forward.app.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(red: 0.0, green: 0.47, blue: 0.51))

                    Button {
                        item.isPersonal.toggle()
                        item.updatedAt = Date()
                        try? modelContext.save()
                        Haptics.selection()
                    } label: {
                        HStack {
                            Image(systemName: item.isPersonal ? "heart.fill" : "briefcase.fill")
                            Text(item.isPersonal ? "Espace : Perso (Collection PC) · Passer en Pro" : "Espace : Pro (Revente) · Passer en Perso")
                                .font(.caption.weight(.semibold))
                            Spacer()
                            Image(systemName: "arrow.left.arrow.right")
                                .font(.caption2)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .foregroundStyle(item.isPersonal ? Color.cyan : Color.orange)
                        .background(PVTheme.bgSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(PVTheme.borderSubtle, lineWidth: 1))
                    }

                    Button {
                        showPhotoStudio = true
                    } label: {
                        Label("Photo Live / Associer photo réelle", systemImage: "camera.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(PVTheme.accentPrimary)

                    let linkedLabels = labelStore.links(for: item.id)
                    Button {
                        if linkedLabels.isEmpty {
                            let autoCode = "PV-\(item.id.uuidString.prefix(6).uppercased())"
                            labelStore.link(code: autoCode, to: item)
                        }
                        showLabelPhotosSheet = true
                        Haptics.selection()
                    } label: {
                        Label(
                            linkedLabels.isEmpty
                                ? "Créer / Relier une étiquette QR → Photos"
                                : "Étiquette \(linkedLabels.first?.code ?? "") → Photos & QR",
                            systemImage: "qrcode.viewfinder"
                        )
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.indigo)

                    Button {
                        exportShowcaseImage()
                    } label: {
                        Label("Exporter Fiche Vitrine (Story)", systemImage: "sparkles.rectangle.stack")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding()
        }
        .background(PVTheme.bgPrimary)
        .safeAreaInset(edge: .bottom) {
            // Primary action stays within thumb reach whatever the scroll position.
            if item.quantity > 0 {
                Button {
                    showQuickSale = true
                    Haptics.selection()
                } label: {
                    Text("Vendre cet article")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .foregroundStyle(KardsTokens.onAccent)
                        .background(PVTheme.accentPrimary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(PVTheme.bgPrimary)
            }
        }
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
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: PVTheme.accentPrimary.opacity(0.4), radius: 20, y: 10)

            VStack(spacing: 6) {
                Text(item.name)
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                Text("\(item.setName)\(item.cardNumber.map { " · #\($0)" } ?? "") · \(item.language.shortCode) · \(item.condition.code)")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
                if item.effectiveSalePriceUnit > 0 {
                    Text(item.effectiveSalePriceUnit.formattedEUR())
                        .kardsFont(28, weight: .black, design: .rounded)
                        .foregroundStyle(PVTheme.positive)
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
