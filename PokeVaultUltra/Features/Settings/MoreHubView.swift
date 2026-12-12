import SwiftUI
import SwiftData

struct MoreHubView: View {
    @Query private var items: [StockItem]

    @State private var showTrade = false
    @State private var showLotSplit = false
    @State private var showOffer = false
    @State private var showPhotoStudio = false
    @State private var showLabels = false
    @State private var showBrocante = false
    @State private var insurancePDFURL: URL?

    var body: some View {
        NavigationStack {
            List {
                Section("Collection & Master Sets") {
                    NavigationLink { BinderListView() } label: {
                        Label("Classeurs & Master Sets", systemImage: "books.vertical.fill")
                    }
                    NavigationLink { WishlistView() } label: {
                        Label("Wishlist & Alertes Prix", systemImage: "star.fill")
                    }
                    NavigationLink { OpeningTrackerView() } label: {
                        Label("Journal d'Ouvertures & ROI", systemImage: "sparkles")
                    }
                }

                Section("Outils Vendeur & Terrain") {
                    Button { showOffer = true } label: {
                        Label("Simulateur d'offres multi-cartes", systemImage: "function")
                    }
                    Button { showTrade = true } label: {
                        Label("Trade Calculator (Échanges)", systemImage: "arrow.left.arrow.right")
                    }
                    Button { showLotSplit = true } label: {
                        Label("Dégroupage de lot (PRU au prorata)", systemImage: "square.split.2x2")
                    }
                    Button { showBrocante = true } label: {
                        Label("Mode Brocante Hors-Ligne", systemImage: "tag.fill")
                    }
                    Button { showPhotoStudio = true } label: {
                        Label("Studio Photo Vinted (1:1 / 4:5)", systemImage: "photo.artframe")
                    }
                }

                Section("PDF & Pilotage") {
                    Button { showLabels = true } label: {
                        Label("Impression d'étiquettes QR (AirPrint)", systemImage: "qrcode")
                    }
                    Button {
                        let data = InsuranceReportGenerator.generatePDF(items: items)
                        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Dossier_Assurance_PokeVault.pdf")
                        try? data.write(to: url, options: .atomic)
                        insurancePDFURL = url
                    } label: {
                        Label("Générer Dossier Assurance PDF", systemImage: "doc.richtext.fill")
                    }
                    NavigationLink { AnalyticsPilotageView() } label: {
                        Label("Analytics & Pilotage financier", systemImage: "chart.bar.xaxis")
                    }
                }

                Section("Application") {
                    NavigationLink { SettingsView() } label: {
                        Label("Réglages, Sauvegardes & Sécurité", systemImage: "gearshape.fill")
                    }
                }
            }
            .navigationTitle("Outils & Plus")
            .sheet(isPresented: $showTrade) { TradeCalculatorView() }
            .sheet(isPresented: $showLotSplit) { LotSplitView() }
            .sheet(isPresented: $showOffer) { OfferSimulatorView() }
            .sheet(isPresented: $showPhotoStudio) { StudioPhotoView() }
            .sheet(isPresented: $showLabels) { LabelPrinterView(items: items.filter { $0.quantity > 0 }) }
            .sheet(isPresented: $showBrocante) { BrocanteHunterView() }
            .sheet(item: Binding(
                get: { insurancePDFURL.map { ShareableURL(url: $0) } },
                set: { if $0 == nil { insurancePDFURL = nil } }
            )) { ShareSheet(activityItems: [$0.url]) }
        }
    }
}
