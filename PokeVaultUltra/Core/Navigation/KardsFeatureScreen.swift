import SwiftData
import SwiftUI

/// Builds the screen of any catalog destination, ready to present in a sheet.
struct KardsFeatureScreen: View {
    let destination: KardsPortalDestination
    /// True when shown inside a merged group: draws the tool itself, not its group.
    var standalone = false
    @Environment(\.dismiss) private var dismiss

    @ViewBuilder
    var body: some View {
        if !standalone, let group = KardsToolGroup.group(containing: destination) {
            KardsToolGroupScreen(group: group, opening: destination)
        } else {
            tool
        }
    }

    @ViewBuilder
    private var tool: some View {
        switch destination {
        case .devinAI: SuperVisionAIView()
        case .authenticity: AuthenticityInspectorView()
        case .preGrading: PreGradingOverlayView()
        case .binderPageScan: BinderPageScannerView()
        case .lotScan: MultiCardLotScanView()
        case .misprint: MisprintDetectorView()
        case .binder3D: Kards3DBinderView()
        case .swipeTinder: KardsStockTriageSwipeView()
        case .terminalWall: KardsTerminalWallView()
        case .collectorHub: KardsCollectorVaultHubView()
        case .masterSet: MasterSetTrackerView()
        case .bindersClassic: BinderListView()
        case .wishlistRadar: WishlistPriceRadarView()
        case .gradingManager: GradingSubmissionManagerView()
        case .businessProHub: KardsBusinessCommercialHubView()
        case .intelligenceSuite: ProIntelligenceSuiteView()
        case .productListings: ProductListingGeneratorView()
        case .urssafInvoice: URSSAFAndInvoiceView()
        case .parcels: ParcelsListView()
        case .clients: ClientsListView()
        case .repricing: RepricingEngineView()
        case .marketTreemap: MarketPulseTreemapView()
        case .sealedEV: SealedEVSimulatorView()
        case .lotBuyout: LotBuyoutEstimatorView()
        case .tradeCalc: TradeCalculatorView()
        case .consignment: KardsConsignmentManagerView()
        case .pdfBackup: KardsFinancialPDFAndBackupView()
        case .carouselMystery: KardsCarouselAndMysteryPackView()
        case .catalogDatabase: KardsCatalogExplorerView()
        case .videoEditor: closable { InteractiveVideoEditorView() }
        case .liveRecorderOBS: LiveVideoRecorderAndOBSView()
        case .socialConnections: SocialAPIConnectionsAndAnalyticsView()
        case .liveBuyerCart: LiveBuyerCartView()
        case .photoStudio: VintedPhotoStudioView()
        case .thermalCropper: ThermalLabelCropperView()
        case .brocanteStealth: BrocanteStealthCounterView()
        case .brocanteHunter: BrocanteHunterView()
        case .openings: OpeningTrackerView()
        case .systemControl: KardsSystemStudioControlView()
        case .settings: closable { SettingsView() }
        case .analytics: closable { AnalyticsPilotageView() }
        case .digitalTwin: DigitalTwinAndMigrationView()
        case .howTo: KardsHowToView()
        case .lotSplit: LotSplitView()
        case .offerSimulator: OfferSimulatorView()
        case .vintedPhotos: StudioPhotoView()
        case .fiscal: closable { FiscalDashboardView() }
        case .qrLabels: KardsQRLabelsScreen()
        case .bluetoothPrinter: BluetoothPrinterView()
        case .liveSelling: LiveSellingSessionView()
        case .parcelProof: ParcelProofHashView()
        case .arbitrageCycles: MarketArbitrageAndCycleView()
        case .liveOverlay: LiveOverlayAndP2PView()
        case .labelScanner: closable { LabelScannerTabView().navigationTitle("Scan d'étiquette").navigationBarTitleDisplayMode(.inline) }
        case .wishlist: closable { WishlistView() }
        case .whatsNewHub: closable { KardsV21HubView() }
        case .smartRepricing: closable { SmartRepricingView() }
        case .insuranceReport: KardsInsuranceReportScreen()
        case .scannerTab, .salesTab, .socialHub: EmptyView()
        }
    }

    /// Wraps screens that have no navigation bar of their own.
    private func closable<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        NavigationStack {
            content()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
                }
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
        }
    }
}

struct KardsQRLabelsScreen: View {
    @Query private var items: [StockItem]

    var body: some View {
        LabelPrinterView(items: items.filter { $0.quantity > 0 })
    }
}

/// Generates the valued inventory PDF, then offers to share it.
struct KardsInsuranceReportScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var items: [StockItem]
    @State private var shared: ShareableURL?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            KardsScreen("Dossier d'assurance") {
                KardsEmptyState(
                    title: "\(items.count) objets à inventorier",
                    message: errorMessage ?? "KARDS crée un PDF avec chaque objet et sa valeur, à garder pour ton assureur."
                )
            } actionBar: {
                KardsButton("Créer le PDF", icon: "doc.richtext.fill") { generate() }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .sheet(item: $shared) { ShareSheet(activityItems: [$0.url]) }
        }
    }

    private func generate() {
        Haptics.selection()
        let data = InsuranceReportGenerator.generatePDF(items: items)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Dossier_Assurance_PokeVault.pdf")
        do {
            try data.write(to: url, options: .atomic)
            shared = ShareableURL(url: url)
        } catch {
            errorMessage = "Le PDF n'a pas pu être créé : \(error.localizedDescription)"
        }
    }
}
