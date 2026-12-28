import SwiftUI
import SwiftData
import UIKit

enum VintedHubSection: String, CaseIterable, Identifiable {
    case dressing = "Dressing"
    case toPublish = "À publier"
    case relist = "Relances"
    case deals = "Offres & Lots"
    case shipping = "Colis"
    case stats = "Stats"

    var id: String { rawValue }
}

struct VintedHubView: View {
    @Environment(\.modelContext) var modelContext
    @Environment(\.kards) var k
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppContainer.self) var container

    @Query(sort: \StockItem.updatedAt, order: .reverse) var allItems: [StockItem]
    @Query(sort: \SaleRecord.date, order: .reverse) var allSales: [SaleRecord]
    @Query(filter: #Predicate<Parcel> { $0.statusRaw != "delivered" }, sort: \Parcel.createdAt, order: .reverse)
    var allParcels: [Parcel]
    @Query(sort: \ClientContact.totalSpentEUR, order: .reverse) var allClients: [ClientContact]

    @State var section: VintedHubSection
    @State var searchText: String = ""
    @State var staleDaysThreshold: Int = 21
    @State var selectedForBulk: Set<UUID> = []
    @State var isBulkMode: Bool = false
    @State var withdrawalItem: StockItem?
    @State var priceProposal: PriceProposal?

    // Offer & Bundle state
    @State var offerItemId: UUID? = nil
    @State var offerAmountText: String = ""
    @State var bundleIDs: Set<UUID> = []
    @State var bundleDiscount: Double = 10
    @State var replyLibrary = VintedReplyLibrary.shared
    @State var editingReply: VintedReply? = nil
    @State var showNewReplySheet = false

    // Sheets
    @State var bridgeItem: StockItem? = nil
    @State var showGeneralBridge = false
    @State var showPublicationQueue = false
    @State private var showDraftRecovery = false
    @State var generalBridgePlatform: KardsResalePlatform = .vinted
    @State var activeSuiteTool: KardsSuiteTool? = nil
    @State var suiteStore = KardsSuiteStore.shared
    @State var listingItem: StockItem? = nil
    @State var saleTargetItem: StockItem? = nil
    @State var detailItem: StockItem? = nil
    @State var showThermalCropper = false
    @State var showPhotoStudio = false
    @State var showEmailImport = false
    @State var pastedEmail = ""
    @State var parsedEmail: ParsedEmailSale? = nil
    @State var publishConfirmItem: StockItem? = nil
    @State var showQuickVintedSale = false
    @State var quickSaleBuyer = ""
    @State var quickSalePriceText = ""
    @State var quickSaleOrderRef = ""
    @State var csvShareText: String? = nil

    @State var cache = VintedHubCache()
    @State var statsCache: VintedHubStatsCache? = nil
    @State private var cacheInvalidator = VintedHubCacheInvalidator()

    var snapshot: VintedDressingSnapshot { cache.snapshot }
    var onlineItems: [StockItem] { cache.visibleOnline }
    var toPublishItems: [StockItem] { cache.visibleToPublish }
    var staleItems: [StockItem] { cache.visibleStale }
    var doubleSaleItems: [StockItem] { cache.doubleSale }
    var pendingListings: Int {
        VintedPublicationQueue.shared.remaining(container.activeWorkspace, items: allItems).count
    }

    init(section: VintedHubSection = .dressing) {
        _section = State(initialValue: section)
    }

    private var cacheKey: VintedHubCacheKey {
        VintedHubCacheKey(
            workspace: container.activeWorkspace,
            staleDays: staleDaysThreshold,
            urssafRatePercent: container.effectiveTaxRatePercent,
            dailyCap: suiteStore.activeDailyCap,
            itemCount: allItems.count,
            saleCount: allSales.count,
            parcelCount: allParcels.count,
            revision: cacheInvalidator.revision,
            latestItemUpdate: allItems.first?.updatedAt,
            referenceMinute: Int(Date().timeIntervalSinceReferenceDate / 60)
        )
    }

    @MainActor
    private func rebuildCache() {
        let key = cacheKey
        var fresh = cacheInvalidator.track {
            VintedHubCache.build(items: allItems, sales: allSales, parcels: allParcels, key: key)
        }
        fresh.applySearch(searchText)
        cache = fresh
    }

    @MainActor
    private func rebuildStatsCache(_ key: VintedHubCacheKey?) {
        guard let key else {
            statsCache = nil
            return
        }
        statsCache = cacheInvalidator.track {
            VintedHubStatsCache(
                analytics: VintedSalesAnalytics.compute(items: allItems, sales: allSales, workspace: key.workspace),
                dressingCSV: VintedSalesAnalytics.dressingCSV(items: allItems, workspace: key.workspace)
            )
        }
    }

    @MainActor
    private func applyDebouncedSearch() async {
        if !searchText.isEmpty {
            do {
                try await Task.sleep(for: .milliseconds(250))
            } catch {
                return
            }
        }
        cache.applySearch(searchText)
    }

    var body: some View {
        KardsScreen(spacing: KardsMetrics.s3) {
                if !doubleSaleItems.isEmpty {
                    doubleSaleBanner
                }
                if section == .dressing || section == .toPublish || section == .relist {
                    sectionChips
                    HStack(spacing: KardsMetrics.s2) {
                        KardsSearchField(placeholder: "Chercher une annonce", text: $searchText)
                        hostedToolsMenu
                    }
                } else {
                    HStack(spacing: KardsMetrics.s2) {
                        sectionChips
                        hostedToolsMenu
                    }
                }
                if section == .dressing, !VintedPublicationQueue.shared.unconfirmed.isEmpty,
                   allItems.contains(where: {
                       VintedPublicationQueue.shared.unconfirmed.contains($0.id) &&
                       VintedPublicationQueue.canRecover($0, in: container.activeWorkspace)
                   }) {
                    KardsButton("Brouillons à vérifier", icon: "doc.badge.clock", kind: .secondary) {
                        showDraftRecovery = true
                    }
                    .accessibilityLabel("Brouillons Vinted à vérifier")
                    .accessibilityHint("Retrouver les fiches dont le brouillon reste à confirmer.")
                }
                sectionBody
            }
            .kardsFlat()
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    if let id = VintedPublishFlow.shared.pendingConfirmItemId,
                       let found = allItems.first(where: { $0.id == id }) {
                        publishConfirmItem = found
                    }
                    let events = KardsBridgeProtocol.consumeIncomingEvents()
                    for ev in events {
                        if let msg = KardsBridgeProtocol.applyIncomingEvent(ev, items: allItems, context: modelContext) {
                            container.showKardsToast(msg)
                        }
                    }
                }
            }
            .onAppear {
                _ = KardsBridgeProtocol.syncOutgoing(
                    items: allItems,
                    workspace: container.activeWorkspace,
                    urssafRatePercent: container.effectiveTaxRatePercent
                )
            }
            .onChange(of: cacheKey, initial: true) { rebuildCache() }
            .onChange(of: section == .stats ? cacheKey : nil, initial: true) { _, key in rebuildStatsCache(key) }
            .task(id: searchText) { await applyDebouncedSearch() }
            .confirmationDialog(
                "Tu as publié \(publishConfirmItem?.name ?? "cet article") sur Vinted ?",
                isPresented: Binding(get: { publishConfirmItem != nil }, set: { if !$0 { publishConfirmItem = nil } }),
                titleVisibility: .visible
            ) {
                if let item = publishConfirmItem {
                    Button("Oui, marquer en ligne") {
                        VintedPublishFlow.shared.confirmPublished(item: item, context: modelContext)
                        container.showKardsToast("\(item.name) en ligne sur Vinted")
                        publishConfirmItem = nil
                    }
                }
                Button("Pas encore", role: .cancel) {
                    VintedPublishFlow.shared.pendingConfirmItemId = nil
                    publishConfirmItem = nil
                }
            }
            .kardsFlat()
            .sheet(item: $bridgeItem) { VintedBridgeView(item: $0) }
            .sheet(isPresented: $showGeneralBridge) { VintedBridgeView(item: nil, initialPlatform: generalBridgePlatform) }
            .sheet(isPresented: $showPublicationQueue) { VintedBridgeView(item: nil, resumeQueue: true) }
            .sheet(isPresented: $showDraftRecovery) {
                VintedDraftRecoverySheet {
                    searchText = ""
                    section = .dressing
                    rebuildCache()
                }
            }
            .sheet(item: $activeSuiteTool) { tool in
                KardsSuiteToolSheet(tool: tool, items: allItems, sales: allSales, parcels: allParcels)
            }
            .sheet(item: $listingItem) { VintedListingGeneratorSheet(item: $0) }
            .sheet(item: $detailItem) { item in
                NavigationStack {
                    ItemDetailView(item: item)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { detailItem = nil } } }
                }
            }
            .sheet(isPresented: $showThermalCropper) { ThermalLabelCropperView() }
            .fullScreenCover(isPresented: $showPhotoStudio) { VintedPhotoStudioView() }
            .kardsFlat()
            .sheet(isPresented: $showEmailImport) { emailImportSheet.kardsFlat() }
            .sheet(isPresented: $showQuickVintedSale) { quickVintedSaleSheet.kardsFlat() }
            .sheet(item: $editingReply) { reply in replyEditorSheet(reply: reply, isNew: false) }
            .sheet(isPresented: $showNewReplySheet) {
                replyEditorSheet(reply: VintedReply(title: "", category: "Négociation", body: ""), isNew: true)
            }
            .kardsFlat()
    }

    private var hostedToolsMenu: some View {
        Menu {
            Section {
                if pendingListings > 0 {
                    Button("Reprendre la série (\(pendingListings))", systemImage: "play.fill") { showPublicationQueue = true }
                }
                Button { generalBridgePlatform = .vinted; showGeneralBridge = true } label: {
                    Label("Ouvrir l'assistant Vinted", systemImage: "safari")
                }
                Button("Retrouver un brouillon", systemImage: "doc.badge.clock") { showDraftRecovery = true }
                    .accessibilityLabel("Retrouver un brouillon Vinted dans le stock")
                Button { generalBridgePlatform = .cardmarket; showGeneralBridge = true } label: {
                    Label("Ouvrir l'assistant Cardmarket", systemImage: "cart")
                }
                Button { showEmailImport = true } label: {
                    Label("Importer un e-mail de vente", systemImage: "envelope.badge")
                }
            }
            Section("\(suiteStore.todayActionCount()) / \(suiteStore.activeDailyCap) actions aujourd’hui · \(cache.lifecycleCount) relances") {
                ForEach(KardsSuiteTool.allCases) { tool in
                    Button { activeSuiteTool = tool } label: { Label(tool.rawValue, systemImage: tool.icon) }
                }
            }
        } label: {
            Image(systemName: "slider.horizontal.3")
                .font(.body.weight(.semibold))
                .foregroundStyle(k.text)
                .frame(width: KardsMetrics.touch, height: KardsMetrics.touch)
                .background(k.surfaceRaised, in: Circle())
        }
        .accessibilityLabel("Outils Vinted")
        .accessibilityHint("Assistant Vinted, import d'e-mail, modèles, prix en masse")
    }

    private var doubleSaleBanner: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            HStack(spacing: KardsMetrics.s2) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(k.warn)
                Text("\(doubleSaleItems.count) annonce\(doubleSaleItems.count > 1 ? "s" : "") à retirer (stock à 0)")
                    .kardsText(.bodyStrong).foregroundStyle(k.text)
            }
            ForEach(doubleSaleItems.prefix(4)) { item in
                HStack {
                    Text(item.name).kardsText(.callout).foregroundStyle(k.textMuted).lineLimit(1)
                    Spacer()
                    Button("Retirée") {
                        let prevRaw = item.vintedStatusRaw
                        item.vintedStatus = .removed
                        item.updatedAt = Date()
                        KardsPersistence.save(modelContext)
                        Haptics.success()
                        container.showKardsToast("\(item.name) retiré de Vinted") {
                            item.vintedStatusRaw = prevRaw
                            item.isListedOnVinted = true
                            KardsPersistence.save(modelContext)
                        }
                    }
                    .frame(minWidth: KardsMetrics.minTapTarget, minHeight: KardsMetrics.minTapTarget)
                    .accessibilityLabel("Confirmer le retrait de \(item.name)")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(k.accent(container.activeWorkspace))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kardsCard(tint: k.warn)
    }

    private var sectionChips: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: KardsMetrics.s2) {
                    ForEach(VintedHubSection.allCases) { sec in
                        KardsChip(chipTitle(sec), isSelected: section == sec) {
                            KardsMotion.animate(KardsMotion.quick) { section = sec }
                        }
                        .id(sec)
                    }
                }
            }
            .onChange(of: section, initial: true) { _, selected in
                proxy.scrollTo(selected, anchor: .center)
            }
        }
    }

    /// The count replaces the row of tiles that repeated the chips.
    private func chipTitle(_ sec: VintedHubSection) -> String {
        let s = snapshot
        switch sec {
        case .dressing: return "En ligne · \(s.onlineCount)"
        case .toPublish: return "À publier · \(s.toPublishCount)"
        case .relist: return "Relances · \(s.staleCount)"
        case .deals: return "Offres et lots"
        case .shipping: return "À expédier · \(s.toShipCount)"
        case .stats: return "Statistiques"
        }
    }

    @ViewBuilder
    private var sectionBody: some View {
        switch section {
        case .dressing: dressingSection.kardsFlat()
        case .toPublish: publishSection.kardsFlat()
        case .relist: relistSection.kardsFlat()
        case .deals: dealsSection.kardsFlat()
        case .shipping: shippingSection.kardsFlat()
        case .stats: statsSection.kardsFlat()
        }
    }

    func openQuickSale(for item: StockItem) {
        saleTargetItem = item
        quickSalePriceText = String(format: "%.2f", item.effectiveVintedPriceEUR)
        quickSaleBuyer = ""
        quickSaleOrderRef = ""
        showQuickVintedSale = true
    }
}
