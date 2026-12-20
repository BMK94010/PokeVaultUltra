import SwiftUI
import SwiftData

// MARK: - v10.0 Executive Apple-Pro Accueil (Interactive Scrubbing Chart · Clean · Accessible)

struct QGDashboardView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext
    @Environment(PrivacyManager.self) private var privacyManager

    @Query private var items: [StockItem]
    @Query(sort: \SaleRecord.date, order: .reverse) private var sales: [SaleRecord]
    @Query private var parcels: [Parcel]
    @Query private var wishlist: [WishlistItem]
    @Query(sort: \PriceSnapshot.date) private var snapshots: [PriceSnapshot]

    @State private var viewModel = QGDashboardViewModel()
    @State private var scrubbedIndex: Int? = nil
    @State private var compareMode = false
    @State private var compareStart: Int? = nil
    @State private var compareEnd: Int? = nil
    @State private var selectedHolding: StockItem? = nil
    @State private var showQuickAdd = false
    @State private var showQuickSale = false
    @State private var showIntelligenceSuite = false
    @State private var showSuperAI = false
    @State private var showListingGen = false
    @State private var showWishlistRadar = false
    @State private var showMarketPulse = false
    @State private var showBrocanteStealth = false
    @State private var showSettingsSheet = false
    @State private var show3DBinder = false
    @State private var showSwipeTriage = false
    @State private var showTerminalWall = false
    @State private var showBusinessPro = false
    @State private var showSystemControl = false

    var body: some View {
        let accent = PVObsidian.accent(for: container.activeWorkspace)
        let scopedItems = items.filter { container.activeWorkspace.matches(isPersonal: $0.isPersonal) && $0.quantity > 0 }
        let totalVal = viewModel.portfolioValue(items: scopedItems)
        let totalCost = viewModel.portfolioCost(items: scopedItems)
        let profit = viewModel.unrealizedProfit(items: scopedItems)
        let profitPct = viewModel.unrealizedProfitPercent(items: scopedItems)
        let proSales = sales.filter { !$0.isPersonal }
        let microSummary = MicroEnterpriseCalculator.summarize(
            sales: proSales,
            urssafRatePercent: container.urssafRatePercent
        )
        let parcelsPending = parcels.filter { $0.status == .toPrepare }.count
        let dormantCount = scopedItems.filter { $0.isDormant }.count
        let wishlistHits = wishlist.filter { $0.isTargetReached }.count
        let filteredSnaps = viewModel.filteredSnapshots(snapshots)

        // Live scrubbed value when dragging finger across chart
        let displayedValue: Double = {
            if let idx = scrubbedIndex, idx >= 0, idx < filteredSnaps.count {
                return filteredSnaps[idx].valueEUR
            }
            return totalVal
        }()
        let displayedSubtitle: String = {
            if let idx = scrubbedIndex, idx >= 0, idx < filteredSnaps.count {
                return filteredSnaps[idx].date.formatted(date: .abbreviated, time: .omitted)
            }
            return container.activeWorkspace == .perso ? "Collection personnelle" : "Portefeuille PokéPoka Pro"
        }()

        NavigationStack {
            ZStack {
                container.surfaceTheme.canvas.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        // 1. KARDS Commercial Top Bar + Focus Mode Strip
                        topExecutiveHeader(accent: accent)
                        kardsFocusAndQuickStrip(accent: accent)

                        // 2. Hero Portfolio Value + Interactive Touch-Scrub Chart
                        VStack(alignment: .leading, spacing: 14) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(displayedSubtitle)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(PVObsidian.textMuted)

                                PVNumericText(
                                    value: privacyManager.isBlurred ? "•••• €" : formatCleanEUR(displayedValue),
                                    font: .system(size: 40, weight: .bold, design: .rounded),
                                    color: PVObsidian.textPrimary
                                )

                                HStack(spacing: 8) {
                                    let isPos = profit >= 0
                                    let badgeColor = isPos ? PVObsidian.persoCyan : PVObsidian.signalRed
                                    Label(
                                        privacyManager.isBlurred ? "•••" : String(format: "%+.1f%% · %@", profitPct, formatSignedEUR(profit)),
                                        systemImage: isPos ? "arrow.up.right" : "arrow.down.right"
                                    )
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(badgeColor)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(badgeColor.opacity(0.14), in: Capsule())

                                    Text("\(scopedItems.reduce(0) { $0 + $1.quantity }) articles")
                                        .font(.caption)
                                        .foregroundStyle(PVObsidian.textMuted)
                                }
                            }

                            // Interactive Scrubbing Curve (drag finger across chart!)
                            interactiveScrubChart(snapshots: filteredSnaps, accent: accent)
                                .frame(height: 112)

                            dateComparisonRow(snapshots: filteredSnaps, accent: accent)

                            // Clean Timeframe Pills
                            HStack(spacing: 6) {
                                ForEach(ChartTimeframe.allCases) { tf in
                                    let active = viewModel.selectedTimeframe == tf
                                    Button {
                                        withAnimation(PVLiquidTokens.microSpring) {
                                            viewModel.selectedTimeframe = tf
                                            scrubbedIndex = nil
                                            compareStart = nil
                                            compareEnd = nil
                                        }
                                        Haptics.selection()
                                    } label: {
                                        Text(tf.rawValue)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(active ? .white : PVObsidian.textMuted)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 7)
                                            .background(active ? accent : PVObsidian.cardElevated, in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .pvBento(radius: 22, padding: 18)

                        // 3. Clean Primary Action Row (2 spacious accessible pills)
                        HStack(spacing: 12) {
                            Button {
                                Haptics.selection()
                                showQuickAdd = true
                            } label: {
                                Label("Ajouter une carte", systemImage: "plus")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .background(accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(PVScaleButtonStyle())

                            Button {
                                Haptics.selection()
                                showQuickSale = true
                            } label: {
                                Label("Vendre", systemImage: "eurosign")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(PVObsidian.textPrimary)
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .background(PVObsidian.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(PVObsidian.hairline, lineWidth: 1))
                            }
                            .buttonStyle(PVScaleButtonStyle())
                        }

                        // 4. Clean 2-Card Executive Summary
                        HStack(spacing: 12) {
                            Button {
                                Haptics.selection()
                                withAnimation(PVLiquidTokens.spatialSpring) { container.selectedTab = .sales }
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    PVMicroLabel(text: container.activeWorkspace == .perso ? "COÛT D'ACHAT" : "NET DU MOIS")
                                    PVNumericText(
                                        value: privacyManager.isBlurred ? "•••" : formatCleanEUR(container.activeWorkspace == .perso ? totalCost : microSummary.monthlyNetAfterTaxEUR),
                                        font: .title3.weight(.bold),
                                        color: PVObsidian.textPrimary
                                    )
                                    Text(container.activeWorkspace == .perso ? "Capital investi" : "Après URSSAF")
                                        .font(.caption)
                                        .foregroundStyle(PVObsidian.textMuted)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .pvBento(radius: 18, padding: 15)
                            }
                            .buttonStyle(PVScaleButtonStyle())

                            Button {
                                Haptics.selection()
                                showWishlistRadar = true
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    PVMicroLabel(text: "À SUIVRE")
                                    Text("\(parcelsPending) colis · \(wishlistHits) alertes")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(parcelsPending > 0 ? PVObsidian.signalRed : PVObsidian.textPrimary)
                                        .lineLimit(1)
                                    Text("\(dormantCount) cartes > 30 jours")
                                        .font(.caption)
                                        .foregroundStyle(PVObsidian.textMuted)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .pvBento(radius: 18, padding: 15)
                            }
                            .buttonStyle(PVScaleButtonStyle())
                        }

                        // 5. Interactive Tools Carousel (Clean readable cards)
                        VStack(alignment: .leading, spacing: 10) {
                            PVMicroLabel(text: "OUTILS PRO")
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    toolCard("Devin IA", subtitle: "FR · KR · Scellé", icon: "sparkles", tint: Color.purple) { showSuperAI = true }
                                    toolCard("Brocante", subtitle: "Offre cash", icon: "banknote.fill", tint: accent) { showBrocanteStealth = true }
                                    toolCard("Treemap", subtitle: "FR vs KR", icon: "square.grid.2x2.fill", tint: PVObsidian.persoCyan) { showMarketPulse = true }
                                    toolCard("Fiches SEO", subtitle: "Pro & Perso", icon: "doc.text.fill", tint: Color.orange) { showListingGen = true }
                                    toolCard("Intelligence", subtitle: "10 moteurs", icon: "brain.head.profile", tint: accent) { showIntelligenceSuite = true }
                                }
                            }
                        }

                        // 6. Interactive Top Holdings (Tap any card -> ItemDetailView)
                        let topItems = scopedItems.sorted { $0.totalMarketValue > $1.totalMarketValue }.prefix(5)
                        if !topItems.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                HStack {
                                    PVMicroLabel(text: "ACTIFS PRINCIPAUX")
                                    Spacer()
                                    Button("Voir le stock") {
                                        withAnimation(PVLiquidTokens.spatialSpring) { container.selectedTab = .stocks }
                                    }
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(accent)
                                }

                                VStack(spacing: 0) {
                                    ForEach(Array(topItems.enumerated()), id: \.element.id) { idx, item in
                                        Button {
                                            Haptics.selection()
                                            selectedHolding = item
                                        } label: {
                                            HStack(spacing: 12) {
                                                Text(item.language.shortCode)
                                                    .font(.caption2.weight(.bold))
                                                    .foregroundStyle(KardsTokens.text)
                                                    .frame(width: 32, height: 32)
                                                    .background((item.language == .kr ? PVObsidian.persoCyan : accent).opacity(0.22), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(item.name)
                                                        .font(.subheadline.weight(.semibold))
                                                        .foregroundStyle(PVObsidian.textPrimary)
                                                        .lineLimit(1)
                                                    Text("\(item.setName) · \(item.condition.code) · ×\(item.quantity)")
                                                        .font(.caption)
                                                        .foregroundStyle(PVObsidian.textMuted)
                                                        .lineLimit(1)
                                                }
                                                Spacer()
                                                PVNumericText(
                                                    value: privacyManager.isBlurred ? "•••" : formatCleanEUR(item.totalMarketValue),
                                                    font: .subheadline.weight(.semibold),
                                                    color: PVObsidian.textPrimary
                                                )
                                                Image(systemName: "chevron.right")
                                                    .font(.caption2.weight(.semibold))
                                                    .foregroundStyle(PVObsidian.textMuted)
                                            }
                                            .padding(.vertical, 11)
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)

                                        if idx < topItems.count - 1 {
                                            Rectangle().fill(PVObsidian.hairline).frame(height: 1)
                                        }
                                    }
                                }
                                .pvBento(radius: 20, padding: 14)
                            }
                        }

                        // 7. System Pulse Health Diodes
                        SystemPulseHealthBar()
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 28)
                }
            }
            .navigationDestination(item: $selectedHolding) { item in
                ItemDetailView(item: item)
            }
            .sheet(isPresented: $showQuickAdd) { EditItemSheet(existingItem: nil) }
            .sheet(isPresented: $showQuickSale) { QuickSaleSheet(item: nil) }
            .sheet(isPresented: $showIntelligenceSuite) { ProIntelligenceSuiteView() }
            .sheet(isPresented: $showSuperAI) { SuperVisionAIView() }
            .sheet(isPresented: $showListingGen) { ProductListingGeneratorView() }
            .sheet(isPresented: $showWishlistRadar) { WishlistPriceRadarView() }
            .sheet(isPresented: $showMarketPulse) { MarketPulseTreemapView() }
            .sheet(isPresented: $showBrocanteStealth) { BrocanteStealthCounterView() }
            .sheet(isPresented: $showSettingsSheet) { MoreHubView() }
            .sheet(isPresented: $show3DBinder) { Kards3DBinderView() }
            .sheet(isPresented: $showSwipeTriage) { KardsStockTriageSwipeView() }
            .sheet(isPresented: $showTerminalWall) { KardsTerminalWallView() }
            .sheet(isPresented: $showBusinessPro) { KardsBusinessCommercialHubView() }
            .sheet(isPresented: $showSystemControl) { KardsSystemStudioControlView() }
        }
    }

    // MARK: - KARDS Focus Mode & Commercial Vault Quick Strip

    private func kardsFocusAndQuickStrip(accent: Color) -> some View {
        let theme = container.surfaceTheme
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                KardsMonogram(size: 20, accent: accent)
                Text("KARDS // \(container.activeWorkspace == .perso ? "PERSO" : "PRO")")
                    .kardsFont(11.5, weight: .bold, design: .monospaced)
                    .tracking(2)
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                KardsMicroLEDPill(label: theme.rawValue, color: accent, theme: theme)
                    .onTapGesture { showSystemControl = true; Haptics.selection() }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    kardsShortcutPill("Portail 100%", icon: "square.grid.2x2.fill", accent: accent, theme: theme) {
                        container.showUniversalPortal = true
                    }
                    kardsShortcutPill("Classeur 3D", icon: "book.pages.fill", accent: accent, theme: theme) {
                        show3DBinder = true
                    }
                    kardsShortcutPill("Tri Swipe", icon: "hand.draw.fill", accent: accent, theme: theme) {
                        showSwipeTriage = true
                    }
                    kardsShortcutPill("Mur Cotes", icon: "tablecells.fill", accent: accent, theme: theme) {
                        showTerminalWall = true
                    }
                    kardsShortcutPill("Business Pro", icon: "building.columns.fill", accent: accent, theme: theme) {
                        showBusinessPro = true
                    }
                }
            }
        }
    }

    private func kardsShortcutPill(_ title: String, icon: String, accent: Color, theme: KardsSurfaceTheme, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Label(title, systemImage: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(theme.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(theme.hairline, lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Top Executive Header

    private func topExecutiveHeader(accent: Color) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                ForEach(WorkspaceScope.allCases) { ws in
                    let active = container.activeWorkspace == ws
                    Button {
                        withAnimation(PVLiquidTokens.spatialSpring) {
                            container.activeWorkspace = ws
                        }
                        Haptics.selection()
                    } label: {
                        Text(ws == .pro ? "Pro" : (ws == .perso ? "Perso" : "Tout"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(active ? .white : PVObsidian.textMuted)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 7)
                            .background(active ? accent : Color.clear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(PVObsidian.card, in: Capsule())
            .overlay(Capsule().strokeBorder(PVObsidian.hairline, lineWidth: 1))

            Spacer()

            headerCircle(icon: privacyManager.isBlurred ? "eye.slash" : "eye") {
                withAnimation(PVLiquidTokens.microSpring) { privacyManager.toggleBlur() }
            }
            headerCircle(icon: "magnifyingglass") {
                container.showQuickCommand = true
            }
            headerCircle(icon: "gearshape") {
                showSettingsSheet = true
            }
        }
    }

    private func headerCircle(icon: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Image(systemName: icon)
                .kardsFont(14, weight: .medium)
                .foregroundStyle(PVObsidian.textPrimary)
                .frame(width: 38, height: 38)
                .background(PVObsidian.card, in: Circle())
                .overlay(Circle().strokeBorder(PVObsidian.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func toolCard(_ title: String, subtitle: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon)
                    .kardsFont(16, weight: .semibold)
                    .foregroundStyle(tint)
                    .frame(width: 34, height: 34)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PVObsidian.textPrimary)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(PVObsidian.textMuted)
            }
            .frame(width: 118, alignment: .leading)
            .pvBento(radius: 18, padding: 13)
        }
        .buttonStyle(PVScaleButtonStyle())
    }

    // MARK: - Interactive Touch-Scrubbing Chart

    private func interactiveScrubChart(snapshots: [PriceSnapshot], accent: Color) -> some View {
        GeometryReader { geo in
            let points: [Double] = snapshots.map { $0.valueEUR }
            let minV = points.min() ?? 0
            let maxV = max((points.max() ?? 1), minV + 1)

            ZStack {
                if points.count < 2 {
                    Text("La courbe apparaîtra après deux relevés de cotes.")
                        .font(.caption)
                        .foregroundStyle(container.surfaceTheme.textSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                if let a = compareStart, let b = compareEnd, points.count >= 2, max(a, b) < points.count {
                    let step = geo.size.width / CGFloat(points.count - 1)
                    Rectangle()
                        .fill(accent.opacity(0.14))
                        .frame(width: max(CGFloat(abs(b - a)) * step, 2), height: geo.size.height)
                        .position(x: CGFloat(a + b) / 2 * step, y: geo.size.height / 2)
                }
                // Soft gradient area under curve
                Path { path in
                    for (idx, v) in points.enumerated() {
                        let x = geo.size.width * CGFloat(idx) / CGFloat(max(points.count - 1, 1))
                        let normY = (v - minV) / (maxV - minV)
                        let y = geo.size.height * (1.0 - CGFloat(normY) * 0.85 - 0.08)
                        if idx == 0 {
                            path.move(to: CGPoint(x: x, y: geo.size.height))
                            path.addLine(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                    path.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height))
                    path.closeSubpath()
                }
                .fill(LinearGradient(colors: [accent.opacity(0.24), accent.opacity(0.0)], startPoint: .top, endPoint: .bottom))

                // Crisp curve stroke
                Path { path in
                    for (idx, v) in points.enumerated() {
                        let x = geo.size.width * CGFloat(idx) / CGFloat(max(points.count - 1, 1))
                        let normY = (v - minV) / (maxV - minV)
                        let y = geo.size.height * (1.0 - CGFloat(normY) * 0.85 - 0.08)
                        if idx == 0 { path.move(to: CGPoint(x: x, y: y)) }
                        else { path.addLine(to: CGPoint(x: x, y: y)) }
                    }
                }
                .stroke(accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))

                // Live finger-scrub hairline & dot
                if let idx = scrubbedIndex, idx >= 0, idx < points.count {
                    let x = geo.size.width * CGFloat(idx) / CGFloat(max(points.count - 1, 1))
                    let normY = (points[idx] - minV) / (maxV - minV)
                    let y = geo.size.height * (1.0 - CGFloat(normY) * 0.85 - 0.08)
                    Rectangle()
                        .fill(Color.white.opacity(0.28))
                        .frame(width: 1, height: geo.size.height)
                        .position(x: x, y: geo.size.height / 2)
                    Circle()
                        .fill(accent)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                        .position(x: x, y: y)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { val in
                        guard snapshots.count >= 2 else { return }
                        let ratio = min(max(val.location.x / max(geo.size.width, 1), 0), 1)
                        let nextIdx = Int(round(ratio * CGFloat(snapshots.count - 1)))
                        if compareMode {
                            let startRatio = min(max(val.startLocation.x / max(geo.size.width, 1), 0), 1)
                            compareStart = Int(round(startRatio * CGFloat(snapshots.count - 1)))
                            if nextIdx != compareEnd {
                                compareEnd = nextIdx
                                Haptics.selection()
                            }
                            return
                        }
                        if nextIdx != scrubbedIndex {
                            scrubbedIndex = nextIdx
                            Haptics.selection()
                        }
                    }
                    .onEnded { _ in
                        withAnimation(PVLiquidTokens.microSpring) { scrubbedIndex = nil }
                    }
            )
        }
    }

    /// Compare two dates: turn the mode on, then drag across the chart from the first date to the second.
    private func dateComparisonRow(snapshots: [PriceSnapshot], accent: Color) -> some View {
        let theme = container.surfaceTheme
        return HStack(spacing: 10) {
            Button {
                compareMode.toggle()
                compareStart = nil
                compareEnd = nil
                Haptics.selection()
            } label: {
                Label(compareMode ? "Comparaison active" : "Comparer 2 dates", systemImage: "arrow.left.and.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(compareMode ? accent : theme.textSecondary)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 36)
                    .background(compareMode ? accent.opacity(0.16) : theme.surfaceElevated, in: Capsule())
            }
            .buttonStyle(.plain)

            if compareMode {
                Text(comparisonText(snapshots: snapshots))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
    }

    private func comparisonText(snapshots: [PriceSnapshot]) -> String {
        guard snapshots.count >= 2 else { return "Pas encore assez d'historique." }
        guard let a = compareStart, let b = compareEnd, a != b, max(a, b) < snapshots.count else {
            return "Glisse sur la courbe de la première date à la seconde."
        }
        if privacyManager.isBlurred { return "•••" }
        let first = snapshots[min(a, b)]
        let last = snapshots[max(a, b)]
        let delta = last.valueEUR - first.valueEUR
        let percent = first.valueEUR > 0 ? delta / first.valueEUR * 100 : 0
        let from = first.date.formatted(date: .abbreviated, time: .omitted)
        let to = last.date.formatted(date: .abbreviated, time: .omitted)
        return "\(from) → \(to) : \(formatSignedEUR(delta)) (\(String(format: "%+.1f", percent)) %)"
    }

    private func formatCleanEUR(_ v: Double) -> String {
        if abs(v) >= 1000 {
            return String(format: "%.0f €", v)
        }
        return String(format: "%.2f €", v).replacingOccurrences(of: ".", with: ",")
    }

    private func formatSignedEUR(_ v: Double) -> String {
        String(format: "%+.0f €", v)
    }
}
