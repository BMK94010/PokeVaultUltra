import SwiftUI
import SwiftData

// MARK: - Navigation shell: floating dock with the scanner orb, toasts, splash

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
                        magneticCapsuleDock(theme: theme, accent: accent)
                    }
                }
            }
            // Static token lookups do not observe changes: rebuild the screens when surface or universe changes.
            .id("\(theme.rawValue)|\(container.activeWorkspace.rawValue)")

            // In-App Dynamic Island Activity Pill + Global Undo 5s Toast Pill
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

            // < 0.6s Cinematic KARDS Boot Sequence
            if showSplash {
                KardsCinematicSplashOverlay(theme: theme, accent: accent) {
                    showSplash = false
                }
            }
        }
        .preferredColorScheme(theme.preferredScheme)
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
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await triggerAutoQuoteRefreshIfNeeded() }
            }
        }
    }

    /// Installs the bundled catalog on first launch, then checks GitHub for a newer one at most once a day.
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

    // MARK: - Floating dock

    /// Five spaces around the scanner orb (Home, Stock | Orb | Vinted, Sales, Studio). Left-handed mode mirrors the order.
    private func magneticCapsuleDock(theme: KardsSurfaceTheme, accent: Color) -> some View {
        let k = theme.palette
        let home: (MainTab, String, String, Int) = (.dashboard, "Accueil", "house", 0)
        let stock: (MainTab, String, String, Int) = (.stocks, container.activeWorkspace == .perso ? "Collection" : "Stock", "square.stack", 0)
        let vinted: (MainTab, String, String, Int) = (.vinted, "Vinted", "tag", vintedPendingCount)
        let sales: (MainTab, String, String, Int) = (.sales, "Ventes", "eurosign.circle", overdueParcelsCount)
        let studio: (MainTab, String, String, Int) = (.social, "Studio", "play.rectangle", 0)
        let leftTabs = container.leftHandedMode ? [studio, sales, vinted] : [home, stock]
        let rightTabs = container.leftHandedMode ? [stock, home] : [vinted, sales, studio]
        let scanning = container.selectedTab == .scanner

        return HStack(spacing: 0) {
            ForEach(leftTabs, id: \.0) { tab in
                capsuleItem(tab.0, title: tab.1, icon: tab.2, palette: k, badge: tab.3)
            }

            Button {
                Haptics.impact(.medium)
                KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = .scanner }
            } label: {
                Image(systemName: "viewfinder")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(k.onAccent(container.activeWorkspace))
                    .frame(width: 60, height: 60)
                    .background(k.accent(container.activeWorkspace), in: Circle())
                    .overlay(Circle().strokeBorder(k.canvas, lineWidth: scanning ? 0 : 4))
                    .scaleEffect(scanning ? 1.06 : 1)
            }
            .accessibilityLabel("Scanner")
            .buttonStyle(KardsPressStyle(scale: 0.94))
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.35).onEnded { _ in
                    Haptics.impact(.heavy)
                    container.showUniversalPortal = true
                }
            )
            .offset(y: -10)
            .padding(.horizontal, KardsMetrics.s1)
            .accessibilityLabel("Scanner")
            .accessibilityHint("Appui long pour ouvrir tous les outils")
            .accessibilityAddTraits(scanning ? .isSelected : [])
            .accessibilityAction(named: "Ouvrir tous les outils") { container.showUniversalPortal = true }

            ForEach(rightTabs, id: \.0) { tab in
                capsuleItem(tab.0, title: tab.1, icon: tab.2, palette: k, badge: tab.3)
            }
        }
        .padding(.horizontal, KardsMetrics.s2)
        .frame(height: 64)
        .background(.ultraThinMaterial, in: Capsule())
        .background(k.surfaceFloating.opacity(0.78), in: Capsule())
        .overlay(Capsule().strokeBorder(k.lineStrong, lineWidth: 1))
        .shadow(color: .black.opacity(k.isLight ? 0.12 : 0.4), radius: 20, y: 10)
        .padding(.horizontal, KardsMetrics.s5)
        .padding(.top, KardsMetrics.s3)
        .padding(.bottom, KardsMetrics.s1)
        .gesture(
            DragGesture(minimumDistance: 18)
                .onEnded { value in
                    if value.translation.height < -24 {
                        Haptics.impact(.light)
                        container.showUniversalPortal = true
                    }
                }
        )
    }

    private func capsuleItem(_ tab: MainTab, title: String, icon: String, palette k: KardsPalette, badge: Int) -> some View {
        let isSelected = container.selectedTab == tab
        let isVintedHighlight = (tab == .vinted)
        let activeColor = k.accent(container.activeWorkspace)
        return Button {
            guard !isSelected else { return }
            Haptics.selection()
            KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = tab }
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: (isSelected || isVintedHighlight) ? "\(icon).fill" : icon)
                        .font(.system(size: isVintedHighlight ? 19 : 20, weight: isVintedHighlight ? .bold : .medium))
                        .frame(height: 24)
                    if badge > 0 {
                        Text("\(min(badge, 99))")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(k.canvas)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(k.warn, in: Capsule())
                            .offset(x: 10, y: -5)
                    }
                }
                Text(title)
                    .font(.system(size: 10, weight: (isSelected || isVintedHighlight) ? .bold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSelected ? activeColor : (isVintedHighlight ? k.info : k.textMuted))
            .padding(.horizontal, isVintedHighlight ? 6 : 0)
            .padding(.vertical, isVintedHighlight ? 4 : 0)
            .background {
                if isVintedHighlight {
                    Capsule()
                        .fill((isSelected ? activeColor : k.info).opacity(isSelected ? 0.22 : 0.14))
                        .overlay(
                            Capsule()
                                .strokeBorder((isSelected ? activeColor : k.info).opacity(0.55), lineWidth: 1)
                        )
                }
            }
            .frame(maxWidth: .infinity, minHeight: KardsMetrics.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(badge > 0 ? "\(title), \(badge) en attente" : title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
