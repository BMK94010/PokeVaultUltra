import SwiftUI
import SwiftData
import OSLog

private let rootNavigationLogger = Logger(subsystem: "com.pokevault.ultra", category: "root-navigation")

// MARK: - Navigation shell: floating dock with the scanner orb, toasts, splash

struct RootNavigationView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var showSplash = true
    @State private var showOnboarding = KardsLaunchScreens.needsOnboarding
    @State private var showWhatsNew = KardsLaunchScreens.needsWhatsNew
    @State private var showQuickRecorder = false
    @State private var showQuickPhotos = false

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
                        List(MainTab.dock, selection: Binding(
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
                        KardsBackdrop()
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
            KardsSearchView()
        }
        .fullScreenCover(isPresented: $showOnboarding, onDismiss: {
            QoLPreferences.defaults.set(KardsLaunchScreens.currentVersion, forKey: KardsLaunchScreens.whatsNewKey)
        }) {
            KardsOnboardingView()
        }
        .sheet(isPresented: $showWhatsNew) {
            KardsWhatsNewView()
        }
        .onChange(of: container.nextStep) { _, suggestion in
            if let suggestion {
                KardsNextStepPresenter.shared.show(suggestion, container: container) { runNextStep(suggestion.action) }
            } else {
                KardsNextStepPresenter.shared.hide()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .kardsLabelPrinted)) { note in
            container.proposeNextStep(after: .labelPrinted(parcelID: note.object as? UUID))
        }
        .fullScreenCover(isPresented: $showQuickPhotos) { VintedPhotoStudioView() }
        .onChange(of: container.pendingShortcut, initial: true) { _, shortcut in
            switch shortcut {
            case "photos": showQuickPhotos = true
            case "videos": showQuickRecorder = true
            default: return
            }
            container.pendingShortcut = nil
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
        guard !container.pricingService.isSyncing else { return }
        let last = QoLPreferences.defaults.double(forKey: autoRefreshKey)
        let now = Date().timeIntervalSince1970
        guard now - last >= autoRefreshIntervalSeconds else { return }
        let items: [StockItem]
        do {
            items = try modelContext.fetch(FetchDescriptor<StockItem>())
        } catch {
            rootNavigationLogger.error("Stock fetch for quote refresh failed: \(error.localizedDescription, privacy: .public)")
            return
        }
        guard !items.isEmpty else { return }
        QoLPreferences.defaults.set(now, forKey: autoRefreshKey)
        _ = await container.pricingService.refreshAllQuotes(items: items, context: modelContext)
    }

    // MARK: - Floating dock

    /// Scanner orb centred between Accueil, Stock | Vendre, Vidéos. Left-handed mode mirrors the order.
    private func magneticCapsuleDock(theme: KardsSurfaceTheme, accent: Color) -> some View {
        let k = theme.palette
        let home: (MainTab, String, String, DockBadge) = (.dashboard, "Accueil", "house", .overdueParcels)
        let stock: (MainTab, String, String, DockBadge) = (.stocks, "Stock", "rectangle.stack", .none)
        let sell: (MainTab, String, String, DockBadge) = (.vinted, "Vendre", "tag", .vintedPending)
        let videos: (MainTab, String, String, DockBadge) = (.social, "Studio", "camera", .none)
        let leftHanded = container.leftHandedMode
        let leftTabs = leftHanded ? [videos, sell] : [home, stock]
        let rightTabs = leftHanded ? [stock, home] : [sell, videos]
        let scanning = container.selectedTab == .scanner

        return HStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(leftTabs, id: \.0) { tab in
                    capsuleItem(tab.0, title: tab.1, icon: tab.2, palette: k, badge: tab.3)
                }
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
                    RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous)
                        .fill(k.accent(container.activeWorkspace))
                        .frame(width: 56, height: 56)
                        .rotationEffect(.degrees(scanning ? 0 : 45))
                        .overlay(
                            RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.3), lineWidth: 1)
                                .rotationEffect(.degrees(scanning ? 0 : 45))
                        )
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
                ForEach(rightTabs, id: \.0) { tab in
                    capsuleItem(tab.0, title: tab.1, icon: tab.2, palette: k, badge: tab.3)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 10)
        .frame(height: 62)
        .background { Capsule().fill(.ultraThinMaterial).environment(\.colorScheme, k.isLight ? .light : .dark) }
        .background(k.surfaceFloating.opacity(k.isGlass ? (k.isLight ? 0.6 : 0.22) : 0.84), in: Capsule())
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

    @ViewBuilder
    private func capsuleItem(_ tab: MainTab, title: String, icon: String, palette k: KardsPalette, badge: DockBadge) -> some View {
        switch badge {
        case .none:
            capsuleButton(tab, title: title, icon: icon, palette: k, badge: 0)
        case .overdueParcels:
            OverdueParcelsCounter { count in
                capsuleButton(tab, title: title, icon: icon, palette: k, badge: count)
            }
        case .vintedPending:
            VintedPendingCounter(workspace: container.activeWorkspace) { count in
                capsuleButton(tab, title: title, icon: icon, palette: k, badge: count)
            }
        }
    }

    private func capsuleButton(_ tab: MainTab, title: String, icon: String, palette k: KardsPalette, badge: Int) -> some View {
        let current = container.selectedTab
        let isSelected = current == tab || (tab == .vinted && current == .sales) || (tab == .dashboard && current == .feed)
        let activeColor = k.accent(container.activeWorkspace)
        return Button {
            guard container.selectedTab != tab else { return }
            Haptics.selection()
            KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = tab }
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: isSelected ? "\(icon).fill" : icon)
                        .font(.body.weight(isSelected ? .bold : .medium))
                        .frame(height: 22)
                    if badge > 0 {
                        Text("\(min(badge, 99))")
                            .kardsFont(9, weight: .bold)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(k.loss, in: Capsule())
                            .offset(x: 9, y: -4)
                    }
                }
                Text(title)
                    .font(.caption2.weight(isSelected ? .bold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(isSelected ? k.onAccent(container.activeWorkspace) : k.textMuted)
            .padding(.horizontal, 4)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background {
                if isSelected {
                    Capsule().fill(activeColor)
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
        case .dashboard, .feed: NexusPortfolioView()
        case .stocks:    NexusBinderView()
        case .scanner:   ScannerHubView()
        case .social:    SocialStudioHubView()
        case .sales, .vinted: NexusOrdersView()
        case .more:      MoreHubView()
        }
    }
}

extension Notification.Name {
    /// Posted by the print queue when a bordereau is printed; the object is the linked parcel id, if any.
    static let kardsLabelPrinted = Notification.Name("kards.labelPrinted")
}

extension RootNavigationView {
    /// Runs the proposed step from wherever the user is, without going back to a tab.
    func runNextStep(_ action: KardsNextStepAction) {
        container.nextStep = nil
        switch action {
        case .takePhoto(let id):
            guard let item = fetchStockItem(id) else { return }
            present(VintedPhotoStudioView(preselectedItem: item))
        case .prepareListing(let id):
            guard let item = fetchStockItem(id) else { return }
            present(VintedListingGeneratorSheet(item: item))
        case .createParcel(let saleID):
            let descriptor = FetchDescriptor<SaleRecord>(predicate: #Predicate { $0.id == saleID })
            guard let sale = try? modelContext.fetch(descriptor).first, sale.parcelId == nil else { return }
            let parcel = Parcel(trackingNumber: "", carrier: sale.channel == .vinted ? "Vinted Go / Mondial Relay" : "La Poste",
                                status: .toPrepare,
                                recipientName: sale.buyerName.isEmpty ? "Client \(sale.channel.label)" : sale.buyerName,
                                saleSummary: "\(sale.itemName) ×\(sale.quantitySold)")
            modelContext.insert(parcel)
            sale.parcelId = parcel.id
            KardsPersistence.save(modelContext)
            container.proposeNextStep(after: .parcelCreated(parcelID: parcel.id))
        case .printLabel:
            present(ThermalLabelCropperView())
        case .markShipped(let id):
            guard let parcel = fetchParcel(id) else { return }
            let previous = (parcel.status, parcel.shippedAt)
            parcel.status = .shipped
            parcel.shippedAt = Date()
            KardsPersistence.save(modelContext)
            container.showKardsToast("Colis marqué expédié") {
                parcel.status = previous.0
                parcel.shippedAt = previous.1
                KardsPersistence.save(modelContext)
            }
        case .printPending:
            KardsPrintQueue.shared.printPending()
        }
    }

    private func fetchStockItem(_ id: UUID) -> StockItem? {
        var descriptor = FetchDescriptor<StockItem>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? modelContext.fetch(descriptor).first
    }

    private func fetchParcel(_ id: UUID) -> Parcel? {
        var descriptor = FetchDescriptor<Parcel>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? modelContext.fetch(descriptor).first
    }

    private func present<Content: View>(_ view: Content) {
        KardsNextStepPresenter.shared.present(view, container: container, modelContext: modelContext)
    }
}
