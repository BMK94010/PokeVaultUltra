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
    @State private var extra: NexusOrdersExtra?

    private var privacy: PrivacyManager { container.privacyManager }

    private var sections: [NexusOrdersSection] {
        NexusOrdersSection.allCases
    }

    var body: some View {
        content
            .onChange(of: container.pendingShortcut, initial: true) { _, shortcut in
                guard shortcut == "colis" else { return }
                section = .parcels
                container.pendingShortcut = nil
            }
    }

    @ViewBuilder private var content: some View {
        let ws = container.activeWorkspace
        let listed = items.filter { $0.quantity > 0 && ws.matches(isPersonal: $0.isPersonal) && ($0.isListedOnVinted || $0.isListedOnCardmarket) }
        let month = sales.filter { ws.matches(isPersonal: $0.isPersonal) && Calendar.current.isDate($0.date, equalTo: Date(), toGranularity: .month) }
        let inTransit = parcels.filter { $0.status != .delivered }.count
        let hidden = items.filter { $0.quantity > 0 && !ws.matches(isPersonal: $0.isPersonal) && ($0.isListedOnVinted || $0.isListedOnCardmarket) }.count
            + sales.filter { !ws.matches(isPersonal: $0.isPersonal) }.count
        VStack(spacing: KardsMetrics.s3) {
            VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                HStack(alignment: .center, spacing: KardsMetrics.s3) {
                    Text("Vendre").kardsText(.display).foregroundStyle(KardsTokens.text)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    KardsSearchButton()
                    Menu {
                        ForEach(NexusOrdersExtra.allCases.filter { $0 != .fiscal || KardsFiscalSettings.isEnabled(ws) }) { item in
                            Button { extra = item } label: { Label(item.label, systemImage: item.icon) }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(KardsTokens.text)
                            .frame(width: 44, height: 44)
                            .background(KardsTokens.surfaceRaised, in: Circle())
                    }
                    .accessibilityLabel("Achats, fournitures, fiscalité, impression")
                }
                KardsWorkspaceSwitch()
                if section == .parcels {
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
                case .sales: SalesHubView(showsOverview: false, section: 0)
                case .parcels: SalesHubView(showsOverview: false, section: 1)
                case .clients: SalesHubView(showsOverview: false, section: 5)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .environment(\.kardsHostShowsWorkspace, true)
        }
        .background(KardsAmbientBackground(tint: nil))
        .sheet(item: $extra) { item in
            switch item {
            case .purchases: NexusOrdersExtraSheet(title: item.label) { PurchasesListView() }
            case .supplies: NexusOrdersExtraSheet(title: item.label) { SuppliesListView() }
            case .fiscal: KardsFeatureScreen(destination: .fiscal)
            case .printing: KardsFeatureScreen(destination: .thermalCropper)
            }
        }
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
    case listings, sales, parcels, clients
    var id: String { rawValue }
    var label: String {
        switch self {
        case .listings: return "Annonces"
        case .sales: return "Ventes"
        case .parcels: return "Colis"
        case .clients: return "Clients"
        }
    }
}

/// What Vendre keeps one tap away without giving it a tab.
enum NexusOrdersExtra: String, CaseIterable, Identifiable {
    case printing, purchases, supplies, fiscal
    var id: String { rawValue }

    var label: String {
        switch self {
        case .printing: return "Bordereaux et impression"
        case .purchases: return "Achats"
        case .supplies: return "Fournitures"
        case .fiscal: return "Fiscalité"
        }
    }

    var icon: String {
        switch self {
        case .printing: return "printer.fill"
        case .purchases: return "cart.fill"
        case .supplies: return "tray.full.fill"
        case .fiscal: return "building.columns.fill"
        }
    }
}

struct NexusOrdersExtraSheet<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            content()
                .background(KardsBackdrop())
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
                }
        }
    }
}
