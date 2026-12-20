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
    case iaScan = "IA & Scan"
    case vault3D = "Vault 3D"
    case business = "Business Pro"
    case studio = "Studio 9:16"
    case sourcing = "KR & Brocante"
    case system = "Système"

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
    @AppStorage("kards.portal.recentTools") private var recentToolIdsRaw: String = ""
    @State private var selectedUniverse: KardsPortalUniverse? = nil
    @State private var activeSheet: KardsPortalDestination? = nil

    private let catalog: [KardsPortalToolItem] = [
        // IA & Scan
        .init(destination: .devinAI, title: "Devin Vision IA", subtitle: "4 sessions FR / KR / Scellé", icon: "sparkles", universe: .iaScan),
        .init(destination: .scannerTab, title: "Scanner AR + Photo→Carte", subtitle: "Auto-Devin & association photo", icon: "camera.viewfinder", universe: .iaScan),
        .init(destination: .authenticity, title: "Authenticité & Contrefaçon", subtitle: "Contrôle texture & re-scellé", icon: "checkmark.shield.fill", universe: .iaScan),
        .init(destination: .preGrading, title: "Pré-Grading & Centrage", subtitle: "Mesure PSA / PCA", icon: "ruler.fill", universe: .iaScan),
        .init(destination: .binderPageScan, title: "Scan Page Classeur 3×3", subtitle: "9 cartes en une capture", icon: "square.grid.3x3.fill", universe: .iaScan),
        .init(destination: .lotScan, title: "Scan Multi-Cartes Lot", subtitle: "Estimation lot rapide", icon: "rectangle.stack.badge.plus", universe: .iaScan),
        .init(destination: .misprint, title: "Détecteur Misprint & Swirls", subtitle: "Erreurs d'impression rares", icon: "wand.and.stars", universe: .iaScan),

        // Vault & Classeur 3D
        .init(destination: .binder3D, title: "Classeur 3D Feuilletable", subtitle: "Pages 3×3 & Mode Musée", icon: "book.pages.fill", universe: .vault3D),
        .init(destination: .swipeTinder, title: "Tri Rapide Gestuel", subtitle: "Swipe Vinted / Perso / Grading", icon: "hand.draw.fill", universe: .vault3D),
        .init(destination: .terminalWall, title: "Mur de Cotes Boursier", subtitle: "Tableau pro temps réel", icon: "tablecells.fill", universe: .vault3D),
        .init(destination: .collectorHub, title: "Collection & Master Sets", subtitle: "Pokédex 1025 · Audit > 50 €", icon: "crown.fill", universe: .vault3D),
        .init(destination: .masterSet, title: "Suivi Master Set", subtitle: "Progression par série", icon: "checklist", universe: .vault3D),
        .init(destination: .bindersClassic, title: "Classeurs Physiques", subtitle: "Adresses B1-P01", icon: "books.vertical.fill", universe: .vault3D),
        .init(destination: .wishlistRadar, title: "Radar Prix & Wishlist", subtitle: "Alertes seuils FR / KR", icon: "bell.badge.fill", universe: .vault3D),
        .init(destination: .gradingManager, title: "Suivi Envois Grading", subtitle: "PSA · PCA · CollectAura", icon: "shippingbox.and.arrow.backward.fill", universe: .vault3D),

        // Business Pro
        .init(destination: .businessProHub, title: "Arbitrage & Pick-List Pro", subtitle: "Marge 5 plateformes · TVA · Salon", icon: "building.columns.fill", universe: .business),
        .init(destination: .salesTab, title: "Ventes & Expéditions", subtitle: "CA · Marges · Commandes", icon: "eurosign.circle.fill", universe: .business),
        .init(destination: .intelligenceSuite, title: "Intelligence & 10 Moteurs", subtitle: "Liquidité · Plancher Vinted · ROI", icon: "brain.head.profile", universe: .business),
        .init(destination: .productListings, title: "Fiches Produit 1-Tap", subtitle: "pokepoka.com & Vinted Pro/Perso", icon: "doc.text.fill", universe: .business),
        .init(destination: .urssafInvoice, title: "URSSAF & Factures", subtitle: "Livre des recettes légal", icon: "doc.richtext.fill", universe: .business),
        .init(destination: .parcels, title: "Colis & Suivis", subtitle: "Mondial Relay · La Poste", icon: "shippingbox.fill", universe: .business),
        .init(destination: .clients, title: "CRM Clients Fidèles", subtitle: "Historique acheteurs", icon: "person.2.fill", universe: .business),
        .init(destination: .repricing, title: "Moteur Repricing Auto", subtitle: "Ajustement cotes +15 %", icon: "arrow.triangle.2.circlepath", universe: .business),
        .init(destination: .marketTreemap, title: "Treemap Marché FR/KR", subtitle: "Pulsations du vault", icon: "square.grid.2x2.fill", universe: .business),
        .init(destination: .sealedEV, title: "Scellé vs Ouvrir EV", subtitle: "Rentabilité display & coffret", icon: "chart.bar.fill", universe: .business),
        .init(destination: .lotBuyout, title: "Offre Cash Rachat Lot", subtitle: "Estimation 55–70 %", icon: "banknote.fill", universe: .business),
        .init(destination: .tradeCalc, title: "Calculateur d'Échange", subtitle: "Équité Trade-In", icon: "arrow.left.arrow.right", universe: .business),
        .init(destination: .consignment, title: "Dépôt-Vente", subtitle: "Commissions & reversements", icon: "person.badge.key.fill", universe: .business),
        .init(destination: .pdfBackup, title: "Bilan PDF & Backup .kards", subtitle: "Comptable 1 page · Export JSON", icon: "doc.badge.arrow.up.fill", universe: .business),
        .init(destination: .catalogDatabase, title: "Base Cartes & Scellés", subtitle: "FR · KR · cotes · photos scellés", icon: "cylinder.split.1x2.fill", universe: .business),
        .init(destination: .carouselMystery, title: "Carrousel 9:16 & Mystery", subtitle: "Slide TikTok HD · EV Packs", icon: "rectangle.on.rectangle.angled", universe: .studio),

        // Studio 9:16 & Réseaux
        .init(destination: .socialHub, title: "Studio Réseaux 9:16", subtitle: "TikTok & YouTube Shorts", icon: "play.rectangle.fill", universe: .studio),
        .init(destination: .videoEditor, title: "Monteur Jauge +XX €", subtitle: "Multi-Boosters ~1 min · ASMR", icon: "film.stack.fill", universe: .studio),
        .init(destination: .liveRecorderOBS, title: "Caméra 9:16 & OBS", subtitle: "Overlay cotes Wi-Fi PC", icon: "video.fill", universe: .studio),
        .init(destination: .socialConnections, title: "API YouTube & TikTok", subtitle: "Upload direct & publishAt", icon: "antenna.radiowaves.left.and.right", universe: .studio),
        .init(destination: .liveBuyerCart, title: "Box Break / Panier Live", subtitle: "Multi-acheteurs TikTok", icon: "cart.fill", universe: .studio),
        .init(destination: .photoStudio, title: "Studio Photo Live", subtitle: "Clichés propres Vinted", icon: "camera.aperture", universe: .studio),
        .init(destination: .thermalCropper, title: "Étiquettes Thermiques", subtitle: "Recadrage PDF 10×15", icon: "printer.fill", universe: .studio),

        // Sourcing KR & Brocante
        .init(destination: .krSourcing, title: "Sourcing Corée KRW→EUR", subtitle: "Bunjang · Naver · Douane", icon: "globe.asia.australia.fill", universe: .sourcing),
        .init(destination: .brocanteStealth, title: "Comptoir Brocante Discret", subtitle: "Marge cachée au vendeur", icon: "eye.slash.fill", universe: .sourcing),
        .init(destination: .brocanteHunter, title: "Chasseur Brocante", subtitle: "Scan rapide terrain", icon: "binoculars.fill", universe: .sourcing),
        .init(destination: .openings, title: "Journal d'Ouvertures", subtitle: "Suivi tirages & PRU", icon: "gift.fill", universe: .sourcing),

        // Système & Apparence
        .init(destination: .systemControl, title: "Apparence & Surfaces", subtitle: "4 thèmes · Gaucher · Face ID", icon: "paintpalette.fill", universe: .system),
        .init(destination: .settings, title: "Réglages Complets", subtitle: "URSSAF · Sync · Backup", icon: "gearshape.fill", universe: .system),
        .init(destination: .analytics, title: "Pilotage & Analytics", subtitle: "KPIs avancés", icon: "chart.pie.fill", universe: .system),
        .init(destination: .digitalTwin, title: "Export & Migration", subtitle: "Sauvegarde locale", icon: "externaldrive.fill", universe: .system)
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
            guard selectedUniverse == nil || item.universe == selectedUniverse else { return false }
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
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)

        NavigationStack {
            ZStack {
                theme.canvas.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        // Top quick theme + workspace switcher strip
                        HStack(spacing: 10) {
                            KardsMonogram(size: 26, accent: accent)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("PORTAIL KARDS")
                                    .kardsFont(13, weight: .bold, design: .monospaced)
                                    .tracking(2)
                                    .foregroundStyle(theme.textPrimary)
                                Text("\(catalog.count) modules · 100 % des fonctions")
                                    .font(.caption)
                                    .foregroundStyle(theme.textSecondary)
                            }
                            Spacer()
                            Button {
                                withAnimation(KardsMotion.snappy) {
                                    container.surfaceTheme = container.surfaceTheme == .papierMineral ? .obsidianPro : .papierMineral
                                }
                                Haptics.selection()
                            } label: {
                                Image(systemName: theme.isLight ? "moon.fill" : "sun.max.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(theme.textPrimary)
                                    .frame(width: 36, height: 36)
                                    .background(theme.surfaceElevated, in: Circle())
                            }
                        }
                        .padding(.horizontal, 16)

                        // Pinned favorites (when not searching)
                        if searchText.isEmpty && selectedUniverse == nil && !pinnedTools.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("ÉPINGLÉS")
                                    .kardsFont(10.5, weight: .bold, design: .monospaced)
                                    .tracking(1.4)
                                    .foregroundStyle(theme.textSecondary)
                                    .padding(.horizontal, 16)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 10) {
                                        ForEach(pinnedTools) { tool in
                                            Button { open(tool.destination) } label: {
                                                HStack(spacing: 8) {
                                                    Image(systemName: tool.icon)
                                                        .foregroundStyle(accent)
                                                    Text(tool.title)
                                                        .font(.caption.weight(.semibold))
                                                        .foregroundStyle(theme.textPrimary)
                                                        .lineLimit(1)
                                                }
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 9)
                                                .background(theme.surface, in: Capsule())
                                                .overlay(Capsule().strokeBorder(accent.opacity(0.35), lineWidth: 0.8))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.horizontal, 16)
                                }
                            }
                        }

                        if searchText.isEmpty && selectedUniverse == nil && !recentTools.isEmpty {
                            recentStrip(theme: theme)
                        }

                        // Universe filter pills
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                universeChip(title: "Tout", icon: "square.grid.2x2", active: selectedUniverse == nil, accent: accent, theme: theme) {
                                    selectedUniverse = nil
                                }
                                ForEach(KardsPortalUniverse.allCases) { uni in
                                    universeChip(title: uni.rawValue, icon: uni.icon, active: selectedUniverse == uni, accent: accent, theme: theme) {
                                        selectedUniverse = uni
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                        }

                        // 2-Column Commercial Tool Grid
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            ForEach(filteredTools) { tool in
                                let isPinned = container.pinnedPortalToolIds.contains(tool.id)
                                Button { open(tool.destination) } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            Image(systemName: tool.icon)
                                                .kardsFont(16, weight: .semibold)
                                                .foregroundStyle(accent)
                                                .frame(width: 34, height: 34)
                                                .background(accent.opacity(0.13), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                            Spacer()
                                            if isPinned {
                                                Image(systemName: "pin.fill")
                                                    .kardsFont(10)
                                                    .foregroundStyle(theme.textSecondary)
                                            }
                                        }
                                        Text(tool.title)
                                            .kardsFont(13.5, weight: .semibold)
                                            .foregroundStyle(theme.textPrimary)
                                            .lineLimit(1)
                                        Text(tool.subtitle)
                                            .kardsFont(11)
                                            .foregroundStyle(theme.textSecondary)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 106, alignment: .topLeading)
                                    .kardsCard(theme: theme, radius: 18, padding: 13)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button(isPinned ? "Retirer des favoris" : "Épingler en haut", systemImage: isPinned ? "pin.slash" : "pin") {
                                        togglePin(tool.id)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
            }
            .searchable(text: $searchText, prompt: "Rechercher une fonction (Devin, 3D, URSSAF, KR…)")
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

    private func recentStrip(theme: KardsSurfaceTheme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("RÉCENTS")
                .kardsFont(10.5, weight: .bold, design: .monospaced)
                .tracking(1.4)
                .foregroundStyle(theme.textSecondary)
                .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(recentTools) { tool in
                        Button { open(tool.destination) } label: {
                            Label(tool.title, systemImage: tool.icon)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(theme.textPrimary)
                                .lineLimit(1)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 40)
                                .background(theme.surface, in: Capsule())
                                .overlay(Capsule().strokeBorder(theme.hairline, lineWidth: 0.8))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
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

    private func universeChip(title: String, icon: String, active: Bool, accent: Color, theme: KardsSurfaceTheme, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(KardsMotion.snappy) { action() }
            Haptics.selection()
        } label: {
            Label(title, systemImage: icon)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(active ? accent : theme.surface, in: Capsule())
                .foregroundStyle(active ? KardsTokens.onAccent : theme.textPrimary)
                .overlay(Capsule().strokeBorder(theme.hairline, lineWidth: 0.7))
        }
        .buttonStyle(.plain)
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
