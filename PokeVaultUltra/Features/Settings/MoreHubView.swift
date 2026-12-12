import SwiftUI
import SwiftData

struct MoreHubView: View {
    @Query private var items: [StockItem]

    @State private var showTrade = false
    @State private var showLotSplit = false
    @State private var showOffer = false
    @State private var showPhotoStudio = false
    @State private var showLabels = false
    @State private var showThermalCropper = false
    @State private var showBrocante = false
    @State private var showLotBuyout = false
    @State private var showLiveSelling = false
    @State private var showURSSAF = false
    @State private var insurancePDFURL: URL?

    var body: some View {
        NavigationStack {
            List {
                Section("Collection & Master Sets") {
                    NavigationLink { BinderListView() } label: {
                        toolRow(title: "Classeurs & Master Sets", subtitle: "Suivi visuel de complétion", icon: "books.vertical.fill", tint: PVTheme.accentPrimary)
                    }
                    NavigationLink { WishlistView() } label: {
                        toolRow(title: "Wishlist & Alertes Prix", subtitle: "Seuils d'achat surveillés", icon: "star.fill", tint: PVTheme.warning)
                    }
                    NavigationLink { OpeningTrackerView() } label: {
                        toolRow(title: "Journal d'Ouvertures & ROI", subtitle: "Rentabilité boosters & coffrets", icon: "sparkles", tint: PVTheme.accentViolet)
                    }
                }

                Section("Outils Vendeur & Terrain") {
                    Button { showOffer = true; Haptics.selection() } label: {
                        toolRow(title: "Simulateur d'offres", subtitle: "Lots multi-cartes & marge nette", icon: "function", tint: PVTheme.positive)
                    }
                    Button { showTrade = true; Haptics.selection() } label: {
                        toolRow(title: "Trade Calculator", subtitle: "Équilibrage d'échanges en direct", icon: "arrow.left.arrow.right", tint: .cyan)
                    }
                    Button { showLotSplit = true; Haptics.selection() } label: {
                        toolRow(title: "Dégroupage de lot", subtitle: "Calcul PRU au prorata", icon: "square.split.2x2", tint: .indigo)
                    }
                    Button { showBrocante = true; Haptics.selection() } label: {
                        toolRow(title: "Mode Brocante Hors-Ligne", subtitle: "Deal Check & estimation rapide sans réseau", icon: "tag.fill", tint: .orange)
                    }
                    Button { showLotBuyout = true; Haptics.selection() } label: {
                        toolRow(title: "Rachat de Lot Express", subtitle: "Cote totale + offre max 60 / 65 / 70 %", icon: "shippingbox.and.arrow.backward.fill", tint: PVTheme.positive)
                    }
                    Button { showLiveSelling = true; Haptics.selection() } label: {
                        toolRow(title: "Mode Live Selling", subtitle: "Whatnot / TikTok · Regroupement acheteurs & colis", icon: "video.fill", tint: .pink)
                    }
                    Button { showURSSAF = true; Haptics.selection() } label: {
                        toolRow(title: "URSSAF Pro, Facture & Anti-Faux", subtitle: "Export compta Pro, facture PDF & checklist", icon: "building.columns.fill", tint: PVTheme.warning)
                    }
                    Button { showPhotoStudio = true; Haptics.selection() } label: {
                        toolRow(title: "Studio Photo Vinted", subtitle: "Recadrage 1:1 et 4:5 propre", icon: "photo.artframe", tint: .teal)
                    }
                }

                Section("PDF & Pilotage") {
                    Button { showThermalCropper = true; Haptics.selection() } label: {
                        toolRow(title: "Bordereaux Thermiques 100×150", subtitle: "Découpe auto PDF Vinted (Mondial Relay, Shop2Shop…)", icon: "printer.dotmatrix.filled.and.paper", tint: .mint)
                    }
                    Button { showLabels = true; Haptics.selection() } label: {
                        toolRow(title: "Étiquettes QR (AirPrint)", subtitle: "Impression rapide pour classeurs", icon: "qrcode", tint: PVTheme.accentViolet)
                    }
                    Button {
                        Haptics.selection()
                        let data = InsuranceReportGenerator.generatePDF(items: items)
                        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Dossier_Assurance_PokeVault.pdf")
                        try? data.write(to: url, options: .atomic)
                        insurancePDFURL = url
                    } label: {
                        toolRow(title: "Dossier Assurance PDF", subtitle: "Inventaire valorisé exportable", icon: "doc.richtext.fill", tint: .pink)
                    }
                    NavigationLink { AnalyticsPilotageView() } label: {
                        toolRow(title: "Analytics & Pilotage", subtitle: "Marges, canaux et performances", icon: "chart.bar.xaxis", tint: PVTheme.accentPrimary)
                    }
                }

                Section("Application") {
                    NavigationLink { SettingsView() } label: {
                        toolRow(title: "Réglages & Sécurité", subtitle: "Face ID, sauvegarde JSON & URSSAF", icon: "gearshape.fill", tint: PVTheme.textSecondary)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollIndicators(.hidden)
            .navigationTitle("Outils & Plus")
            .sheet(isPresented: $showTrade) { TradeCalculatorView() }
            .sheet(isPresented: $showLotSplit) { LotSplitView() }
            .sheet(isPresented: $showOffer) { OfferSimulatorView() }
            .sheet(isPresented: $showPhotoStudio) { StudioPhotoView() }
            .sheet(isPresented: $showLabels) { LabelPrinterView(items: items.filter { $0.quantity > 0 }) }
            .sheet(isPresented: $showThermalCropper) { ThermalLabelCropperView() }
            .sheet(isPresented: $showBrocante) { BrocanteHunterView() }
            .sheet(isPresented: $showLotBuyout) { LotBuyoutEstimatorView() }
            .sheet(isPresented: $showLiveSelling) { LiveSellingSessionView() }
            .sheet(isPresented: $showURSSAF) { URSSAFAndInvoiceView() }
            .sheet(item: Binding(
                get: { insurancePDFURL.map { ShareableURL(url: $0) } },
                set: { if $0 == nil { insurancePDFURL = nil } }
            )) { ShareSheet(activityItems: [$0.url]) }
        }
    }

    private func toolRow(title: String, subtitle: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(tint.gradient)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PVTheme.textPrimary)
                Text(subtitle)
                    .font(PVTypography.micro)
                    .foregroundStyle(PVTheme.textSecondary)
            }
        }
        .padding(.vertical, 2)
    }
}
