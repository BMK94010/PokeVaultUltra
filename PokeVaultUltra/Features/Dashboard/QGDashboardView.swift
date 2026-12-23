import SwiftUI
import SwiftData

/// Accueil: where the stock stands today. One dominant figure (stock value), the flagship cards shown large.
struct QGDashboardView: View {
    @Environment(AppContainer.self) private var container
    @Environment(PrivacyManager.self) private var privacyManager

    @Query private var items: [StockItem]
    @Query private var parcels: [Parcel]
    @Query(sort: \PriceSnapshot.date) private var snapshots: [PriceSnapshot]

    @State private var viewModel = QGDashboardViewModel()
    @State private var scrubbedIndex: Int? = nil
    @State private var compareMode = false
    @State private var compareStart: Int? = nil
    @State private var compareEnd: Int? = nil
    @State private var selectedHolding: StockItem? = nil
    @State private var ambient: Color? = nil
    @State private var showQuickAdd = false
    @State private var showQuickSale = false
    @State private var showSettingsSheet = false
    @State private var showBinder = false
    @State private var showTerminalWall = false

    private var scopedItems: [StockItem] {
        items.filter { container.activeWorkspace.matches(isPersonal: $0.isPersonal) && $0.quantity > 0 }
    }

    var body: some View {
        let accent = KardsTokens.accent(container.activeWorkspace)
        let scoped = scopedItems
        let filteredSnaps = viewModel.filteredSnapshots(snapshots)
        let flagships = Array(scoped.sorted { $0.totalMarketValue > $1.totalMarketValue }.prefix(8))

        NavigationStack {
            KardsScreen(ambient: ambient) {
                topBar
                if container.pricingService.isSyncing && scoped.isEmpty {
                    KardsMetricSkeleton()
                    ForEach(0..<3, id: \.self) { _ in KardsListRowSkeleton() }
                } else if scoped.isEmpty {
                    KardsEmptyState(
                        title: container.activeWorkspace == .perso ? "Ta collection est vide" : "Ton stock est vide",
                        message: "Scanne ta première carte ou ajoute-la à la main.",
                        actionTitle: "Ajouter au stock"
                    ) { showQuickAdd = true }
                } else {
                    hero(scoped: scoped, snapshots: filteredSnaps)
                    QGDashboardChartView(
                        snapshots: filteredSnaps,
                        accent: accent,
                        isBlurred: privacyManager.isBlurred,
                        selectedTimeframe: $viewModel.selectedTimeframe,
                        scrubbedIndex: $scrubbedIndex,
                        compareMode: $compareMode,
                        compareStart: $compareStart,
                        compareEnd: $compareEnd
                    )
                    if !flagships.isEmpty {
                        QGFlagshipCarouselView(
                            flagships: flagships,
                            isBlurred: privacyManager.isBlurred,
                            onSeeAll: { KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .stocks } },
                            onSelect: { selectedHolding = $0 }
                        )
                    }
                    QGTodayTilesView(
                        toList: scoped.filter { $0.activeListedPlatforms.isEmpty }.count,
                        toShip: parcels.filter { $0.status == .toPrepare }.count,
                        risers: risingItemCount(in: scoped),
                        isBlurred: privacyManager.isBlurred,
                        onVinted: { KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .vinted } },
                        onSales: { KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .sales } },
                        onTerminalWall: { showTerminalWall = true }
                    )
                    QGShortcutsGridView(
                        accent: accent,
                        onOpenPortal: { container.showUniversalPortal = true },
                        onVinted: { KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .vinted } },
                        onStudio: { KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .social } },
                        onQuickAdd: { showQuickAdd = true },
                        onQuickSale: { showQuickSale = true },
                        onTerminalWall: { showTerminalWall = true },
                        onBinder: { showBinder = true }
                    )
                    SystemPulseHealthBar()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $selectedHolding) { item in
                ItemDetailView(item: item)
            }
            .task(id: flagships.first?.id) {
                let top = flagships.first
                ambient = await KardsAmbient.tint(urlString: top?.imageURLString, localFilename: top?.localImageFilename)
            }
        }
        .sheet(isPresented: $showQuickAdd) { EditItemSheet(existingItem: nil) }
        .sheet(isPresented: $showQuickSale) { QuickSaleSheet(item: nil) }
        .sheet(isPresented: $showSettingsSheet) {
            NavigationStack {
                SettingsView()
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) { Button("Fermer") { showSettingsSheet = false } }
                    }
            }
        }
        .sheet(isPresented: $showBinder) { Kards3DBinderView() }
        .sheet(isPresented: $showTerminalWall) { KardsTerminalWallView() }
    }

    private var topBar: some View {
        HStack(spacing: 0) {
            KardsWorkspaceSwitch()
            Spacer(minLength: KardsMetrics.s2)
            KardsIconButton(privacyManager.isBlurred ? "eye.slash" : "eye",
                            label: privacyManager.isBlurred ? "Afficher les montants" : "Masquer les montants") {
                KardsMotion.animate(KardsMotion.quick) { privacyManager.toggleBlur() }
            }
            KardsIconButton("magnifyingglass", label: "Rechercher") { container.showQuickCommand = true }
            KardsIconButton("gearshape", label: "Réglages") { showSettingsSheet = true }
        }
    }

    private func hero(scoped: [StockItem], snapshots: [PriceSnapshot]) -> some View {
        let total = viewModel.portfolioValue(items: scoped)
        let profit = viewModel.unrealizedProfit(items: scoped)
        let percent = viewModel.unrealizedProfitPercent(items: scoped)
        let count = scoped.reduce(0) { $0 + $1.quantity }
        let scrubbed = scrubbedIndex.flatMap { $0 >= 0 && $0 < snapshots.count ? snapshots[$0] : nil }
        let label = scrubbed.map { $0.date.formatted(date: .abbreviated, time: .omitted) }
            ?? (container.activeWorkspace == .perso ? "Valeur de la collection" : "Valeur du stock")
        let signed = String(format: "%+.0f €", profit)
        let deltaText = (abs(percent) < 0.05 && abs(profit) > 0.01)
            ? signed
            : "\(signed) · \(String(format: "%+.1f", percent).replacingOccurrences(of: ".", with: ","))\u{00A0}%"

        return KardsHeroNumber(
            label: label,
            value: privacyManager.isBlurred ? "••••\u{00A0}€" : formatCleanEUR(scrubbed?.valueEUR ?? total),
            caption: "\(count) article\(count > 1 ? "s" : "")"
        ) {
            if !privacyManager.isBlurred {
                KardsDelta(text: deltaText, direction: profit > 0 ? 1 : (profit < 0 ? -1 : 0))
            }
        }
        .padding(.top, KardsMetrics.s2)
    }

    private func risingItemCount(in scoped: [StockItem]) -> Int {
        let ids = Set(scoped.map(\.id))
        var lastTwo: [UUID: (previous: Double?, latest: Double)] = [:]
        for snapshot in snapshots where !snapshot.isGlobalPortfolio {
            guard let id = snapshot.item?.id, ids.contains(id) else { continue }
            lastTwo[id] = (lastTwo[id]?.latest, snapshot.valueEUR)
        }
        return lastTwo.values.filter { pair in
            guard let previous = pair.previous else { return false }
            return pair.latest > previous
        }.count
    }

    private func formatCleanEUR(_ v: Double) -> String {
        abs(v) >= 1000 ? String(format: "%.0f €", v) : String(format: "%.2f €", v).replacingOccurrences(of: ".", with: ",")
    }
}
