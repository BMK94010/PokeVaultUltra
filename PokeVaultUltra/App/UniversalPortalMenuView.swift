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

    // 5. Brocante & Ouvertures
    case brocanteStealth = "brocante_stealth"
    case brocanteHunter = "brocante_hunter"
    case openings = "openings"

    // 6. Système & Apparence
    case systemControl = "system_control"
    case settings = "settings"
    case analytics = "analytics"
    case digitalTwin = "digital_twin"

    // 7. Outils du hub Plus
    case lotSplit = "lot_split"
    case offerSimulator = "offer_simulator"
    case vintedPhotos = "vinted_photos"
    case fiscal = "fiscal"
    case qrLabels = "qr_labels"
    case bluetoothPrinter = "bluetooth_printer"
    case liveSelling = "live_selling"
    case parcelProof = "parcel_proof"
    case arbitrageCycles = "arbitrage_cycles"
    case liveOverlay = "live_overlay"
    case labelScanner = "label_scanner"
    case wishlist = "wishlist"
    case whatsNewHub = "v21_hub"
    case insuranceReport = "insurance_report"

    var id: String { rawValue }
}

struct KardsPortalToolItem: Identifiable {
    let destination: KardsPortalDestination
    let title: String
    let subtitle: String
    let icon: String
    let universe: KardsPortalUniverse
    var keywords: [String] = []
    var id: String { destination.rawValue }
}

enum KardsPortalUniverse: String, CaseIterable, Identifiable {
    case iaScan = "Scan"
    case vault3D = "Collection"
    case business = "Vente"
    case studio = "Studio"
    case sourcing = "Sourcing"
    case printing = "Impression"
    case system = "Réglages"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .iaScan:   return "sparkles"
        case .vault3D:  return "square.stack.3d.up.fill"
        case .business: return "chart.line.uptrend.xyaxis"
        case .studio:   return "play.rectangle.fill"
        case .sourcing: return "globe.asia.australia.fill"
        case .printing: return "printer.fill"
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


    private var catalog: [KardsPortalToolItem] { KardsFeatureCatalog.tools }

    private var filteredTools: [KardsPortalToolItem] {
        searchText.isEmpty ? catalog : KardsFeatureCatalog.search(searchText)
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
                KardsFeatureScreen(destination: dest)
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
}
