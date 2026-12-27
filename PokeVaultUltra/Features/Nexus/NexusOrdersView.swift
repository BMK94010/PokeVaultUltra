import SwiftUI
import SwiftData

/// Ordres: listings, sales, parcels and taxes read as one order book.
struct NexusOrdersView: View {
    @Environment(AppContainer.self) private var container
    @Query(sort: \StockItem.updatedAt, order: .reverse) private var items: [StockItem]
    @Query(sort: \Parcel.createdAt, order: .reverse) private var parcels: [Parcel]
    @Query(sort: \SaleRecord.date, order: .reverse) private var sales: [SaleRecord]
    @AppStorage(KardsFiscalSettings.proEnabledKey) private var proFiscal = true
    @AppStorage(KardsFiscalSettings.persoEnabledKey) private var persoFiscal = false
    @State private var section: NexusOrdersSection = .listings

    private var privacy: PrivacyManager { container.privacyManager }

    private var sections: [NexusOrdersSection] {
        KardsFiscalSettings.isEnabled(container.activeWorkspace) ? NexusOrdersSection.allCases : [.listings, .sales]
    }

    var body: some View {
        let ws = container.activeWorkspace
        let listed = items.filter { $0.quantity > 0 && ws.matches(isPersonal: $0.isPersonal) && ($0.isListedOnVinted || $0.isListedOnCardmarket) }
        let month = sales.filter { ws.matches(isPersonal: $0.isPersonal) && Calendar.current.isDate($0.date, equalTo: Date(), toGranularity: .month) }
        let inTransit = parcels.filter { $0.status != .delivered }.count
        let hidden = items.filter { $0.quantity > 0 && !ws.matches(isPersonal: $0.isPersonal) && ($0.isListedOnVinted || $0.isListedOnCardmarket) }.count
            + sales.filter { !ws.matches(isPersonal: $0.isPersonal) }.count
        VStack(spacing: KardsMetrics.s3) {
            VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                HStack(alignment: .center, spacing: KardsMetrics.s3) {
                    Text("Ordres").kardsText(.display).foregroundStyle(KardsTokens.text)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    KardsWorkspaceSwitch()
                    KardsSearchButton()
                }
                if section == .sales {
                    NexusParcelPipeline(parcels: parcels)
                } else {
                    HStack(spacing: KardsMetrics.s2) {
                        stat("Annonces", "\(listed.count)", listed.reduce(0) { $0 + $1.totalMarketValue }.formattedEUR(), KardsTokens.vinted)
                        stat("Ce mois", "\(month.count)", month.reduce(0) { $0 + $1.grossAmountEUR }.formattedEUR(), KardsTokens.gain)
                        stat("Colis", "\(inTransit)", "en cours", KardsTokens.warning)
                    }
                }
                KardsSegmented(items: sections, selection: $section) { $0.label }
                if hidden > 0 {
                    Button {
                        Haptics.selection()
                        KardsMotion.animate(KardsMotion.quick) { container.activeWorkspace = .all }
                    } label: {
                        HStack(spacing: KardsMetrics.s2) {
                            Image(systemName: "eye.slash").accessibilityHidden(true)
                            Text("\(hidden) élément\(hidden > 1 ? "s" : "") masqué\(hidden > 1 ? "s" : "") par l'espace \(ws.shortLabel)")
                                .lineLimit(2)
                            Spacer(minLength: 0)
                            Text("Tout afficher").fontWeight(.semibold).foregroundStyle(KardsTokens.accent(ws))
                        }
                        .kardsText(.caption)
                        .foregroundStyle(KardsTokens.textSecondary)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(hidden) éléments masqués par l'espace \(ws.shortLabel). Tout afficher")
                }
            }
            .padding(.horizontal, KardsMetrics.s5)
            .padding(.top, KardsMetrics.s2)
            Group {
                switch section {
                case .listings: VintedHubView()
                case .sales: SalesHubView(showsOverview: false)
                case .fiscal: FiscalDashboardView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .environment(\.kardsHostShowsWorkspace, true)
        }
        .background(KardsAmbientBackground(tint: nil))
        .onAppear { section = container.selectedTab == .sales ? .sales : section }
        .onChange(of: container.selectedTab) { _, tab in if tab == .sales { section = .sales } }
        .onChange(of: proFiscal) { _, _ in fallBackIfHidden() }
        .onChange(of: persoFiscal) { _, _ in fallBackIfHidden() }
        .onChange(of: container.activeWorkspace) { _, _ in fallBackIfHidden() }
    }

    private func fallBackIfHidden() {
        if !sections.contains(section) { section = .listings }
    }

    private func stat(_ label: String, _ value: String, _ detail: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).kardsText(.micro).foregroundStyle(tint)
            Text(value).kardsText(.amountM).foregroundStyle(KardsTokens.text)
            Text(detail).kardsText(.caption).foregroundStyle(KardsTokens.textSecondary).lineLimit(1)
                .blur(radius: privacy.isBlurred ? 6 : 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kardsCard(padding: KardsMetrics.s3)
        .accessibilityElement(children: .combine)
    }
}

enum NexusOrdersSection: String, CaseIterable, Identifiable {
    case listings, sales, fiscal
    var id: String { rawValue }
    var label: String {
        switch self {
        case .listings: return "Annonces"
        case .sales: return "Ventes & colis"
        case .fiscal: return "Fiscalité"
        }
    }
}
