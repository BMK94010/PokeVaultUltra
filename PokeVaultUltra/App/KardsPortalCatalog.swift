import SwiftUI

enum KardsPortalDestination: String, Identifiable {
    case devinAI = "devin_ai", scannerTab = "scanner_tab", preGrading = "pre_grading"
    case authenticity = "authenticity", binderPageScan = "binder_page_scan"
    case lotScan = "lot_scan", misprint = "misprint"

    case binder3D = "binder_3d", swipeTinder = "swipe_tinder", terminalWall = "terminal_wall"
    case collectorHub = "collector_hub", masterSet = "master_set", bindersClassic = "binders_classic"
    case wishlistRadar = "wishlist_radar", gradingManager = "grading_manager"

    case businessProHub = "business_pro_hub", salesTab = "sales_tab", intelligenceSuite = "intelligence_suite"
    case productListings = "product_listings", urssafInvoice = "urssaf_invoice", parcels = "parcels"
    case clients = "clients", repricing = "repricing", marketTreemap = "market_treemap"
    case sealedEV = "sealed_ev", lotBuyout = "lot_buyout", tradeCalc = "trade_calc"
    case consignment = "consignment", pdfBackup = "pdf_backup", carouselMystery = "carousel_mystery"
    case catalogDatabase = "catalog_database"

    case socialHub = "social_hub", videoEditor = "video_editor", liveRecorderOBS = "live_recorder_obs"
    case socialConnections = "social_connections", liveBuyerCart = "live_buyer_cart"
    case photoStudio = "photo_studio", thermalCropper = "thermal_cropper"

    case brocanteStealth = "brocante_stealth", brocanteHunter = "brocante_hunter", openings = "openings"

    case systemControl = "system_control", settings = "settings", analytics = "analytics", digitalTwin = "digital_twin"

    var id: String { rawValue }
}

struct KardsPortalToolItem: Identifiable, Sendable {
    let destination: KardsPortalDestination
    let title: String
    let subtitle: String
    let icon: String
    let universe: KardsPortalUniverse
    var id: String { destination.rawValue }
}

enum KardsPortalUniverse: String, CaseIterable, Identifiable, Sendable {
    case iaScan = "Scan"
    case vault3D = "Collection"
    case business = "Vente"
    case studio = "Studio"
    case sourcing = "Sourcing"
    case system = "Réglages"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .iaScan:   return "sparkles"
        case .vault3D:  return "square.stack.3d.up.fill"
        case .business: return "chart.line.uptrend.xyaxis"
        case .studio:   return "play.rectangle.fill"
        case .sourcing: return "globe.asia.australia.fill"
        case .system:   return "slider.horizontal.3"
        }
    }
}

enum KardsPortalCatalog {
    static let tools: [KardsPortalToolItem] = [
        .init(destination: .devinAI, title: "Analyse par Devin", subtitle: "Identifier une carte ou un scellé", icon: "sparkles", universe: .iaScan),
        .init(destination: .scannerTab, title: "Scanner", subtitle: "Ajouter une carte au stock", icon: "camera.viewfinder", universe: .iaScan),
        .init(destination: .authenticity, title: "Authenticité", subtitle: "Repérer une contrefaçon ou un re-scellage", icon: "checkmark.shield.fill", universe: .iaScan),
        .init(destination: .preGrading, title: "Pré-grading", subtitle: "Centrage et note estimée", icon: "ruler.fill", universe: .iaScan),
        .init(destination: .binderPageScan, title: "Scan de page de classeur", subtitle: "9 cartes en une photo", icon: "square.grid.3x3.fill", universe: .iaScan),
        .init(destination: .lotScan, title: "Scan de lot", subtitle: "Estimer plusieurs cartes d'un coup", icon: "rectangle.stack.badge.plus", universe: .iaScan),
        .init(destination: .misprint, title: "Erreurs d'impression", subtitle: "Repérer misprints et swirls", icon: "wand.and.stars", universe: .iaScan),
        .init(destination: .binder3D, title: "Classeur", subtitle: "Feuilleter le stock par pages de 9", icon: "book.pages.fill", universe: .vault3D),
        .init(destination: .swipeTinder, title: "Tri rapide", subtitle: "Classer les cartes d'un geste", icon: "hand.draw.fill", universe: .vault3D),
        .init(destination: .terminalWall, title: "Mur de cotes", subtitle: "Toutes les cotes en un tableau", icon: "tablecells.fill", universe: .vault3D),
        .init(destination: .collectorHub, title: "Collection", subtitle: "Pokédex et audit des pièces de valeur", icon: "crown.fill", universe: .vault3D),
        .init(destination: .masterSet, title: "Master set", subtitle: "Progression et coût pour finir un set", icon: "checklist", universe: .vault3D),
        .init(destination: .bindersClassic, title: "Classeurs physiques", subtitle: "Où chaque carte est rangée", icon: "books.vertical.fill", universe: .vault3D),
        .init(destination: .wishlistRadar, title: "Radar wishlist", subtitle: "Alerte quand un prix cible est atteint", icon: "bell.badge.fill", universe: .vault3D),
        .init(destination: .gradingManager, title: "Envois en grading", subtitle: "Suivi des cartes parties", icon: "shippingbox.and.arrow.backward.fill", universe: .vault3D),
        .init(destination: .businessProHub, title: "Arbitrage", subtitle: "Marge par plateforme et liste de préparation", icon: "building.columns.fill", universe: .business),
        .init(destination: .salesTab, title: "Ventes", subtitle: "Chiffre d'affaires, colis, clients", icon: "eurosign.circle.fill", universe: .business),
        .init(destination: .intelligenceSuite, title: "Analyses", subtitle: "Liquidité, prix plancher, rentabilité", icon: "brain.head.profile", universe: .business),
        .init(destination: .productListings, title: "Fiches produit", subtitle: "Textes d'annonce prêts à coller", icon: "doc.text.fill", universe: .business),
        .init(destination: .urssafInvoice, title: "URSSAF et factures", subtitle: "Livre des recettes", icon: "doc.richtext.fill", universe: .business),
        .init(destination: .parcels, title: "Colis", subtitle: "Préparer et suivre les envois", icon: "shippingbox.fill", universe: .business),
        .init(destination: .clients, title: "Clients", subtitle: "Historique des acheteurs", icon: "person.2.fill", universe: .business),
        .init(destination: .repricing, title: "Ajustement des prix", subtitle: "Réaligner les prix sur les cotes", icon: "arrow.triangle.2.circlepath", universe: .business),
        .init(destination: .marketTreemap, title: "Carte du marché", subtitle: "Où se concentre la valeur du stock", icon: "square.grid.2x2.fill", universe: .business),
        .init(destination: .sealedEV, title: "Ouvrir ou garder", subtitle: "Rentabilité d'un scellé", icon: "chart.bar.fill", universe: .business),
        .init(destination: .lotBuyout, title: "Rachat de lot", subtitle: "Calculer une offre", icon: "banknote.fill", universe: .business),
        .init(destination: .tradeCalc, title: "Échange", subtitle: "Comparer deux côtés d'un échange", icon: "arrow.left.arrow.right", universe: .business),
        .init(destination: .consignment, title: "Dépôt-vente", subtitle: "Commissions et reversements", icon: "person.badge.key.fill", universe: .business),
        .init(destination: .pdfBackup, title: "Bilan et sauvegarde", subtitle: "PDF comptable et fichier .kards", icon: "doc.badge.arrow.up.fill", universe: .business),
        .init(destination: .catalogDatabase, title: "Base de cartes et scellés", subtitle: "Cartes FR et JP, scellés, cotes", icon: "cylinder.split.1x2.fill", universe: .business),
        .init(destination: .carouselMystery, title: "Carrousel et mystery", subtitle: "Images 9:16 et lots mystère", icon: "rectangle.on.rectangle.angled", universe: .studio),
        .init(destination: .socialHub, title: "Studio", subtitle: "Préparer TikTok et YouTube Shorts", icon: "play.rectangle.fill", universe: .studio),
        .init(destination: .videoEditor, title: "Montage vidéo", subtitle: "Jauge de valeur et découpe", icon: "film.stack.fill", universe: .studio),
        .init(destination: .liveRecorderOBS, title: "Caméra et OBS", subtitle: "Filmer en 9:16 avec incrustations", icon: "video.fill", universe: .studio),
        .init(destination: .socialConnections, title: "Comptes YouTube et TikTok", subtitle: "Publier directement", icon: "antenna.radiowaves.left.and.right", universe: .studio),
        .init(destination: .liveBuyerCart, title: "Panier de live", subtitle: "Suivre les achats pendant un live", icon: "cart.fill", universe: .studio),
        .init(destination: .photoStudio, title: "Studio photo", subtitle: "Photos propres pour les annonces", icon: "camera.aperture", universe: .studio),
        .init(destination: .thermalCropper, title: "Étiquettes thermiques", subtitle: "Recadrer un bordereau en 10 × 15", icon: "printer.fill", universe: .studio),
        .init(destination: .brocanteStealth, title: "Comptoir brocante", subtitle: "Calculer une marge discrètement", icon: "eye.slash.fill", universe: .sourcing),
        .init(destination: .brocanteHunter, title: "Chasse en brocante", subtitle: "Scan rapide sur le terrain", icon: "binoculars.fill", universe: .sourcing),
        .init(destination: .openings, title: "Journal d'ouvertures", subtitle: "Tirages et coût par carte", icon: "gift.fill", universe: .sourcing),
        .init(destination: .systemControl, title: "Apparence", subtitle: "Surfaces, mode gaucher, sons", icon: "paintpalette.fill", universe: .system),
        .init(destination: .settings, title: "Réglages", subtitle: "Sauvegarde, sécurité, synchronisation", icon: "gearshape.fill", universe: .system),
        .init(destination: .analytics, title: "Pilotage", subtitle: "Indicateurs du stock et des ventes", icon: "chart.pie.fill", universe: .system),
        .init(destination: .digitalTwin, title: "Export et migration", subtitle: "Sauvegarde locale complète", icon: "externaldrive.fill", universe: .system)
    ]

    static let searchSynonyms: [String: [String]] = [
        "compta": ["bilan", "urssaf", "facture", "tva"],
        "comptabilite": ["bilan", "urssaf", "facture", "tva"],
        "impots": ["urssaf", "tva", "bilan"],
        "sauvegarde": ["backup", "export"],
        "prix": ["cote", "marge"], "cotes": ["cote"],
        "base": ["cartes", "scelles"], "catalogue": ["base"],
        "japonais": ["jp", "cartes", "scelles"], "japon": ["jp", "cartes", "scelles"],
        "vinted": ["vente", "fiche", "colis"], "cardmarket": ["vente", "cote"],
        "video": ["monteur", "studio", "camera"],
        "colis": ["expedition", "bordereau"], "envoi": ["expedition", "bordereau"],
        "photo": ["studio photo", "photo"], "boite": ["scelles"],
        "etiquette": ["etiquettes", "bordereau"]
    ]

    @MainActor @ViewBuilder
    static func destinationView(for dest: KardsPortalDestination) -> some View {
        switch dest {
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
        case .videoEditor: InteractiveVideoEditorView()
        case .liveRecorderOBS: LiveVideoRecorderAndOBSView()
        case .socialConnections: SocialAPIConnectionsAndAnalyticsView()
        case .liveBuyerCart: LiveBuyerCartView()
        case .photoStudio: LiveCardPhotoStudioView()
        case .thermalCropper: ThermalLabelCropperView()
        case .brocanteStealth: BrocanteStealthCounterView()
        case .brocanteHunter: BrocanteHunterView()
        case .openings: OpeningTrackerView()
        case .systemControl: KardsSystemStudioControlView()
        case .settings: SettingsView()
        case .analytics: AnalyticsPilotageView()
        case .digitalTwin: DigitalTwinAndMigrationView()
        case .scannerTab, .salesTab, .socialHub: EmptyView()
        }
    }
}
