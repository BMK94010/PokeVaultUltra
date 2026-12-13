import SwiftUI
import SwiftData

struct RootNavigationView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Query private var allItems: [StockItem]
    @Query private var allParcels: [Parcel]

    private var overdueParcelsCount: Int {
        let cutoff = Date().addingTimeInterval(-86400)
        return allParcels.filter {
            $0.status == .toPrepare && $0.trackingNumber.trimmingCharacters(in: .whitespaces).isEmpty && $0.createdAt < cutoff
        }.count
    }

    private let autoRefreshKey = "pv.lastAutoQuoteRefresh"
    private let autoRefreshIntervalSeconds: TimeInterval = 6 * 3600

    var body: some View {
        @Bindable var bindableContainer = container

        Group {
            if sizeClass == .regular {
                NavigationSplitView {
                    List(MainTab.allCases, selection: Binding(
                        get: { container.selectedTab },
                        set: { if let v = $0 { container.selectedTab = v } }
                    )) { tab in
                        Label(tab.title, systemImage: tab.icon)
                            .tag(tab)
                    }
                    .navigationTitle("PokéVault Ultra")
                } detail: {
                    tabContent(for: container.selectedTab)
                }
            } else {
                TabView(selection: $bindableContainer.selectedTab) {
                    QGDashboardView()
                        .tabItem { Label(MainTab.dashboard.title, systemImage: MainTab.dashboard.icon) }
                        .tag(MainTab.dashboard)

                    StocksContainerView()
                        .tabItem { Label(MainTab.stocks.title, systemImage: MainTab.stocks.icon) }
                        .tag(MainTab.stocks)

                    ScannerHubView()
                        .tabItem { Label(MainTab.scanner.title, systemImage: MainTab.scanner.icon) }
                        .tag(MainTab.scanner)

                    SalesHubView()
                        .tabItem { Label(MainTab.sales.title, systemImage: MainTab.sales.icon) }
                        .badge(overdueParcelsCount)
                        .tag(MainTab.sales)

                    MoreHubView()
                        .tabItem { Label(MainTab.more.title, systemImage: MainTab.more.icon) }
                        .tag(MainTab.more)
                }
                .tint(PVTheme.accentPrimary)
            }
        }
        .sheet(isPresented: $bindableContainer.showQuickCommand) {
            QuickCommandSheet()
        }
        .sheet(item: Binding(
            get: { container.incomingThermalPDFURL.map { ShareableURL(url: $0) } },
            set: { if $0 == nil { container.incomingThermalPDFURL = nil } }
        )) { item in
            ThermalLabelCropperView(initialPDFURL: item.url)
        }
        .task {
            SideloadReminderService.scheduleIfNeeded()
            await triggerAutoQuoteRefreshIfNeeded()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await triggerAutoQuoteRefreshIfNeeded() }
            }
        }
    }

    @MainActor
    private func triggerAutoQuoteRefreshIfNeeded() async {
        guard !allItems.isEmpty, !container.pricingService.isSyncing else { return }
        let last = UserDefaults.standard.double(forKey: autoRefreshKey)
        let now = Date().timeIntervalSince1970
        guard now - last >= autoRefreshIntervalSeconds else { return }
        UserDefaults.standard.set(now, forKey: autoRefreshKey)
        _ = await container.pricingService.refreshAllQuotes(items: allItems, context: modelContext)
    }

    @ViewBuilder
    private func tabContent(for tab: MainTab) -> some View {
        switch tab {
        case .dashboard: QGDashboardView()
        case .stocks: StocksContainerView()
        case .scanner: ScannerHubView()
        case .sales: SalesHubView()
        case .more: MoreHubView()
        }
    }
}
