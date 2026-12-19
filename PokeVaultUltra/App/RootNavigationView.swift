import SwiftUI
import SwiftData

// MARK: - v10.0 Clean Accessible Executive 5-Tab Navigation Bar

struct RootNavigationView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Query private var allItems: [StockItem]
    @Query private var allParcels: [Parcel]
    @Namespace private var dockNamespace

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
                ZStack {
                    PVObsidian.canvas.ignoresSafeArea()
                    tabContent(for: container.selectedTab)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    executiveTabBar
                }
            }
        }
        .sheet(isPresented: $bindableContainer.showQuickCommand) {
            DynamicCommandBarSheet()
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

    // MARK: - Clean 5-Tab Accessible Bar (Accueil · Stock · Scanner · Studio · Ventes)

    private var executiveTabBar: some View {
        let accent = PVObsidian.accent(for: container.activeWorkspace)

        return HStack(spacing: 4) {
            tabItem(.dashboard, title: "Accueil", icon: "house.fill", accent: accent)
            tabItem(.stocks, title: "Stock", icon: "square.stack.3d.up.fill", accent: accent)
            tabItem(.scanner, title: "Scanner", icon: "camera.viewfinder", accent: accent, prominent: true)
            tabItem(.social, title: "Studio", icon: "play.rectangle.fill", accent: accent)
            tabItem(.sales, title: "Ventes", icon: "chart.line.uptrend.xyaxis", accent: accent, badge: overdueParcelsCount)
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
        .background(PVObsidian.card.opacity(0.88))
        .overlay(alignment: .top) {
            Rectangle().fill(PVObsidian.hairline).frame(height: 1)
        }
        .gesture(
            DragGesture(minimumDistance: 18)
                .onEnded { val in
                    if val.translation.height < -24 {
                        Haptics.impact(.light)
                        container.showQuickCommand = true
                    }
                }
        )
    }

    private func tabItem(_ tab: MainTab, title: String, icon: String, accent: Color, prominent: Bool = false, badge: Int = 0) -> some View {
        let isSelected = container.selectedTab == tab
        return Button {
            if container.selectedTab != tab {
                withAnimation(PVLiquidTokens.spatialSpring) {
                    container.selectedTab = tab
                }
                Haptics.selection()
            }
        } label: {
            VStack(spacing: 4) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: icon)
                        .font(.system(size: prominent ? 20 : 18, weight: isSelected ? .semibold : .regular))
                    if badge > 0 {
                        Text("\(min(badge, 99))")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(PVObsidian.signalRed, in: Capsule())
                            .offset(x: 9, y: -5)
                    }
                }
                Text(title)
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? accent : PVObsidian.textMuted)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(accent.opacity(0.14))
                        .matchedGeometryEffect(id: "pv_v10_tab_bg", in: dockNamespace)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    @ViewBuilder
    private func tabContent(for tab: MainTab) -> some View {
        switch tab {
        case .dashboard: QGDashboardView()
        case .stocks: StocksContainerView()
        case .scanner: ScannerHubView()
        case .social: SocialStudioHubView()
        case .sales: SalesHubView()
        case .more: MoreHubView()
        }
    }
}
