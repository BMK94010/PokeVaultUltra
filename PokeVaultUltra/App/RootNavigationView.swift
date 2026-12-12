import SwiftUI

struct RootNavigationView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.horizontalSizeClass) private var sizeClass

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
