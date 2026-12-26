import SwiftUI
import SwiftData

/// Accueil: where the stock stands today. One dominant figure (stock value), the flagship cards shown large.
struct QGDashboardView: View {
    @Environment(AppContainer.self) var container
    @Environment(PrivacyManager.self) var privacyManager
    @Environment(\.kards) var k

    @Query var items: [StockItem]
    @Query var parcels: [Parcel]
    @Query(sort: \PriceSnapshot.date) var snapshots: [PriceSnapshot]
    @Query(sort: \SaleRecord.date, order: .reverse) var sales: [SaleRecord]

    @State var viewModel = QGDashboardViewModel()
    @State var scrubbedIndex: Int? = nil
    @State var compareMode = false
    @State var compareStart: Int? = nil
    @State var compareEnd: Int? = nil
    @State var selectedHolding: StockItem? = nil
    @State var ambient: Color? = nil
    @State var showQuickAdd = false
    @State var showQuickSale = false
    @State var showSettingsSheet = false
    @State var showBinder = false
    @State var showTerminalWall = false
    @State var showGlobalSearch = false

    var scopedItems: [StockItem] {
        items.filter { container.activeWorkspace.matches(isPersonal: $0.isPersonal) && $0.quantity > 0 }
    }

    var body: some View {
        let accent = KardsTokens.accent(container.activeWorkspace)
        let scoped = scopedItems
        let filteredSnaps = viewModel.filteredSnapshots(snapshots)
        let flagships = Array(scoped.sorted { $0.totalMarketValue > $1.totalMarketValue }.prefix(8))

        NavigationStack {
            KardsScreen(ambient: ambient) {
                greeting
                Button { showGlobalSearch = true } label: {
                    Label("Rechercher cartes, ventes, clients", systemImage: "magnifyingglass")
                        .font(.subheadline)
                        .foregroundStyle(KardsTokens.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.horizontal, 12)
                        .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Rechercher dans les cartes, les ventes et les clients")
                topBar
                if scoped.isEmpty {
                    KardsEmptyState(
                        title: container.activeWorkspace == .perso ? "Ta collection est vide" : "Ton stock est vide",
                        message: "Scanne ta première carte ou ajoute-la à la main.",
                        actionTitle: "Ajouter au stock"
                    ) { showQuickAdd = true }
                } else {
                    heroCard(scoped: scoped, snapshots: filteredSnaps, accent: accent)
                    if !flagships.isEmpty { flagshipCarousel(flagships) }
                    todayTiles(scoped: scoped)
                    shortcuts(accent: accent)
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
        .sheet(isPresented: $showGlobalSearch) { GlobalSearchView() }
    }

    // MARK: - Top bar

    var topBar: some View {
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
}
