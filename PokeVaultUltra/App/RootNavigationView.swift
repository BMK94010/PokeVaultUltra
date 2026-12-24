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
    @State private var showOnboarding = KardsLaunchScreens.needsOnboarding
    @State private var showWhatsNew = KardsLaunchScreens.needsWhatsNew
    @State private var showQuickRecorder = false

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
        .fullScreenCover(isPresented: $showOnboarding, onDismiss: {
            QoLPreferences.defaults.set(KardsLaunchScreens.currentVersion, forKey: KardsLaunchScreens.whatsNewKey)
        }) {
            KardsOnboardingView()
        }
        .sheet(isPresented: $showWhatsNew) {
            KardsWhatsNewView()
        }
        .fullScreenCover(isPresented: $showQuickRecorder) {
            LiveVideoRecorderAndOBSView()
        }
        .sheet(item: Binding(
            get: { container.incomingThermalPDFURL.map { ShareableURL(url: $0) } },
            set: { if $0 == nil { container.incomingThermalPDFURL = nil } }
        )) { item in
            ThermalLabelCropperView(initialPDFURL: item.url)
        }
        .task(priority: .utility) {
            KardsMetricKitObserver.shared.start()
            await KardsAutoBackup.runIfDue(context: modelContext)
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
        guard now - QoLPreferences.defaults.double(forKey: key) >= 86_400 else { return }
        QoLPreferences.defaults.set(now, forKey: key)
        Task.detached(priority: .utility) {
            _ = await KardsCatalogEngine.shared.updateIfNeeded()
        }
    }

    @MainActor
    private func triggerAutoQuoteRefreshIfNeeded() async {
        guard !allItems.isEmpty, !container.pricingService.isSyncing else { return }
        let last = QoLPreferences.defaults.double(forKey: autoRefreshKey)
        let now = Date().timeIntervalSince1970
        guard now - last >= autoRefreshIntervalSeconds else { return }
        QoLPreferences.defaults.set(now, forKey: autoRefreshKey)
        _ = await container.pricingService.refreshAllQuotes(items: allItems, context: modelContext)
    }

    // MARK: - Floating dock

    /// Scanner orb centred between Accueil, Collection | Studio, Vendre, Plus. Left-handed mode mirrors the order.
    private func magneticCapsuleDock(theme: KardsSurfaceTheme, accent: Color) -> some View {
        let k = theme.palette
        let home: (MainTab, String, String, Int) = (.dashboard, "Accueil", "house", 0)
        let stock: (MainTab, String, String, Int) = (.stocks, container.activeWorkspace == .perso ? "Collection" : "Stock", "square.stack", 0)
        let sell: (MainTab, String, String, Int) = (.vinted, "Vendre", "tag", vintedPendingCount + overdueParcelsCount)
        let more: (MainTab, String, String, Int) = (.more, "Plus", "square.grid.2x2", 0)
        let leftHanded = container.leftHandedMode
        let leftTabs = leftHanded ? [more, sell] : [home, stock]
        let rightTabs = leftHanded ? [stock, home] : [sell, more]
        let scanning = container.selectedTab == .scanner
        let studio = KardsStudioDockButton(
            isActive: container.selectedTab == .social,
            mutedColor: k.textMuted,
            onRecord: { showQuickRecorder = true },
            onOpenStudio: { KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = .social } }
        )

        return HStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(leftTabs, id: \.0) { tab in
                    capsuleItem(tab.0, title: tab.1, icon: tab.2, palette: k, badge: tab.3)
                }
                if leftHanded { studio }
            }
            .frame(maxWidth: .infinity)

            Button {
                if scanning {
                    container.scannerShutterSerial += 1
                } else {
                    Haptics.impact(.medium)
                    KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = .scanner }
                }
            } label: {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    k.accent(container.activeWorkspace),
                                    k.accent(container.activeWorkspace).opacity(0.82)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 54, height: 54)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
                        .shadow(color: k.accent(container.activeWorkspace).opacity(scanning ? 0.55 : 0.32), radius: scanning ? 14 : 8, y: 4)
                    Image(systemName: scanning ? "tray.and.arrow.up.fill" : "viewfinder")
                        .kardsFont(22, weight: .bold)
                        .contentTransition(.symbolEffect(.replace))
                        .foregroundStyle(k.onAccent(container.activeWorkspace))
                }
                .scaleEffect(scanning ? 1.07 : 1.0)
            }
            .accessibilityLabel(scanning ? "File Devin : envoyer la photo à Devin" : "Scanner")
            .buttonStyle(KardsPressStyle(scale: 0.94))
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.35).onEnded { _ in
                    Haptics.impact(.heavy)
                    container.showUniversalPortal = true
                }
            )
            .offset(y: -8)
            .padding(.horizontal, 4)
            .accessibilityHint("Appui long pour ouvrir tous les outils")
            .accessibilityAddTraits(scanning ? .isSelected : [])
            .accessibilityAction(named: "Ouvrir tous les outils") { container.showUniversalPortal = true }

            HStack(spacing: 0) {
                if !leftHanded { studio }
                ForEach(rightTabs, id: \.0) { tab in
                    capsuleItem(tab.0, title: tab.1, icon: tab.2, palette: k, badge: tab.3)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 10)
        .frame(height: 62)
        .background(.ultraThinMaterial, in: Capsule())
        .background(k.surfaceFloating.opacity(0.84), in: Capsule())
        .overlay(
            Capsule().strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(k.isLight ? 0.3 : 0.18), Color.white.opacity(0.04)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 1
            )
        )
        .shadow(color: .black.opacity(k.isLight ? 0.12 : 0.48), radius: 22, y: 10)
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 4)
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
        let current = container.selectedTab
        let isSelected = current == tab || (tab == .vinted && current == .sales)
        let isVintedHighlight = (tab == .vinted)
        let vintedColor = KardsTokens.vinted
        let activeColor = isVintedHighlight ? vintedColor : k.accent(container.activeWorkspace)
        return Button {
            guard container.selectedTab != tab else { return }
            Haptics.selection()
            KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = tab }
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: isSelected ? "\(icon).fill" : icon)
                        .font(.system(size: 18, weight: (isSelected || isVintedHighlight) ? .semibold : .medium))
                        .frame(height: 22)
                    if badge > 0 {
                        Text("\(min(badge, 99))")
                            .kardsFont(9, weight: .bold)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(k.loss, in: Capsule())
                            .offset(x: 9, y: -4)
                    } else if isVintedHighlight && !isSelected {
                        Circle()
                            .fill(vintedColor)
                            .frame(width: 6, height: 6)
                            .offset(x: 6, y: -1)
                    }
                }
                Text(title)
                    .font(.system(size: 10, weight: (isSelected || isVintedHighlight) ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(isSelected ? activeColor : (isVintedHighlight ? vintedColor.opacity(0.95) : k.textMuted))
            .padding(.horizontal, 4)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(activeColor.opacity(0.14))
                } else if isVintedHighlight {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(vintedColor.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(vintedColor.opacity(0.28), lineWidth: 0.75)
                        )
                }
            }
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
        case .sales, .vinted: KardsSellHubView()
        case .more:      MoreHubView()
        }
    }
}
