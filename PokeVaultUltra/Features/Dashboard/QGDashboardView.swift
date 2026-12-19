import SwiftUI
import SwiftData

// MARK: - v9.0 HOME — Completely Rebuilt Obsidian Asymmetric Bento Layout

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
    @State private var showQuickAdd = false
    @State private var showQuickSale = false
    @State private var showIntelligenceSuite = false
    @State private var showSuperAI = false
    @State private var showListingGen = false
    @State private var showWishlistRadar = false
    @State private var showMarketPulse = false
    @State private var showBrocanteStealth = false
    @State private var showSettingsSheet = false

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

        ZStack {
            PVObsidian.canvas.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    // 1. Minimal Editorial Top Bar (Workspace Pill + 3 Circular Orbs)
                    topHeaderBar(accent: accent)

                    // 2. Oversized Editorial Net Worth Hero
                    VStack(alignment: .leading, spacing: 6) {
                        PVMicroLabel(text: container.activeWorkspace == .perso ? "COLLECTION PERSO · VALEUR" : "POKÉPOKA PRO · VALEUR DU VAULT")
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            PVNumericText(
                                value: privacyManager.isBlurred ? "•••• €" : formatCompactEUR(totalVal),
                                font: .system(size: 46, weight: .black, design: .rounded),
                                color: .white
                            )
                            Spacer()
                        }
                        HStack(spacing: 8) {
                            let isPos = profit >= 0
                            let deltaColor = isPos ? accent : PVObsidian.signalRed
                            HStack(spacing: 4) {
                                Image(systemName: isPos ? "arrow.up.right" : "arrow.down.right")
                                    .font(.system(size: 10, weight: .black))
                                Text(privacyManager.isBlurred ? "•••" : String(format: "%+.1f%% (%@)", profitPct, formatSignedEUR(profit)))
                                    .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                            }
                            .foregroundStyle(isPos ? .black : .white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(deltaColor, in: Capsule())

                            Text("\(scopedItems.reduce(0) { $0 + $1.quantity }) cartes")
                                .font(.caption.bold())
                                .foregroundStyle(PVObsidian.textMuted)
                        }
                    }
                    .padding(.top, 4)

                    // 3. Asymmetric 2-Column Bento Matrix
                    HStack(alignment: .top, spacing: 12) {
                        // Left Tall Bento: Minimalist Sparkline + Invested Cost
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                PVMicroLabel(text: "COURBE")
                                Spacer()
                                Button {
                                    Task {
                                        _ = await container.pricingService.refreshAllQuotes(items: items, context: modelContext)
                                        Haptics.success()
                                    }
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.caption.bold())
                                        .foregroundStyle(accent)
                                }
                                .disabled(container.pricingService.isSyncing)
                            }

                            minimalSparkline(snapshots: viewModel.filteredSnapshots(snapshots), accent: accent)
                                .frame(height: 82)

                            Spacer(minLength: 4)

                            VStack(alignment: .leading, spacing: 2) {
                                PVMicroLabel(text: "INVESTI")
                                PVNumericText(
                                    value: privacyManager.isBlurred ? "••••" : formatCompactEUR(totalCost),
                                    font: .system(size: 18, weight: .black, design: .rounded),
                                    color: .white
                                )
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 192, alignment: .topLeading)
                        .pvBento(radius: 24, padding: 15, borderTint: accent)

                        // Right Stacked Column: Net Margin + Live Radar
                        VStack(spacing: 12) {
                            // Top Right Card: Monthly Net After URSSAF
                            Button {
                                Haptics.selection()
                                withAnimation(PVLiquidTokens.spatialSpring) { container.selectedTab = .sales }
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    PVMicroLabel(text: container.activeWorkspace == .perso ? "PLUS-VALUE" : "NET MOIS")
                                    PVNumericText(
                                        value: privacyManager.isBlurred ? "•••" : formatCompactEUR(container.activeWorkspace == .perso ? profit : microSummary.monthlyNetAfterTaxEUR),
                                        font: .system(size: 22, weight: .black, design: .rounded),
                                        color: accent
                                    )
                                    Text(container.activeWorkspace == .perso ? "Latente" : "Après URSSAF")
                                        .font(.caption2)
                                        .foregroundStyle(PVObsidian.textMuted)
                                }
                                .frame(maxWidth: .infinity, minHeight: 90, alignment: .leading)
                                .pvBento(radius: 22, padding: 14)
                            }
                            .buttonStyle(PVScaleButtonStyle())

                            // Bottom Right Card: Live Alerts / Parcels
                            Button {
                                Haptics.selection()
                                showWishlistRadar = true
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    PVMicroLabel(text: "RADAR LIVE")
                                    HStack(spacing: 10) {
                                        statMini(value: "\(parcelsPending)", label: "Colis", tint: parcelsPending > 0 ? PVObsidian.signalRed : .white)
                                        statMini(value: "\(dormantCount)", label: ">30j", tint: dormantCount > 0 ? accent : .white)
                                        statMini(value: "\(wishlistHits)", label: "Prix", tint: wishlistHits > 0 ? PVObsidian.proLime : .white)
                                    }
                                }
                                .frame(maxWidth: .infinity, minHeight: 90, alignment: .leading)
                                .pvBento(radius: 22, padding: 14)
                            }
                            .buttonStyle(PVScaleButtonStyle())
                        }
                        .frame(maxWidth: .infinity)
                    }

                    // 4. 4-Square Command Bento Dock
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                        PVBentoActionSquare(title: "Devin IA", icon: "sparkles", tint: PVTheme.accentViolet) { showSuperAI = true }
                        PVBentoActionSquare(title: "Brocante", icon: "banknote.fill", tint: accent) { showBrocanteStealth = true }
                        PVBentoActionSquare(title: "Treemap", icon: "square.grid.2x2.fill", tint: PVObsidian.persoCyan) { showMarketPulse = true }
                        PVBentoActionSquare(title: "Fiches", icon: "doc.text.fill", tint: .white) { showListingGen = true }
                    }

                    // 5. High-Contrast Primary Pill Actions
                    HStack(spacing: 10) {
                        Button {
                            Haptics.selection()
                            showQuickAdd = true
                        } label: {
                            Label("Ajouter", systemImage: "plus")
                                .font(.system(size: 13, weight: .black))
                                .foregroundStyle(.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(accent, in: Capsule())
                        }
                        .buttonStyle(PVScaleButtonStyle())

                        Button {
                            Haptics.selection()
                            showQuickSale = true
                        } label: {
                            Label("Vendre", systemImage: "eurosign")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(PVObsidian.cardElevated, in: Capsule())
                                .overlay(Capsule().strokeBorder(PVObsidian.hairline, lineWidth: 1))
                        }
                        .buttonStyle(PVScaleButtonStyle())

                        Button {
                            Haptics.selection()
                            showIntelligenceSuite = true
                        } label: {
                            Image(systemName: "brain.head.profile")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 48, height: 44)
                                .background(PVObsidian.cardElevated, in: Capsule())
                                .overlay(Capsule().strokeBorder(PVObsidian.hairline, lineWidth: 1))
                        }
                        .buttonStyle(PVScaleButtonStyle())
                    }

                    // 6. Top Movers FinTech Ticker Feed
                    let topItems = scopedItems.sorted { $0.totalMarketValue > $1.totalMarketValue }.prefix(5)
                    if !topItems.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                PVMicroLabel(text: "TOP ACTIFS DU VAULT")
                                Spacer()
                                Button("Tout voir") {
                                    withAnimation(PVLiquidTokens.spatialSpring) { container.selectedTab = .stocks }
                                }
                                .font(.caption2.bold())
                                .foregroundStyle(accent)
                            }

                            ForEach(Array(topItems)) { item in
                                HStack(spacing: 12) {
                                    Text(item.language.shortCode)
                                        .font(.system(size: 10, weight: .black))
                                        .foregroundStyle(.black)
                                        .frame(width: 30, height: 30)
                                        .background(item.language == .kr ? PVObsidian.persoCyan : accent, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name)
                                            .font(.subheadline.bold())
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                        Text("\(item.setName) · \(item.condition.code) · ×\(item.quantity)")
                                            .font(.caption2)
                                            .foregroundStyle(PVObsidian.textMuted)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    PVNumericText(
                                        value: privacyManager.isBlurred ? "•••" : formatCompactEUR(item.totalMarketValue),
                                        font: .subheadline.bold(),
                                        color: .white
                                    )
                                }
                                .padding(.vertical, 4)
                            }
                        }
                        .pvBento(radius: 24, padding: 16)
                    }

                    // 7. System Pulse Health Diodes
                    SystemPulseHealthBar()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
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
    }

    // MARK: - Editorial Header Bar

    private func topHeaderBar(accent: Color) -> some View {
        HStack(spacing: 8) {
            // Compact PRO / PERSO / TOUT pill switcher
            HStack(spacing: 2) {
                ForEach(WorkspaceScope.allCases) { ws in
                    let active = container.activeWorkspace == ws
                    Button {
                        withAnimation(PVLiquidTokens.spatialSpring) {
                            container.activeWorkspace = ws
                        }
                        Haptics.selection()
                    } label: {
                        Text(ws == .pro ? "PRO" : (ws == .perso ? "PERSO" : "TOUT"))
                            .font(.system(size: 10.5, weight: .black, design: .rounded))
                            .tracking(0.8)
                            .foregroundStyle(active ? .black : PVObsidian.textMuted)
                            .padding(.horizontal, 11)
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

            headerOrb(icon: privacyManager.isBlurred ? "eye.slash.fill" : "eye.fill") {
                withAnimation(PVLiquidTokens.microSpring) { privacyManager.toggleBlur() }
            }
            headerOrb(icon: "magnifyingglass") {
                container.showQuickCommand = true
            }
            headerOrb(icon: "gearshape.fill") {
                showSettingsSheet = true
            }
        }
    }

    private func headerOrb(icon: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(PVObsidian.card, in: Circle())
                .overlay(Circle().strokeBorder(PVObsidian.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func statMini(value: String, label: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.system(size: 17, weight: .black, design: .rounded).monospacedDigit())
                .foregroundStyle(tint)
            Text(label)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(PVObsidian.textMuted)
        }
    }

    private func minimalSparkline(snapshots: [PriceSnapshot], accent: Color) -> some View {
        GeometryReader { geo in
            let vals = snapshots.map { $0.valueEUR }
            let points: [Double] = vals.count >= 2 ? vals : [10, 14, 13, 18, 22, 20, 26]
            let minV = points.min() ?? 0
            let maxV = max((points.max() ?? 1), minV + 1)

            Path { path in
                for (idx, v) in points.enumerated() {
                    let x = geo.size.width * CGFloat(idx) / CGFloat(max(points.count - 1, 1))
                    let normY = (v - minV) / (maxV - minV)
                    let y = geo.size.height * (1.0 - CGFloat(normY))
                    if idx == 0 { path.move(to: CGPoint(x: x, y: y)) }
                    else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
            }
            .stroke(accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            .shadow(color: accent.opacity(0.45), radius: 6, y: 3)
        }
    }

    private func formatCompactEUR(_ v: Double) -> String {
        if abs(v) >= 1000 {
            return String(format: "%.0f €", v)
        }
        return String(format: "%.2f €", v).replacingOccurrences(of: ".", with: ",")
    }

    private func formatSignedEUR(_ v: Double) -> String {
        String(format: "%+.0f €", v)
    }
}
