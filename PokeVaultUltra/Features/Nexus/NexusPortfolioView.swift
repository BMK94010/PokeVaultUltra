import SwiftUI
import SwiftData
import Charts

/// Portefeuille: the collection read like a brokerage account — live value, curve, movers, allocation.
struct NexusPortfolioView: View {
    @Environment(AppContainer.self) private var container

    var body: some View {
        NexusPortfolioContent(workspace: container.activeWorkspace)
    }
}

/// Accueil content for one workspace: every query is filtered in the store and read once here.
private struct NexusPortfolioContent: View {
    let workspace: WorkspaceScope
    @Environment(AppContainer.self) private var container
    private var privacy: PrivacyManager { container.privacyManager }
    @Query(filter: NexusPortfolioQueries.held(.all), sort: \StockItem.updatedAt, order: .reverse) private var held: [StockItem]
    @Query(filter: #Predicate<PriceSnapshot> { $0.isGlobalPortfolio }, sort: \PriceSnapshot.date) private var snapshots: [PriceSnapshot]
    @Query(NexusPortfolioQueries.recentItems(.all)) private var recentItems: [StockItem]
    @Query(NexusPortfolioQueries.recentSales(.all)) private var recentSales: [SaleRecord]
    @State private var range: NexusRange = .month
    @State private var selected: StockItem?
    @State private var showAdd = false
    @State private var showSale = false
    @State private var showQG = false
    @State private var showMore = false
    @State private var failedPhotos = 0
    @State private var summary: NexusPortfolioSummary?

    init(workspace: WorkspaceScope) {
        self.workspace = workspace
        _held = Query(filter: NexusPortfolioQueries.held(workspace), sort: \StockItem.updatedAt, order: .reverse)
        _recentItems = Query(NexusPortfolioQueries.recentItems(workspace))
        _recentSales = Query(NexusPortfolioQueries.recentSales(workspace))
    }

    private var summaryKey: NexusPortfolioSummary.Key {
        let gmail = GmailSalesSyncService.shared
        return NexusPortfolioSummary.Key(workspace: workspace, holdings: NexusPortfolioSummary.fingerprint(held),
                                         failedPhotos: failedPhotos, gmailSyncing: gmail.isSyncing, lastGmailSync: gmail.lastSync)
    }

    var body: some View {
        let summary = summary
        let value = summary?.value ?? 0
        let curve = NexusPortfolioMath.curve(snapshots, range: range)
        KardsScreen(spacing: KardsMetrics.s4) {
            header
            KardsAdaptiveStack {
                KardsButton("Ajouter", icon: "plus", kind: .secondary) { showAdd = true }
                    .padding(.vertical, KardsMetrics.s1)
                    .accessibilityLabel("Ajouter au stock")
                KardsButton("Vendre", icon: "eurosign") { showSale = true }
                    .accessibilityLabel("Enregistrer une vente")
            }
            KardsTodayCard(workspace: workspace)
            NexusFeedSection(tasks: summary?.tasks ?? [])
            hero(value: value, cost: summary?.cost ?? 0, curve: curve)
                .redacted(reason: summary == nil ? .placeholder : [])
            chart(curve)
            KardsSegmented(items: NexusRange.allCases, selection: $range) { $0.label }
            movers(summary?.movers ?? [])
            if let summary {
                allocation(summary.slices, total: value)
                positions(summary.top)
            }
            NexusActivityList(items: recentItems, sales: recentSales, workspace: workspace)
                .padding(.bottom, KardsMetrics.s4)
        }
        .task { failedPhotos = DevinSentPhoto.load().filter { $0.status == .failed }.count }
        .task(id: summaryKey) { self.summary = NexusPortfolioSummary(held: held, failedPhotos: failedPhotos,
                                                                     lastGmailSync: GmailSalesSyncService.shared.lastSync,
                                                                     workspace: workspace) }
        .sheet(item: $selected) { NexusCardSheet(item: $0) }
        .sheet(isPresented: $showAdd) { EditItemSheet(existingItem: nil) }
        .sheet(isPresented: $showSale) { QuickSaleSheet(item: nil) }
        .sheet(isPresented: $showQG) { NavigationStack { QGDashboardView() } }
        .sheet(isPresented: $showMore) { MoreHubView() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            HStack(spacing: KardsMetrics.s2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Date.now.formatted(.dateTime.locale(Locale(identifier: "fr_FR")).weekday(.wide).day().month(.wide)))
                        .kardsText(.micro).foregroundStyle(KardsTokens.accent())
                    Text("Accueil").kardsText(.display).foregroundStyle(KardsTokens.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer()
                KardsSearchButton()
                Button { showMore = true } label: {
                    Label("Outils", systemImage: "square.grid.2x2").kardsText(.callout).frame(minHeight: KardsMetrics.touch)
                }.accessibilityLabel("Outils et réglages")
            }
            HStack(spacing: KardsMetrics.s2) {
                KardsWorkspaceSwitch()
                Button { showQG = true } label: { Label("Bilan", systemImage: "chart.bar.fill") }
                    .kardsText(.callout).frame(minWidth: KardsMetrics.minTapTarget, minHeight: KardsMetrics.touch)
                    .accessibilityLabel("Bilan détaillé")
                Spacer(minLength: 0)
                KardsIconButton(privacy.isBlurred ? "eye.slash" : "eye",
                                label: privacy.isBlurred ? "Afficher les montants" : "Masquer les montants") { privacy.toggleBlur() }
            }
        }
    }

    private func hero(value: Double, cost: Double, curve: [NexusPoint]) -> some View {
        let pnl = value - cost
        let start = curve.first?.value ?? value
        let delta = value - start
        return VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            KardsMicroLabel(text: "Valeur du stock")
            Text(value.formattedEUR())
                .kardsText(.amountL).lineLimit(1).minimumScaleFactor(0.65)
                .foregroundStyle(KardsTokens.text)
                .contentTransition(.numericText())
                .blur(radius: privacy.isBlurred ? 12 : 0)
            KardsAdaptiveStack(spacing: KardsMetrics.s2) {
                KardsPill(text: "\(NexusFormat.signedEUR(delta)) · \(range.label)", tint: NexusFormat.tint(delta))
                if cost > 0 {
                    KardsPill(text: "Plus-value \(NexusFormat.signedPercent(pnl / cost * 100))", tint: NexusFormat.tint(pnl), showDot: false)
                }
            }
            .blur(radius: privacy.isBlurred ? 8 : 0)
        }
        .accessibilityElement(children: .combine)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kardsCard(.hero, tint: KardsTokens.info)
        .accessibilityLabel(privacy.isBlurred ? "Valeur masquée" : "Valeur du stock \(value.formattedEUR()), variation \(NexusFormat.signedEUR(delta)) sur \(range.label)")
    }

    @ViewBuilder
    private func chart(_ curve: [NexusPoint]) -> some View {
        if curve.count >= 2 {
            let up = (curve.last?.value ?? 0) >= (curve.first?.value ?? 0)
            let tint = up ? KardsTokens.gain : KardsTokens.loss
            Chart(curve) { point in
                AreaMark(x: .value("Date", point.date), y: .value("Valeur", point.value))
                    .foregroundStyle(LinearGradient(colors: [tint.opacity(0.28), tint.opacity(0)], startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Date", point.date), y: .value("Valeur", point.value))
                    .foregroundStyle(tint)
                    .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    .interpolationMethod(.monotone)
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(height: 150)
            .blur(radius: privacy.isBlurred ? 10 : 0)
            .accessibilityLabel("Courbe de valeur du stock")
            .accessibilityHidden(privacy.isBlurred)
        } else {
            Text("La courbe apparaît après deux actualisations des cotes.")
                .kardsText(.caption)
                .foregroundStyle(KardsTokens.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 80)
                .kardsCard(padding: KardsMetrics.s3)
        }
    }

    @ViewBuilder
    private func movers(_ movers: [NexusMover]) -> some View {
        if !movers.isEmpty {
            KardsSection("Mouvements", subtitle: "Dernière actualisation des cotes")
            ScrollView(.horizontal) {
                HStack(spacing: KardsMetrics.s3) {
                    ForEach(movers) { mover in
                        Button { selected = mover.item } label: { moverTile(mover) }
                            .buttonStyle(KardsPressStyle(scale: 0.96))
                            .accessibilityLabel("\(mover.item.name), \(NexusFormat.signedPercent(mover.percent))")
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func moverTile(_ mover: NexusMover) -> some View {
        HStack(spacing: KardsMetrics.s2) {
            NexusHoloCard(item: mover.item, intensity: 0.5).frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(mover.item.name).kardsText(.caption).foregroundStyle(KardsTokens.text).lineLimit(2)
                Text(NexusFormat.signedPercent(mover.percent))
                    .kardsText(.amountS)
                    .foregroundStyle(NexusFormat.tint(mover.percent))
                Text(mover.item.marketQuoteUnit.formattedEUR())
                    .kardsText(.micro)
                    .foregroundStyle(KardsTokens.textSecondary)
                    .blur(radius: privacy.isBlurred ? 6 : 0)
            }
        }
        .frame(width: 168, alignment: .leading)
        .kardsCard(padding: KardsMetrics.s2)
    }

    @ViewBuilder
    private func allocation(_ slices: [NexusSlice], total: Double) -> some View {
        if total > 0 {
            KardsSection("Répartition")
            VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                GeometryReader { geo in
                    HStack(spacing: 2) {
                        ForEach(slices) { slice in
                            slice.tint.frame(width: max(4, geo.size.width * slice.value / total))
                        }
                    }
                    .clipShape(Capsule())
                }
                .frame(height: 10)
                ForEach(slices) { slice in
                    HStack {
                        Circle().fill(slice.tint).frame(width: 8, height: 8)
                        Text(slice.label).kardsText(.callout).foregroundStyle(KardsTokens.text)
                        Spacer()
                        Text(slice.value.formattedEUR())
                            .kardsText(.amountS)
                            .foregroundStyle(KardsTokens.text)
                            .blur(radius: privacy.isBlurred ? 6 : 0)
                        Text(String(format: "%.0f %%", slice.value / total * 100))
                            .kardsText(.caption)
                            .foregroundStyle(KardsTokens.textSecondary)
                            .frame(width: 44, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .kardsCard(padding: KardsMetrics.s4)
        }
    }

    @ViewBuilder
    private func positions(_ top: [StockItem]) -> some View {
        if top.isEmpty {
            KardsEmptyState(title: "Portefeuille vide", message: "Scanne ta première carte : elle apparaîtra ici avec sa cote.",
                            actionTitle: "Ouvrir la caméra") { container.selectedTab = .scanner }
        } else {
            KardsSection("Plus grosses positions") {
                Button("Stock") { KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = .stocks } }
                    .kardsText(.callout)
                    .frame(minHeight: 44)
            }
            VStack(spacing: 0) {
                ForEach(top) { item in
                    Button { selected = item } label: { NexusPositionRow(item: item) }
                        .buttonStyle(.plain)
                    if item.id != top.last?.id { Divider().overlay(KardsTokens.hairline) }
                }
            }
            .kardsCard(padding: KardsMetrics.s3)
        }
    }
}

/// One holding: holo thumbnail, name, set, value and unrealized gain.
struct NexusPositionRow: View {
    let item: StockItem
    @Environment(AppContainer.self) private var container
    private var privacy: PrivacyManager { container.privacyManager }

    var body: some View {
        HStack(spacing: KardsMetrics.s3) {
            NexusHoloCard(item: item, intensity: 0.4).frame(width: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).kardsText(.bodyStrong).foregroundStyle(KardsTokens.text).lineLimit(2)
                Text("\(item.setName) · ×\(item.quantity)").kardsText(.caption).foregroundStyle(KardsTokens.textSecondary).lineLimit(1)
            }
            Spacer(minLength: KardsMetrics.s2)
            VStack(alignment: .trailing, spacing: 2) {
                Text(item.totalMarketValue.formattedEUR()).kardsText(.amountS).foregroundStyle(KardsTokens.text)
                if item.totalPurchaseCost > 0 {
                    Text(NexusFormat.signedEUR(item.unrealizedProfitTotal))
                        .kardsText(.micro)
                        .foregroundStyle(NexusFormat.tint(item.unrealizedProfitTotal))
                }
            }
            .blur(radius: privacy.isBlurred ? 6 : 0)
        }
        .frame(minHeight: KardsMetrics.rowHeight)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
