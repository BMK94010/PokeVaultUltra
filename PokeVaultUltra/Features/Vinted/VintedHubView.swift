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
    @Query(sort: \Parcel.createdAt, order: .reverse) var allParcels: [Parcel]
    @Query(sort: \ClientContact.totalSpentEUR, order: .reverse) var allClients: [ClientContact]

    @State var section: VintedHubSection = .dressing
    @State var searchText: String = ""
    @State var staleDaysThreshold: Int = 21
    @State var selectedForBulk: Set<UUID> = []
    @State var isBulkMode: Bool = false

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

    var snapshot: VintedDressingSnapshot {
        VintedDressingStats.snapshot(
            items: allItems,
            sales: allSales,
            parcels: allParcels,
            workspace: container.activeWorkspace,
            staleThresholdDays: staleDaysThreshold
        )
    }

    var onlineItems: [StockItem] {
        filterSearch(VintedDressingStats.onlineItems(items: allItems, workspace: container.activeWorkspace))
    }

    var toPublishItems: [StockItem] {
        filterSearch(VintedDressingStats.toPublishItems(items: allItems, workspace: container.activeWorkspace))
    }

    var staleItems: [StockItem] {
        filterSearch(VintedDressingStats.staleItems(items: allItems, workspace: container.activeWorkspace, thresholdDays: staleDaysThreshold))
    }

    var doubleSaleItems: [StockItem] {
        VintedDressingStats.doubleSaleItems(items: allItems, workspace: container.activeWorkspace)
    }

    private func filterSearch(_ list: [StockItem]) -> [StockItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).normalizedForSearch
        guard !q.isEmpty else { return list }
        return list.filter {
            "\($0.name) \($0.setName) \($0.cardNumber ?? "") \($0.storageLocation)".normalizedForSearch.contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            KardsScreen("Vinted", spacing: KardsMetrics.s5) {
                WorkspaceScopeBar()
                KardsSuiteBannerCard(
                    todayActions: suiteStore.todayActionCount(),
                    dailyCap: suiteStore.activeDailyCap,
                    lifecycleCount: VintedLifecycleEngine.evaluate(
                        items: allItems,
                        workspace: container.activeWorkspace,
                        urssafRatePercent: container.effectiveTaxRatePercent,
                        dailyCap: suiteStore.activeDailyCap
                    ).count,
                    onOpenBridge: { platform in
                        generalBridgePlatform = platform
                        showGeneralBridge = true
                    },
                    onOpenTool: { tool in
                        activeSuiteTool = tool
                    }
                )
                heroBlock
                if !doubleSaleItems.isEmpty {
                    doubleSaleBanner
                }
                sectionChips
                if section == .dressing || section == .toPublish || section == .relist {
                    KardsSearchField(placeholder: "Chercher dans ton dressing", text: $searchText)
                }
                sectionBody
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { showEmailImport = true } label: { Image(systemName: "envelope.badge") }
                        .accessibilityLabel("Importer un e-mail de vente Vinted")
                    Button { showThermalCropper = true } label: { Image(systemName: "printer") }
                        .accessibilityLabel("Bordereaux 100 × 150 mm")
                    Button { showGeneralBridge = true } label: { Image(systemName: "safari") }
                        .accessibilityLabel("Ouvrir l'assistant Vinted")
                }
            }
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
            .sheet(item: $bridgeItem) { VintedBridgeView(item: $0) }
            .sheet(isPresented: $showGeneralBridge) { VintedBridgeView(item: nil, initialPlatform: generalBridgePlatform) }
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
            .sheet(isPresented: $showEmailImport) { emailImportSheet }
            .sheet(isPresented: $showQuickVintedSale) { quickVintedSaleSheet }
            .sheet(item: $editingReply) { reply in replyEditorSheet(reply: reply, isNew: false) }
            .sheet(isPresented: $showNewReplySheet) {
                replyEditorSheet(reply: VintedReply(title: "", category: "Négociation", body: ""), isNew: true)
            }
        }
    }

    private var heroBlock: some View {
        let s = snapshot
        return VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsHeroNumber(
                label: "Dressing Vinted en ligne",
                value: s.onlineValueEUR.formattedEUR(),
                caption: "\(s.onlineCount) en ligne · \(s.toPublishCount) à publier"
            ) {
                if s.monthRevenueEUR > 0 {
                    KardsDelta(
                        text: "\(s.monthProfitEUR.formattedSignedEUR()) ce mois",
                        direction: s.monthProfitEUR > 0 ? 1 : (s.monthProfitEUR < 0 ? -1 : 0)
                    )
                    .accessibilityLabel("\(s.monthProfitEUR.formattedSignedEUR()) de marge ce mois")
                }
            }

            HStack(spacing: KardsMetrics.s2) {
                kpiTile("À publier", value: "\(s.toPublishCount)", tint: k.text) { section = .toPublish }
                kpiTile("Relances", value: "\(s.staleCount)", tint: s.staleCount > 0 ? k.warn : k.text) { section = .relist }
                kpiTile("À expédier", value: "\(s.toShipCount)", tint: s.toShipCount > 0 ? k.warn : k.text) { section = .shipping }
            }
        }
    }

    private func kpiTile(_ label: String, value: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            KardsMotion.animate(KardsMotion.quick) { action() }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(value).kardsText(.amountM).foregroundStyle(tint)
                Text(label).kardsText(.caption).foregroundStyle(k.textMuted).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
        }
        .buttonStyle(KardsPressStyle(scale: 0.98))
        .accessibilityElement(children: .combine)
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
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(k.accent(container.activeWorkspace))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kardsCard(tint: k.warn)
    }

    private var sectionChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: KardsMetrics.s2) {
                ForEach(VintedHubSection.allCases) { sec in
                    KardsChip(sec.rawValue, isSelected: section == sec) {
                        KardsMotion.animate(KardsMotion.quick) { section = sec }
                    }
                }
            }
            .padding(.horizontal, KardsMetrics.s5)
        }
        .padding(.horizontal, -KardsMetrics.s5)
    }

    @ViewBuilder
    private var sectionBody: some View {
        switch section {
        case .dressing: dressingSection
        case .toPublish: publishSection
        case .relist: relistSection
        case .deals: dealsSection
        case .shipping: shippingSection
        case .stats: statsSection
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
