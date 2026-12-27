import SwiftUI
import SwiftData
import Charts

/// Portefeuille: the collection read like a brokerage account — live value, curve, movers, allocation.
struct NexusPortfolioView: View {
    @Environment(AppContainer.self) private var container
    private var privacy: PrivacyManager { container.privacyManager }
    @Query(sort: \StockItem.updatedAt, order: .reverse) private var items: [StockItem]
    @Query(sort: \PriceSnapshot.date) private var snapshots: [PriceSnapshot]
    @State private var range: NexusRange = .month
    @State private var selected: StockItem?
    @State private var showQG = false
    @State private var showMore = false

    private var held: [StockItem] {
        items.filter { $0.quantity > 0 && container.activeWorkspace.matches(isPersonal: $0.isPersonal) }
    }

    var body: some View {
        let held = held
        let value = held.reduce(0) { $0 + $1.totalMarketValue }
        let cost = held.reduce(0) { $0 + $1.totalPurchaseCost }
        let curve = NexusPortfolioMath.curve(snapshots, range: range)
        KardsScreen(spacing: KardsMetrics.s5) {
            header
            KardsTodayCard(workspace: container.activeWorkspace)
            NexusFeedSection(showsActivity: false)
            hero(value: value, cost: cost, curve: curve)
            chart(curve)
            KardsSegmented(items: NexusRange.allCases, selection: $range) { $0.label }
            movers(NexusPortfolioMath.movers(held))
            allocation(held, total: value)
            positions(held)
            NexusFeedSection(showsTasks: false)
        }
        .sheet(item: $selected) { NexusCardSheet(item: $0) }
        .sheet(isPresented: $showQG) { NavigationStack { QGDashboardView() } }
        .sheet(isPresented: $showMore) { NavigationStack { MoreHubView() } }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            HStack(spacing: KardsMetrics.s2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("KARDS").kardsText(.micro).foregroundStyle(KardsTokens.textTertiary)
                    Text("Accueil").kardsText(.display).foregroundStyle(KardsTokens.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer()
                KardsSearchButton()
                KardsIconButton("chart.bar.doc.horizontal", label: "Ouvrir le QG détaillé") { showQG = true }
                KardsIconButton("square.grid.2x2", label: "Plus d'outils et réglages") { showMore = true }
            }
            HStack(spacing: KardsMetrics.s2) {
                KardsWorkspaceSwitch()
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
            Text(value.formattedEUR())
                .kardsText(.hero)
                .foregroundStyle(KardsTokens.text)
                .contentTransition(.numericText())
                .blur(radius: privacy.isBlurred ? 12 : 0)
            HStack(spacing: KardsMetrics.s2) {
                KardsPill(text: "\(NexusFormat.signedEUR(delta)) · \(range.label)", tint: NexusFormat.tint(delta))
                if cost > 0 {
                    KardsPill(text: "Plus-value \(NexusFormat.signedPercent(pnl / cost * 100))", tint: NexusFormat.tint(pnl), showDot: false)
                }
            }
            .blur(radius: privacy.isBlurred ? 8 : 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Valeur du portefeuille \(value.formattedEUR()), variation \(NexusFormat.signedEUR(delta)) sur \(range.label)")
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
            .accessibilityLabel("Courbe de valeur du portefeuille")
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
                Text(mover.item.name).kardsText(.caption).foregroundStyle(KardsTokens.text).lineLimit(1)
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
    private func allocation(_ held: [StockItem], total: Double) -> some View {
        let slices = NexusPortfolioMath.allocation(held)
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
    private func positions(_ held: [StockItem]) -> some View {
        let top = held.sorted { $0.totalMarketValue > $1.totalMarketValue }.prefix(6)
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
                ForEach(Array(top)) { item in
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
                Text(item.name).kardsText(.bodyStrong).foregroundStyle(KardsTokens.text).lineLimit(1)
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
