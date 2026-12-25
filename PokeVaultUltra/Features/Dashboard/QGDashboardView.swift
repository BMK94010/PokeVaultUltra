import SwiftUI
import SwiftData

/// Accueil: where the stock stands today. One dominant figure (stock value), the flagship cards shown large.
struct QGDashboardView: View {
    @Environment(AppContainer.self) private var container
    @Environment(PrivacyManager.self) private var privacyManager
    @Environment(\.kards) private var k

    @Query private var items: [StockItem]
    @Query private var parcels: [Parcel]
    @Query(sort: \PriceSnapshot.date) private var snapshots: [PriceSnapshot]
    @Query(sort: \SaleRecord.date, order: .reverse) private var sales: [SaleRecord]

    @State private var viewModel = QGDashboardViewModel()
    @State private var scrubbedIndex: Int? = nil
    @State private var compareMode = false
    @State private var compareStart: Int? = nil
    @State private var compareEnd: Int? = nil
    @State private var selectedHolding: StockItem? = nil
    @State private var ambient: Color? = nil
    @State private var showQuickAdd = false
    @State private var showQuickSale = false
    @State private var showSettingsSheet = false
    @State private var showBinder = false
    @State private var showTerminalWall = false
    @State private var showGlobalSearch = false

    private var scopedItems: [StockItem] {
        items.filter { container.activeWorkspace.matches(isPersonal: $0.isPersonal) && $0.quantity > 0 }
    }

    var body: some View {
        let accent = KardsTokens.accent(container.activeWorkspace)
        let scoped = scopedItems
        let filteredSnaps = viewModel.filteredSnapshots(snapshots)
        let flagships = Array(scoped.sorted { $0.totalMarketValue > $1.totalMarketValue }.prefix(8))

        NavigationStack {
            KardsScreen(ambient: ambient) {
                greeting
                Button { showGlobalSearch = true } label: {
                    Label("Rechercher cartes, ventes, clients", systemImage: "magnifyingglass")
                        .font(.subheadline)
                        .foregroundStyle(KardsTokens.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.horizontal, 12)
                        .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Rechercher dans les cartes, les ventes et les clients")
                topBar
                if scoped.isEmpty {
                    KardsEmptyState(
                        title: container.activeWorkspace == .perso ? "Ta collection est vide" : "Ton stock est vide",
                        message: "Scanne ta première carte ou ajoute-la à la main.",
                        actionTitle: "Ajouter au stock"
                    ) { showQuickAdd = true }
                } else {
                    heroCard(scoped: scoped, snapshots: filteredSnaps, accent: accent)
                    if !flagships.isEmpty { flagshipCarousel(flagships) }
                    todayTiles(scoped: scoped)
                    shortcuts(accent: accent)
                    SystemPulseHealthBar()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $selectedHolding) { item in
                ItemDetailView(item: item)
            }
            .task(id: flagships.first?.id) {
                let top = flagships.first
                ambient = await KardsAmbient.tint(urlString: top?.imageURLString, localFilename: top?.localImageFilename)
            }
        }
        .sheet(isPresented: $showQuickAdd) { EditItemSheet(existingItem: nil) }
        .sheet(isPresented: $showQuickSale) { QuickSaleSheet(item: nil) }
        .sheet(isPresented: $showSettingsSheet) {
            NavigationStack {
                SettingsView()
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) { Button("Fermer") { showSettingsSheet = false } }
                    }
            }
        }
        .sheet(isPresented: $showBinder) { Kards3DBinderView() }
        .sheet(isPresented: $showTerminalWall) { KardsTerminalWallView() }
        .sheet(isPresented: $showGlobalSearch) { GlobalSearchView() }
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack(spacing: 0) {
            KardsWorkspaceSwitch()
            Spacer(minLength: KardsMetrics.s2)
            KardsIconButton(privacyManager.isBlurred ? "eye.slash" : "eye",
                            label: privacyManager.isBlurred ? "Afficher les montants" : "Masquer les montants") {
                KardsMotion.animate(KardsMotion.quick) { privacyManager.toggleBlur() }
            }
            KardsIconButton("magnifyingglass", label: "Rechercher") { container.showQuickCommand = true }
            KardsIconButton("gearshape", label: "Réglages") { showSettingsSheet = true }
        }
    }

    // MARK: - Greeting & hero card

    private var greeting: some View {
        let hour = Calendar.current.component(.hour, from: Date())
        return VStack(alignment: .leading, spacing: 2) {
            Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide)).uppercased())
                .font(.caption.weight(.semibold))
                .tracking(1.2)
                .foregroundStyle(k.textMuted)
            Text(hour >= 18 || hour < 5 ? "Bonsoir" : "Bonjour")
                .font(.largeTitle.weight(.heavy))
                .foregroundStyle(k.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func heroCard(scoped: [StockItem], snapshots: [PriceSnapshot], accent: Color) -> some View {
        let total = viewModel.portfolioValue(items: scoped)
        let cost = viewModel.portfolioCost(items: scoped)
        let profit = viewModel.unrealizedProfit(items: scoped)
        let fr = scoped.filter { $0.language == .fr }.reduce(0) { $0 + $1.totalMarketValue }
        let jp = scoped.filter { $0.language == .jp }.reduce(0) { $0 + $1.totalMarketValue }
        let frShare = total > 0 ? Int((fr / total * 100).rounded()) : 0
        let jpShare = total > 0 ? Int((jp / total * 100).rounded()) : 0
        let margin = cost > 0 ? profit / cost * 100 : 0
        let shape = RoundedRectangle(cornerRadius: KardsMetrics.rL + 4, style: .continuous)
        return VStack(alignment: .leading, spacing: KardsMetrics.s4) {
            ZStack(alignment: .topTrailing) {
                hero(scoped: scoped, snapshots: snapshots)
                HStack(spacing: KardsMetrics.s1) {
                    sharePill("FR \(frShare) %", tint: KardsTokens.accent(.pro))
                    sharePill("JP \(jpShare) %", tint: KardsTokens.accent(.perso))
                }
                .padding(.top, KardsMetrics.s2)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Répartition : français \(frShare) %, japonais \(jpShare) %")
            }
            chartBlock(snapshots: snapshots, accent: accent)
            if !privacyManager.isBlurred {
                HStack(spacing: KardsMetrics.s4) {
                    heroStat("Achat", formatCleanEUR(cost), color: k.text)
                    heroStat("Plus-value", formatSignedEUR(profit), color: profit >= 0 ? k.gain : k.loss)
                    heroStat("Marge", String(format: "%+.0f %%", margin), color: margin >= 0 ? k.gain : k.loss)
                }
            }
        }
        .padding(KardsMetrics.s5)
        .background(
            LinearGradient(colors: [accent.opacity(0.20), k.surface, k.surface],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: shape
        )
        .overlay(shape.strokeBorder(k.line, lineWidth: 1))
        .shadow(color: .black.opacity(k.isLight ? 0.08 : 0.4), radius: 24, y: 12)
    }

    private func sharePill(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.caption.weight(.bold))
            .monospacedDigit()
            .foregroundStyle(tint)
            .padding(.horizontal, KardsMetrics.s2)
            .padding(.vertical, KardsMetrics.s1)
            .background(tint.opacity(0.16), in: Capsule())
    }

    private func heroStat(_ label: String, _ value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(k.textFaint)
            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Hero

    private func hero(scoped: [StockItem], snapshots: [PriceSnapshot]) -> some View {
        let total = viewModel.portfolioValue(items: scoped)
        let profit = viewModel.unrealizedProfit(items: scoped)
        let percent = viewModel.unrealizedProfitPercent(items: scoped)
        let count = scoped.reduce(0) { $0 + $1.quantity }
        let scrubbed = scrubbedIndex.flatMap { $0 >= 0 && $0 < snapshots.count ? snapshots[$0] : nil }
        let label = scrubbed.map { $0.date.formatted(date: .abbreviated, time: .omitted) }
            ?? (container.activeWorkspace == .perso ? "Valeur de la collection" : "Valeur du stock")

        let deltaText: String = {
            if abs(percent) < 0.05 && abs(profit) > 0.01 {
                return formatSignedEUR(profit)
            }
            return "\(formatSignedEUR(profit)) · \(String(format: "%+.1f", percent).replacingOccurrences(of: ".", with: ","))\u{00A0}%"
        }()

        return KardsHeroNumber(
            label: label,
            value: privacyManager.isBlurred ? "••••\u{00A0}€" : formatCleanEUR(scrubbed?.valueEUR ?? total),
            caption: "\(count) article\(count > 1 ? "s" : "")"
        ) {
            if !privacyManager.isBlurred {
                KardsDelta(
                    text: deltaText,
                    direction: profit > 0 ? 1 : (profit < 0 ? -1 : 0)
                )
            }
        }
        .padding(.top, KardsMetrics.s2)
    }

    // MARK: - Chart

    private func chartBlock(snapshots: [PriceSnapshot], accent: Color) -> some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            interactiveScrubChart(snapshots: snapshots, accent: accent)
                .frame(height: 148)
                .accessibilityLabel("Courbe de la valeur du stock")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: KardsMetrics.s2) {
                    ForEach(ChartTimeframe.allCases) { timeframe in
                        KardsChip(timeframe.rawValue, isSelected: viewModel.selectedTimeframe == timeframe) {
                            KardsMotion.animate(KardsMotion.quick) {
                                viewModel.selectedTimeframe = timeframe
                                scrubbedIndex = nil
                                compareStart = nil
                                compareEnd = nil
                            }
                        }
                    }
                    KardsChip("Comparer", icon: "arrow.left.and.right", isSelected: compareMode) {
                        compareMode.toggle()
                        compareStart = nil
                        compareEnd = nil
                    }
                }
                .padding(.horizontal, KardsMetrics.s5)
            }
            .padding(.horizontal, -KardsMetrics.s5)
            if compareMode {
                Text(comparisonText(snapshots: snapshots))
                    .kardsText(.callout)
                    .foregroundStyle(k.text)
            }
        }
    }

    // MARK: - Flagship cards

    private func flagshipCarousel(_ flagships: [StockItem]) -> some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsSection("Pièces maîtresses") {
                KardsSectionLink(title: "Tout voir") {
                    KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .stocks }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: KardsMetrics.s3) {
                    ForEach(flagships) { item in
                        Button {
                            Haptics.selection()
                            selectedHolding = item
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                ZStack(alignment: .topTrailing) {
                                    KardsCardImage(urlString: item.imageURLString, localFilename: item.localImageFilename,
                                                   name: item.name, size: .medium)
                                        .frame(width: 146)
                                    Text(item.language.shortCode)
                                        .kardsFont(10, weight: .bold, design: .rounded)
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 3)
                                        .background(.ultraThinMaterial, in: Capsule())
                                        .padding(6)
                                }
                                Text(item.name)
                                    .kardsFont(13, weight: .semibold)
                                    .foregroundStyle(k.text)
                                    .lineLimit(1)
                                HStack {
                                    Text(privacyManager.isBlurred ? "•••" : formatCleanEUR(item.totalMarketValue))
                                        .font(.system(.callout, design: .rounded, weight: .bold).monospacedDigit())
                                        .foregroundStyle(k.text)
                                    Spacer(minLength: 4)
                                    if !privacyManager.isBlurred && item.unrealizedProfitTotal != 0 {
                                        let pos = item.unrealizedProfitTotal > 0
                                        Text(item.unrealizedProfitTotal.formattedSignedEUR())
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.75)
                                            .font(.system(.caption2, design: .rounded, weight: .semibold).monospacedDigit())
                                            .foregroundStyle(pos ? k.gain : k.loss)
                                    }
                                }
                            }
                            .frame(width: 146, alignment: .leading)
                            .kardsCard(padding: 10)
                        }
                        .buttonStyle(KardsPressStyle())
                        .accessibilityElement(children: .combine)
                        .accessibilityHint("Ouvre la fiche")
                    }
                }
                .padding(.horizontal, KardsMetrics.s5)
            }
            .padding(.horizontal, -KardsMetrics.s5)
        }
    }

    // MARK: - Today

    private func todayTiles(scoped: [StockItem]) -> some View {
        let toList = scoped.filter { $0.activeListedPlatforms.isEmpty }.count
        let toShip = parcels.filter { $0.status == .toPrepare }.count
        let risers = risingItemCount(in: scoped)
        let monthStart = Calendar.current.dateInterval(of: .month, for: Date())?.start ?? Date()
        let monthSales = sales.filter { $0.date >= monthStart && container.activeWorkspace.matches(isPersonal: $0.isPersonal) }
        let monthProfit = monthSales.reduce(0) { $0 + $1.netProfitBeforeTaxEUR }
        return VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsSection("À faire aujourd'hui")
            VStack(spacing: 0) {
                todayTile("À vendre", value: toList, detail: "hors ligne", icon: "tag.fill", tint: KardsTokens.vinted, alert: false) {
                    KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .vinted }
                }
                todayTile("À expédier", value: toShip, detail: "colis prêts", icon: "shippingbox.fill", tint: k.warn, alert: toShip > 0) {
                    KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .sales }
                }
                todayTile("Hausses", value: risers, detail: "dernier relevé", icon: "chart.line.uptrend.xyaxis", tint: k.gain, alert: false) {
                    showTerminalWall = true
                }
                todayTile("Vendu ce mois", value: monthSales.count,
                          detail: privacyManager.isBlurred ? "bénéfice masqué" : "\(formatSignedEUR(monthProfit)) net",
                          icon: "eurosign.circle.fill", tint: k.gain, alert: false) {
                    KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .sales }
                }
            }
            .background(k.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous).strokeBorder(k.line, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous))
        }
    }

    private func todayTile(_ title: String, value: Int, detail: String, icon: String, tint: Color, alert: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: KardsMetrics.s3) {
                Image(systemName: icon)
                    .kardsFont(15, weight: .semibold)
                    .foregroundStyle(alert ? k.warn : tint)
                    .frame(width: 36, height: 36)
                    .background((alert ? k.warn : tint).opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .kardsFont(15, weight: .semibold)
                        .foregroundStyle(k.text)
                        .lineLimit(1)
                    Text(detail)
                        .kardsFont(12, weight: .medium)
                        .foregroundStyle(k.textMuted)
                        .lineLimit(1)
                }
                Spacer(minLength: KardsMetrics.s2)
                Text(privacyManager.isBlurred ? "••" : "\(value)")
                    .kardsFont(17, weight: .bold)
                    .monospacedDigit()
                    .foregroundStyle(alert ? k.warn : k.text)
                Image(systemName: "chevron.right")
                    .kardsFont(12, weight: .semibold)
                    .foregroundStyle(k.textFaint)
            }
            .padding(.horizontal, KardsMetrics.s4)
            .frame(maxWidth: .infinity, minHeight: 64)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { Rectangle().fill(k.line).frame(height: 1).padding(.leading, 64) }
        }
        .buttonStyle(KardsPressStyle())
        .accessibilityElement(children: .combine)
    }

    // MARK: - Shortcuts

    private func shortcuts(accent: Color) -> some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsSection("Pôles rapides") {
                KardsSectionLink(title: "Tout ouvrir") { container.showUniversalPortal = true }
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: KardsMetrics.s3), GridItem(.flexible(), spacing: KardsMetrics.s3)], spacing: KardsMetrics.s3) {
                KardsActionSquare(title: "Suite Vinted", icon: "tag.fill", tint: KardsTokens.vinted) {
                    KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .vinted }
                }
                KardsActionSquare(title: "Studio 9:16", icon: "video.badge.waveform.fill", tint: KardsTokens.studio) {
                    KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .social }
                }
                KardsActionSquare(title: "Ajouter au stock", icon: "plus", tint: accent) { showQuickAdd = true }
                KardsActionSquare(title: "Vendre", icon: "eurosign", tint: k.gain) { showQuickSale = true }
                KardsActionSquare(title: "Mur de cotes", icon: "tablecells", tint: k.info) { showTerminalWall = true }
                KardsActionSquare(title: "Classeurs", icon: "book.pages", tint: k.warn) { showBinder = true }
            }
        }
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
                        .kardsText(.callout)
                        .foregroundStyle(k.textMuted)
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
                        .fill(k.lineStrong)
                        .frame(width: 1, height: geo.size.height)
                        .position(x: x, y: geo.size.height / 2)
                    Circle()
                        .fill(accent)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().strokeBorder(k.canvas, lineWidth: 2))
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
                        KardsMotion.animate(KardsMotion.snappy) { scrubbedIndex = nil }
                    }
            )
        }
    }

    /// Items whose latest quote is above the one recorded before it.
    private func risingItemCount(in scoped: [StockItem]) -> Int {
        let ids = Set(scoped.map(\.id))
        var lastTwo: [UUID: (previous: Double?, latest: Double)] = [:]
        for snapshot in snapshots where !snapshot.isGlobalPortfolio {
            guard let id = snapshot.item?.id, ids.contains(id) else { continue }
            lastTwo[id] = (lastTwo[id]?.latest, snapshot.valueEUR)
        }
        return lastTwo.values.filter { pair in
            guard let previous = pair.previous else { return false }
            return pair.latest > previous
        }.count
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
