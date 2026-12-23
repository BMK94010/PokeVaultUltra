import SwiftUI
import SwiftData

/// Navigation shell: floating dock with the scanner orb, toasts, splash, iPad split view & keyboard shortcuts.
struct RootNavigationView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Query private var allItems: [StockItem]
    @Query private var allParcels: [Parcel]

    @State private var showSplash = true

    private var overdueParcelsCount: Int {
        let cutoff = Date().addingTimeInterval(-86400)
        return allParcels.filter {
            $0.status == .toPrepare && $0.trackingNumber.trimmingCharacters(in: .whitespaces).isEmpty && $0.createdAt < cutoff
        }.count
    }

    private var vintedPendingCount: Int {
        let doubleSale = VintedDressingStats.doubleSaleItems(items: allItems, workspace: container.activeWorkspace).count
        let toShip = allParcels.filter { $0.status == .toPrepare }.count
        return doubleSale + toShip
    }

    private let autoRefreshKey = "pv.lastAutoQuoteRefresh"
    private let autoRefreshIntervalSeconds: TimeInterval = 6 * 3600

    var body: some View {
        @Bindable var bindableContainer = container
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)

        ZStack {
            Group {
                if sizeClass == .regular {
                    NavigationSplitView {
                        List(MainTab.allCases, selection: Binding(
                            get: { container.selectedTab },
                            set: { if let v = $0 { container.selectedTab = v } }
                        )) { tab in
                            Label(tab.title, systemImage: tab.icon).tag(tab)
                        }
                        .navigationTitle("KARDS")
                    } detail: {
                        tabContent(for: container.selectedTab)
                    }
                } else {
                    ZStack {
                        theme.canvas.ignoresSafeArea()
                        tabContent(for: container.selectedTab)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        KardsMagneticDock(
                            theme: theme,
                            vintedPendingCount: vintedPendingCount,
                            overdueParcelsCount: overdueParcelsCount
                        )
                    }
                }
            }
            .id("\(theme.rawValue)|\(container.activeWorkspace.rawValue)")

            VStack(spacing: 8) {
                if let taskText = container.activeTaskPillText {
                    KardsActivityIslandPill(text: taskText, accent: accent)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                if let toast = container.toastMessage {
                    KardsUndoToastPill(
                        message: toast,
                        theme: theme,
                        accent: accent,
                        onUndo: container.toastUndoAction,
                        onDismiss: { container.toastMessage = nil }
                    )
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                Spacer()
            }
            .padding(.top, 8)
            .kardsAnimation(KardsMotion.snappy, value: container.toastMessage)
            .kardsAnimation(KardsMotion.snappy, value: container.activeTaskPillText)

            if showSplash {
                KardsCinematicSplashOverlay(theme: theme, accent: accent) {
                    showSplash = false
                }
            }
        }
        .preferredColorScheme(theme.preferredScheme)
        .background { keyboardShortcutsOverlay }
        .sheet(isPresented: $bindableContainer.showUniversalPortal) {
            UniversalPortalMenuView()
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
            await refreshCatalogIfNeeded()
            await triggerAutoQuoteRefreshIfNeeded()
            _ = await PokePokaCloudSyncClient.shared.autoSyncIfPaired(context: modelContext)
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task {
                    await triggerAutoQuoteRefreshIfNeeded()
                    _ = await PokePokaCloudSyncClient.shared.autoSyncIfPaired(context: modelContext)
                }
            }
        }
    }

    private func refreshCatalogIfNeeded() async {
        await KardsCatalogEngine.shared.ensureReady()
        let key = "kards.catalog.lastUpdateCheck"
        let now = Date().timeIntervalSince1970
        guard now - UserDefaults.standard.double(forKey: key) >= 86_400 else { return }
        UserDefaults.standard.set(now, forKey: key)
        Task.detached(priority: .utility) {
            _ = await KardsCatalogEngine.shared.updateIfNeeded()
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
    private var keyboardShortcutsOverlay: some View {
        Group {
            Button("") { container.showQuickCommand = true }
                .keyboardShortcut("k", modifiers: .command)
            Button("") { container.showUniversalPortal = true }
                .keyboardShortcut("p", modifiers: [.command, .shift])
            Button("") { container.selectedTab = .dashboard }
                .keyboardShortcut("1", modifiers: .command)
            Button("") { container.selectedTab = .stocks }
                .keyboardShortcut("2", modifiers: .command)
            Button("") { container.selectedTab = .scanner }
                .keyboardShortcut("3", modifiers: .command)
            Button("") { container.selectedTab = .vinted }
                .keyboardShortcut("4", modifiers: .command)
            Button("") { container.selectedTab = .sales }
                .keyboardShortcut("5", modifiers: .command)
        }
        .labelsHidden()
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func tabContent(for tab: MainTab) -> some View {
        switch tab {
        case .dashboard: QGDashboardView()
        case .stocks:    StocksContainerView()
        case .scanner:   ScannerHubView()
        case .social:    SocialStudioHubView()
        case .sales:     SalesHubView()
        case .vinted:    VintedHubView()
        case .more:      MoreHubView()
        }
    }
}
