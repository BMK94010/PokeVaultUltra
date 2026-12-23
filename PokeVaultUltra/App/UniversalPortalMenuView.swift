import SwiftUI
import SwiftData

// MARK: - KARDS Universal Portal (100 % of App Features in 6 Universes + Live Search + Pinned Favorites)

enum KardsPortalDestination: String, Identifiable {
    // 1. IA & Scan
    case devinAI = "devin_ai"
    case scannerTab = "scanner_tab"
    case preGrading = "pre_grading"
    case authenticity = "authenticity"
    case binderPageScan = "binder_page_scan"
    case lotScan = "lot_scan"
    case misprint = "misprint"

    // 2. Vault & Classeur 3D
    case binder3D = "binder_3d"
    case swipeTinder = "swipe_tinder"
    case terminalWall = "terminal_wall"
    case collectorHub = "collector_hub"
    case masterSet = "master_set"
    case bindersClassic = "binders_classic"
    case wishlistRadar = "wishlist_radar"
    case gradingManager = "grading_manager"

    // 3. Business & Pro
    case businessProHub = "business_pro_hub"
    case salesTab = "sales_tab"
    case intelligenceSuite = "intelligence_suite"
    case productListings = "product_listings"
    case urssafInvoice = "urssaf_invoice"
    case parcels = "parcels"
    case clients = "clients"
    case repricing = "repricing"
    case marketTreemap = "market_treemap"
    case sealedEV = "sealed_ev"
    case lotBuyout = "lot_buyout"
    case tradeCalc = "trade_calc"
    case consignment = "consignment"
    case pdfBackup = "pdf_backup"
    case carouselMystery = "carousel_mystery"
    case catalogDatabase = "catalog_database"

    // 4. Studio 9:16 & Réseaux
    case socialHub = "social_hub"
    case videoEditor = "video_editor"
    case liveRecorderOBS = "live_recorder_obs"
    case socialConnections = "social_connections"
    case liveBuyerCart = "live_buyer_cart"
    case photoStudio = "photo_studio"
    case thermalCropper = "thermal_cropper"

    // 5. Sourcing KR & Brocante
    case krSourcing = "kr_sourcing"
    case brocanteStealth = "brocante_stealth"
    case brocanteHunter = "brocante_hunter"
    case openings = "openings"

    // 6. Système & Apparence
    case systemControl = "system_control"
    case settings = "settings"
    case analytics = "analytics"
    case digitalTwin = "digital_twin"

    var id: String { rawValue }
}

struct KardsPortalToolItem: Identifiable {
    let destination: KardsPortalDestination
    let title: String
    let subtitle: String
    let icon: String
    let universe: KardsPortalUniverse
    var id: String { destination.rawValue }
}

enum KardsPortalUniverse: String, CaseIterable, Identifiable {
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

struct UniversalPortalMenuView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    @State private var searchText: String = ""
    @State private var selectedUniverse: KardsPortalUniverse? = nil
    @AppStorage("kards.portal.recentTools") private var recentToolIdsRaw: String = ""
    @Environment(\.kards) private var k
    @State private var activeSheet: KardsPortalDestination? = nil

    private let catalog: [KardsPortalToolItem] = [
        // IA & Scan
        .init(destination: .devinAI, title: "Analyse par Devin", subtitle: "Identifier une carte ou un scellé", icon: "sparkles", universe: .iaScan),
        .init(destination: .scannerTab, title: "Scanner", subtitle: "Ajouter une carte au stock", icon: "camera.viewfinder", universe: .iaScan),
        .init(destination: .authenticity, title: "Authenticité", subtitle: "Repérer une contrefaçon ou un re-scellage", icon: "checkmark.shield.fill", universe: .iaScan),
        .init(destination: .preGrading, title: "Pré-grading", subtitle: "Centrage et note estimée", icon: "ruler.fill", universe: .iaScan),
        .init(destination: .binderPageScan, title: "Scan de page de classeur", subtitle: "9 cartes en une photo", icon: "square.grid.3x3.fill", universe: .iaScan),
        .init(destination: .lotScan, title: "Scan de lot", subtitle: "Estimer plusieurs cartes d'un coup", icon: "rectangle.stack.badge.plus", universe: .iaScan),
        .init(destination: .misprint, title: "Erreurs d'impression", subtitle: "Repérer misprints et swirls", icon: "wand.and.stars", universe: .iaScan),

        // Vault & Classeur 3D
        .init(destination: .binder3D, title: "Classeur", subtitle: "Feuilleter le stock par pages de 9", icon: "book.pages.fill", universe: .vault3D),
        .init(destination: .swipeTinder, title: "Tri rapide", subtitle: "Classer les cartes d'un geste", icon: "hand.draw.fill", universe: .vault3D),
        .init(destination: .terminalWall, title: "Mur de cotes", subtitle: "Toutes les cotes en un tableau", icon: "tablecells.fill", universe: .vault3D),
        .init(destination: .collectorHub, title: "Collection", subtitle: "Pokédex et audit des pièces de valeur", icon: "crown.fill", universe: .vault3D),
        .init(destination: .masterSet, title: "Master set", subtitle: "Progression et coût pour finir un set", icon: "checklist", universe: .vault3D),
        .init(destination: .bindersClassic, title: "Classeurs physiques", subtitle: "Où chaque carte est rangée", icon: "books.vertical.fill", universe: .vault3D),
        .init(destination: .wishlistRadar, title: "Radar wishlist", subtitle: "Alerte quand un prix cible est atteint", icon: "bell.badge.fill", universe: .vault3D),
        .init(destination: .gradingManager, title: "Envois en grading", subtitle: "Suivi des cartes parties", icon: "shippingbox.and.arrow.backward.fill", universe: .vault3D),

        // Business Pro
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

        // Studio 9:16 & Réseaux
        .init(destination: .socialHub, title: "Studio", subtitle: "Préparer TikTok et YouTube Shorts", icon: "play.rectangle.fill", universe: .studio),
        .init(destination: .videoEditor, title: "Montage vidéo", subtitle: "Jauge de valeur et découpe", icon: "film.stack.fill", universe: .studio),
        .init(destination: .liveRecorderOBS, title: "Caméra et OBS", subtitle: "Filmer en 9:16 avec incrustations", icon: "video.fill", universe: .studio),
        .init(destination: .socialConnections, title: "Comptes YouTube et TikTok", subtitle: "Publier directement", icon: "antenna.radiowaves.left.and.right", universe: .studio),
        .init(destination: .liveBuyerCart, title: "Panier de live", subtitle: "Suivre les achats pendant un live", icon: "cart.fill", universe: .studio),
        .init(destination: .photoStudio, title: "Studio photo", subtitle: "Photos propres pour les annonces", icon: "camera.aperture", universe: .studio),
        .init(destination: .thermalCropper, title: "Étiquettes thermiques", subtitle: "Recadrer un bordereau en 10 × 15", icon: "printer.fill", universe: .studio),

        // Sourcing KR & Brocante
        .init(destination: .krSourcing, title: "Sourcing Corée", subtitle: "Prix coréens, conversion et frais", icon: "globe.asia.australia.fill", universe: .sourcing),
        .init(destination: .brocanteStealth, title: "Comptoir brocante", subtitle: "Calculer une marge discrètement", icon: "eye.slash.fill", universe: .sourcing),
        .init(destination: .brocanteHunter, title: "Chasse en brocante", subtitle: "Scan rapide sur le terrain", icon: "binoculars.fill", universe: .sourcing),
        .init(destination: .openings, title: "Journal d'ouvertures", subtitle: "Tirages et coût par carte", icon: "gift.fill", universe: .sourcing),

        // Système & Apparence
        .init(destination: .systemControl, title: "Apparence", subtitle: "Surfaces, mode gaucher, sons", icon: "paintpalette.fill", universe: .system),
        .init(destination: .settings, title: "Réglages", subtitle: "Sauvegarde, sécurité, synchronisation", icon: "gearshape.fill", universe: .system),
        .init(destination: .analytics, title: "Pilotage", subtitle: "Indicateurs du stock et des ventes", icon: "chart.pie.fill", universe: .system),
        .init(destination: .digitalTwin, title: "Export et migration", subtitle: "Sauvegarde locale complète", icon: "externaldrive.fill", universe: .system)
    ]

    /// Everyday words mapped to the wording used in tool titles.
    private static let searchSynonyms: [String: [String]] = [
        "compta": ["bilan", "urssaf", "facture", "tva"],
        "comptabilite": ["bilan", "urssaf", "facture", "tva"],
        "impots": ["urssaf", "tva", "bilan"],
        "sauvegarde": ["backup", "export"],
        "prix": ["cote", "marge"],
        "cotes": ["cote"],
        "base": ["cartes", "scelles"],
        "catalogue": ["base"],
        "japonais": ["jp", "cartes", "scelles"],
        "japon": ["jp", "cartes", "scelles"],
        "vinted": ["vente", "fiche", "colis"],
        "cardmarket": ["vente", "cote"],
        "coreen": ["kr"],
        "coree": ["kr"],
        "video": ["monteur", "studio", "camera"],
        "colis": ["expedition", "bordereau"],
        "envoi": ["expedition", "bordereau"],
        "photo": ["studio photo", "photo"],
        "boite": ["scelles"],
        "etiquette": ["etiquettes", "bordereau"]
    ]

    private var filteredTools: [KardsPortalToolItem] {
        let words = searchText.normalizedForSearch.split(separator: " ").map(String.init)
        return catalog.filter { item in
            let haystack = "\(item.title) \(item.subtitle)".normalizedForSearch
            return words.allSatisfy { word in
                haystack.contains(word)
                    || (Self.searchSynonyms[word] ?? []).contains { haystack.contains($0) }
            }
        }
    }

    private var pinnedTools: [KardsPortalToolItem] {
        container.pinnedPortalToolIds.compactMap { id in catalog.first { $0.id == id } }
    }

    var body: some View {
        let searching = !searchText.isEmpty
        NavigationStack {
            KardsScreen("Tous les outils", spacing: KardsMetrics.s5) {
                KardsSearchField(placeholder: "Rechercher un outil (scan, Vinted, JP, vidéo…)", text: $searchText)

                // Quick 1-tap Universe Filter Bar
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: KardsMetrics.s2) {
                        KardsChip("Tout", isSelected: selectedUniverse == nil) {
                            KardsMotion.animate(KardsMotion.quick) { selectedUniverse = nil }
                        }
                        ForEach(KardsPortalUniverse.allCases) { u in
                            KardsChip(u.rawValue, icon: u.icon, isSelected: selectedUniverse == u) {
                                KardsMotion.animate(KardsMotion.quick) { selectedUniverse = (selectedUniverse == u ? nil : u) }
                            }
                        }
                    }
                    .padding(.horizontal, KardsMetrics.s5)
                }
                .padding(.horizontal, -KardsMetrics.s5)

                if !searching && selectedUniverse == nil && !pinnedTools.isEmpty {
                    shortcutStrip("Épinglés", tools: pinnedTools)
                }
                if !searching && selectedUniverse == nil && !recentTools.isEmpty {
                    shortcutStrip("Récents", tools: recentTools)
                }

                if searching && filteredTools.isEmpty {
                    KardsEmptyState(title: "Aucun outil trouvé", message: "Essaie un autre mot : cote, colis, vidéo, sauvegarde.")
                }

                ForEach(KardsPortalUniverse.allCases.filter { selectedUniverse == nil || selectedUniverse == $0 }) { universe in
                    let tools = filteredTools.filter { $0.universe == universe }
                    if !tools.isEmpty {
                        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                            KardsSection(universe.rawValue)
                            VStack(spacing: 0) {
                                ForEach(Array(tools.enumerated()), id: \.element.id) { index, tool in
                                    toolRow(tool)
                                    if index < tools.count - 1 {
                                        Rectangle().fill(k.line).frame(height: 1).padding(.leading, 52)
                                    }
                                }
                            }
                            .kardsCard(padding: KardsMetrics.s3)
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fermer") { dismiss() }
                }
            }
            .sheet(item: $activeSheet) { dest in
                destinationView(for: dest)
            }
        }
    }

    private func toolRow(_ tool: KardsPortalToolItem) -> some View {
        let isPinned = container.pinnedPortalToolIds.contains(tool.id)
        return Button { open(tool.destination) } label: {
            KardsRow(tool.title, subtitle: tool.subtitle, showsChevron: true) {
                KardsIconBadge(icon: tool.icon, tint: KardsTokens.accent())
            } trailing: {
                if isPinned {
                    Image(systemName: "pin.fill")
                        .font(.footnote)
                        .foregroundStyle(k.textFaint)
                        .accessibilityLabel("Épinglé")
                }
            }
        }
        .buttonStyle(KardsPressStyle(scale: 0.99))
        .contextMenu {
            Button(isPinned ? "Retirer des épinglés" : "Épingler", systemImage: isPinned ? "pin.slash" : "pin") {
                togglePin(tool.id)
            }
        }
        .accessibilityAction(named: isPinned ? "Retirer des épinglés" : "Épingler") { togglePin(tool.id) }
    }

    private func shortcutStrip(_ title: String, tools: [KardsPortalToolItem]) -> some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            KardsMicroLabel(text: title)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: KardsMetrics.s2) {
                    ForEach(tools) { tool in
                        KardsChip(tool.title, icon: tool.icon) { open(tool.destination) }
                    }
                }
                .padding(.horizontal, KardsMetrics.s5)
            }
            .padding(.horizontal, -KardsMetrics.s5)
        }
    }

    private func togglePin(_ id: String) {
        if let idx = container.pinnedPortalToolIds.firstIndex(of: id) {
            container.pinnedPortalToolIds.remove(at: idx)
        } else {
            container.pinnedPortalToolIds.insert(id, at: 0)
            if container.pinnedPortalToolIds.count > 6 {
                container.pinnedPortalToolIds = Array(container.pinnedPortalToolIds.prefix(6))
            }
        }
        Haptics.selection()
    }

    private var recentTools: [KardsPortalToolItem] {
        recentToolIdsRaw.split(separator: ",").compactMap { id in catalog.first { $0.id == String(id) } }
    }

    private func open(_ dest: KardsPortalDestination) {
        var recents = recentToolIdsRaw.split(separator: ",").map(String.init).filter { $0 != dest.rawValue }
        recents.insert(dest.rawValue, at: 0)
        recentToolIdsRaw = recents.prefix(5).joined(separator: ",")
        Haptics.selection()
        switch dest {
        case .scannerTab:
            container.selectedTab = .scanner
            dismiss()
        case .salesTab:
            container.selectedTab = .sales
            dismiss()
        case .socialHub:
            container.selectedTab = .social
            dismiss()
        default:
            activeSheet = dest
        }
    }

    @ViewBuilder
    private func destinationView(for dest: KardsPortalDestination) -> some View {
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
        case .krSourcing: KRSourcingHubView()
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
