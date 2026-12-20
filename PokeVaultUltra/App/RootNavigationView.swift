import SwiftUI
import SwiftData

// MARK: - KARDS v11.0 Spatial Navigation Shell (Magnetic Floating Capsule + Central KARDS Orb + Radial Menu + Dynamic Activity Pill)

struct RootNavigationView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Query private var allItems: [StockItem]
    @Query private var allParcels: [Parcel]

    @State private var showSplash = true
    @State private var showRadialQuickOrb = false
    @State private var radialSheet: KardsPortalDestination? = nil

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
            .animation(KardsMotion.snappy, value: container.toastMessage)
            .animation(KardsMotion.snappy, value: container.activeTaskPillText)

            // Radial Quick Menu Overlay (Long-press on Central KARDS Orb)
            if showRadialQuickOrb {
                radialQuickOverlay(theme: theme, accent: accent)
                    .transition(.opacity)
            }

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
        .sheet(item: $radialSheet) { dest in
            switch dest {
            case .devinAI: SuperVisionAIView()
            case .binder3D: Kards3DBinderView()
            case .swipeTinder: KardsStockTriageSwipeView()
            case .brocanteStealth: BrocanteStealthCounterView()
            case .videoEditor: InteractiveVideoEditorView()
            default: UniversalPortalMenuView()
            }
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

    // MARK: - Magnetic Floating Capsule Dock + Central KARDS Universal Orb

    private func magneticCapsuleDock(theme: KardsSurfaceTheme, accent: Color) -> some View {
        // Left-handed mode is a strict mirror: same four tabs, reversed order.
        let home: (MainTab, String, String, Int) = (.dashboard, "Accueil", "house.fill", 0)
        let vault: (MainTab, String, String, Int) = (.stocks, "Vault", "square.stack.3d.up.fill", 0)
        let scan: (MainTab, String, String, Int) = (.scanner, "Scan", "camera.viewfinder", 0)
        let studio: (MainTab, String, String, Int) = (.social, "Studio", "play.rectangle.fill", 0)
        let sales: (MainTab, String, String, Int) = (.sales, "Ventes", "eurosign.circle.fill", overdueParcelsCount)
        let leftTabs = container.leftHandedMode ? [studio, sales, scan] : [home, vault]
        let rightTabs = container.leftHandedMode ? [vault, home] : [scan, sales, studio]

        return HStack(spacing: 4) {
            ForEach(leftTabs, id: \.0) { t in
                capsuleItem(t.0, title: t.1, icon: t.2, accent: accent, theme: theme, badge: t.3)
            }

            // Central KARDS Orb (Tap = Universal Portal 100 % features · Long-Press = 5-Action Radial)
            Button {
                Haptics.impact(.medium)
                container.showUniversalPortal = true
            } label: {
                ZStack {
                    Circle()
                        .fill(accent)
                        .frame(width: 48, height: 48)
                        .shadow(color: accent.opacity(0.42), radius: 10, y: 4)
                    KardsMonogram(size: 22, accent: .white)
                }
            }
            .buttonStyle(.plain)
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.35).onEnded { _ in
                    Haptics.impact(.heavy)
                    withAnimation(KardsMotion.snappy) { showRadialQuickOrb = true }
                }
            )
            .accessibilityLabel("Portail Universel KARDS")
            .padding(.horizontal, 4)

            ForEach(rightTabs, id: \.0) { t in
                capsuleItem(t.0, title: t.1, icon: t.2, accent: accent, theme: theme, badge: t.3)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(.ultraThinMaterial, in: Capsule())
        .background(theme.surface.opacity(0.86), in: Capsule())
        .overlay(Capsule().strokeBorder(theme.zenithalHighlight, lineWidth: 0.8))
        .shadow(color: .black.opacity(theme.isLight ? 0.12 : 0.45), radius: 18, y: 8)
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
        .gesture(
            DragGesture(minimumDistance: 18)
                .onEnded { val in
                    if val.translation.height < -24 {
                        Haptics.impact(.light)
                        container.showUniversalPortal = true
                    }
                }
        )
    }

    private func capsuleItem(_ tab: MainTab, title: String, icon: String, accent: Color, theme: KardsSurfaceTheme, badge: Int) -> some View {
        let isSelected = container.selectedTab == tab
        return Button {
            if container.selectedTab != tab {
                withAnimation(KardsMotion.snappy) {
                    container.selectedTab = tab
                }
                KardsSoundHaptics.curveTick()
            }
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: icon)
                        .font(.system(size: 17, weight: isSelected ? .semibold : .regular))
                    if badge > 0 {
                        Text("\(min(badge, 99))")
                            .kardsFont(8.5, weight: .bold)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.red, in: Capsule())
                            .offset(x: 8, y: -4)
                    }
                }
                Text(title)
                    .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? accent : theme.textSecondary)
            .frame(maxWidth: .infinity, minHeight: KardsTokens.minTouch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(badge > 0 ? "\(title), \(badge) en attente" : title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - 5-Action Radial Quick Menu

    private func radialQuickOverlay(theme: KardsSurfaceTheme, accent: Color) -> some View {
        ZStack {
            Color.black.opacity(0.65)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(KardsMotion.snappy) { showRadialQuickOrb = false }
                }

            VStack(spacing: 14) {
                Spacer()
                Text("ACTIONS ÉCLAIR KARDS")
                    .kardsFont(11, weight: .bold, design: .monospaced)
                    .tracking(2)
                    .foregroundStyle(.white.opacity(0.75))

                HStack(spacing: 14) {
                    radialBubble("Devin IA", icon: "sparkles", accent: accent) {
                        showRadialQuickOrb = false; radialSheet = .devinAI
                    }
                    radialBubble("Classeur 3D", icon: "book.pages.fill", accent: accent) {
                        showRadialQuickOrb = false; radialSheet = .binder3D
                    }
                    radialBubble("Tri Swipe", icon: "hand.draw.fill", accent: accent) {
                        showRadialQuickOrb = false; radialSheet = .swipeTinder
                    }
                }
                HStack(spacing: 14) {
                    radialBubble("Brocante", icon: "tag.fill", accent: accent) {
                        showRadialQuickOrb = false; radialSheet = .brocanteStealth
                    }
                    radialBubble("Jauge 9:16", icon: "film.stack.fill", accent: accent) {
                        showRadialQuickOrb = false; radialSheet = .videoEditor
                    }
                }

                Button("Fermer") {
                    withAnimation(KardsMotion.snappy) { showRadialQuickOrb = false }
                }
                .font(.caption.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.bottom, 86)
            }
        }
    }

    private func radialBubble(_ title: String, icon: String, accent: Color, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(KardsTokens.onAccent)
                    .frame(width: 54, height: 54)
                    .background(accent, in: Circle())
                    .shadow(color: accent.opacity(0.45), radius: 10, y: 4)
                Text(title)
                    .font(.caption2.bold())
                    .foregroundStyle(.white)
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func tabContent(for tab: MainTab) -> some View {
        switch tab {
        case .dashboard: QGDashboardView()
        case .stocks:    StocksContainerView()
        case .scanner:   ScannerHubView()
        case .social:    SocialStudioHubView()
        case .sales:     SalesHubView()
        case .more:      MoreHubView()
        }
    }
}
