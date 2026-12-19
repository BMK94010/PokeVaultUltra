import SwiftUI
import SwiftData

// MARK: - v9.0 Obsidian Floating Navigation Shell (4 Pillars + Detached Glowing Center SCAN Orb)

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
                    obsidianFloatingDeck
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

    // MARK: - v9.0 Unrecognizable Floating Deck (Left Pair · Center SCAN Orb · Right Pair)

    private var obsidianFloatingDeck: some View {
        let accent = PVObsidian.accent(for: container.activeWorkspace)
        let isScannerActive = container.selectedTab == .scanner

        return HStack(spacing: 10) {
            // Left capsule: HOME + VAULT
            HStack(spacing: 2) {
                deckTabButton(tab: .dashboard, label: "HOME", icon: "square.grid.2x2.fill", accent: accent)
                deckTabButton(tab: .stocks, label: "VAULT", icon: "rectangle.stack.fill", accent: accent)
            }
            .padding(5)
            .background(PVObsidian.card, in: Capsule())
            .overlay(Capsule().strokeBorder(PVObsidian.hairline, lineWidth: 1))

            // Detached Glowing Center SCAN Orb
            Button {
                withAnimation(PVLiquidTokens.spatialSpring) {
                    container.selectedTab = .scanner
                }
                Haptics.impact(.medium)
            } label: {
                ZStack {
                    Circle()
                        .fill(isScannerActive ? accent : Color.white)
                        .frame(width: 56, height: 56)
                        .shadow(color: (isScannerActive ? accent : Color.white).opacity(0.45), radius: 14, y: 4)
                    Image(systemName: "viewfinder")
                        .font(.system(size: 22, weight: .black))
                        .foregroundStyle(.black)
                }
            }
            .buttonStyle(PVScaleButtonStyle())
            .accessibilityLabel("Scanner")

            // Right capsule: STUDIO + DESK
            HStack(spacing: 2) {
                deckTabButton(tab: .social, label: "STUDIO", icon: "play.rectangle.fill", accent: accent)
                deckTabButton(tab: .sales, label: "DESK", icon: "chart.bar.fill", accent: accent, badge: overdueParcelsCount)
            }
            .padding(5)
            .background(PVObsidian.card, in: Capsule())
            .overlay(Capsule().strokeBorder(PVObsidian.hairline, lineWidth: 1))
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 8)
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

    private func deckTabButton(tab: MainTab, label: String, icon: String, accent: Color, badge: Int = 0) -> some View {
        let isSelected = container.selectedTab == tab
        return Button {
            if container.selectedTab != tab {
                withAnimation(PVLiquidTokens.spatialSpring) {
                    container.selectedTab = tab
                }
                Haptics.selection()
            }
        } label: {
            VStack(spacing: 2) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: isSelected ? .bold : .medium))
                    if badge > 0 {
                        Text("\(min(badge, 99))")
                            .font(.system(size: 8, weight: .black))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(PVObsidian.signalRed, in: Capsule())
                            .offset(x: 9, y: -5)
                    }
                }
                Text(label)
                    .font(.system(size: 8.5, weight: .black, design: .rounded))
                    .tracking(0.8)
            }
            .foregroundStyle(isSelected ? .black : PVObsidian.textMuted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background {
                if isSelected {
                    Capsule()
                        .fill(accent)
                        .matchedGeometryEffect(id: "pv_v9_dock_pill", in: dockNamespace)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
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
