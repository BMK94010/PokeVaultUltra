import SwiftData
import SwiftUI

/// The only search of the app: actions, tools, cards, parcels, sales, clients and settings.
struct KardsSearchView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(AppContainer.self) var container
    @Environment(\.kards) var k
    @Query(sort: \StockItem.name) var items: [StockItem]
    @Query(sort: \Parcel.createdAt, order: .reverse) var parcels: [Parcel]
    @Query(sort: \SaleRecord.date, order: .reverse) var sales: [SaleRecord]
    @Query(sort: \ClientContact.name) var clients: [ClientContact]

    @State var query = ""
    @State var activeTool: KardsPortalDestination?
    @State var settingsFocus: KardsSettingsSection?
    @State var selectedItem: StockItem?
    @State private var itemIndex = KardsLiveSearchIndex<StockItem>()
    @State private var parcelIndex = KardsLiveSearchIndex<Parcel>()
    @State private var saleIndex = KardsLiveSearchIndex<SaleRecord>()
    @State private var clientIndex = KardsLiveSearchIndex<ClientContact>()
    @State private var itemRevision = KardsSearchRevision()
    @State private var parcelRevision = KardsSearchRevision()
    @State private var saleRevision = KardsSearchRevision()
    @State private var clientRevision = KardsSearchRevision()
    @AppStorage("pv.search.recent.v1") var recentSearchesRaw = ""
    @FocusState private var searchFocused: Bool

    static let maxPerGroup = 8

    var body: some View {
        NavigationStack {
            KardsScreen("Recherche", spacing: KardsMetrics.s5) {
                KardsSearchField(placeholder: "Carte, outil, colis, client, réglage…", text: $query)
                    .focused($searchFocused)

                if query.normalizedForSearch.isEmpty {
                    startContent
                } else {
                    resultsContent
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .navigationDestination(item: $selectedItem) { ItemDetailView(item: $0) }
            .sheet(item: $activeTool) { KardsFeatureScreen(destination: $0) }
            .sheet(item: $settingsFocus) { section in
                NavigationStack {
                    SettingsView(focus: section)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) { Button("Fermer") { settingsFocus = nil } }
                        }
                }
            }
            .task { searchFocused = true }
            .task(id: KardsLiveSearchIndexKey(models: items, revision: itemRevision.value)) {
                itemIndex = KardsLiveSearchIndex(items, fields: {
                    [$0.name, $0.setName, $0.cardNumber, $0.storageLocation]
                }, revision: itemRevision)
            }
            .task(id: KardsLiveSearchIndexKey(models: parcels, revision: parcelRevision.value)) {
                parcelIndex = KardsLiveSearchIndex(parcels, fields: {
                    [$0.trackingNumber, $0.recipientName, $0.carrier, $0.saleSummary]
                }, revision: parcelRevision)
            }
            .task(id: KardsLiveSearchIndexKey(models: sales, revision: saleRevision.value)) {
                saleIndex = KardsLiveSearchIndex(sales, fields: {
                    [$0.itemName, $0.buyerName, $0.receiptNumber]
                }, revision: saleRevision)
            }
            .task(id: KardsLiveSearchIndexKey(models: clients, revision: clientRevision.value)) {
                clientIndex = KardsLiveSearchIndex(clients, fields: { [$0.name, $0.handle] }, revision: clientRevision)
            }
        }
    }

    // MARK: - Results

    @ViewBuilder
    private var resultsContent: some View {
        let actions = Array(KardsFeatureCatalog.searchActions(query).prefix(4))
        let tools = Array(KardsFeatureCatalog.search(query).prefix(Self.maxPerGroup))
        let settings = Array(KardsFeatureCatalog.searchSettings(query).prefix(4))
        let cardHits = itemIndex.hits(query, limit: Self.maxPerGroup)
        let parcelHits = parcelIndex.hits(query, limit: Self.maxPerGroup)
        let saleHits = saleIndex.hits(query, limit: Self.maxPerGroup)
        let clientHits = clientIndex.hits(query, limit: Self.maxPerGroup)

        if actions.isEmpty && tools.isEmpty && settings.isEmpty && cardHits.isEmpty
            && parcelHits.isEmpty && saleHits.isEmpty && clientHits.isEmpty {
            KardsEmptyState(
                title: "Aucun résultat pour « \(query) »",
                message: "Essaie un autre mot : bordereau, colis, prix, sauvegarde.",
                actionTitle: "Voir tous les outils",
                action: { openAllTools() }
            )
        }
        group("Actions", actions) { action in
            row(action.title, action.subtitle, icon: action.icon) { run(action) }
        }
        group("Outils", tools) { tool in
            row(tool.title, tool.subtitle, icon: tool.icon) { open(tool.destination) }
        }
        group("Cartes", cardHits) { item in
            row(item.name, cardSubtitle(item), icon: "rectangle.portrait.fill", amount: item.effectiveValuationUnit) {
                remember(); selectedItem = item
            }
        }
        group("Colis", parcelHits) { parcel in
            row(parcel.recipientName.isEmpty ? "Colis sans nom" : parcel.recipientName,
                "\(parcel.status.label) · \(parcel.trackingNumber.isEmpty ? "Sans suivi" : parcel.trackingNumber)",
                icon: "shippingbox.fill") { open(.parcels) }
        }
        group("Ventes", saleHits) { sale in
            row(sale.itemName, "\(sale.buyerName) · \(sale.date.formatted(date: .abbreviated, time: .omitted))",
                icon: "eurosign.circle.fill", amount: sale.grossAmountEUR) { open(.salesTab) }
        }
        group("Clients", clientHits) { client in
            row(client.name, "\(client.handle) · \(client.orderCount) commande(s)",
                icon: "person.fill", amount: client.totalSpentEUR) { open(.clients) }
        }
        group("Réglages", settings) { section in
            row(section.title, section.subtitle, icon: section.icon) { remember(); settingsFocus = section }
        }
    }

    private func cardSubtitle(_ item: StockItem) -> String {
        [item.setName, item.cardNumber ?? "", item.storageLocation].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    @ViewBuilder
    func group<T: Identifiable, Row: View>(_ title: String, _ entries: [T],
                                           @ViewBuilder row: @escaping (T) -> Row) -> some View {
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                KardsSection(title, subtitle: entries.count == 1 ? "1 résultat" : "\(entries.count) résultats")
                VStack(spacing: 0) {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                        row(entry)
                        if index < entries.count - 1 {
                            Rectangle().fill(k.line).frame(height: 1).padding(.leading, 52)
                        }
                    }
                }
                .kardsCard(padding: KardsMetrics.s3)
            }
        }
    }

    func row(_ title: String, _ subtitle: String, icon: String, amount: Double? = nil,
             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            KardsRow(title, subtitle: subtitle, showsChevron: true) {
                KardsIconBadge(icon: icon, tint: KardsTokens.accent())
            } trailing: {
                if let amount {
                    Text(amount.formattedEUR())
                        .kardsText(.callout)
                        .foregroundStyle(k.textMuted)
                        .lineLimit(1)
                        .fixedSize()
                        .currencyStyle()
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(KardsPressStyle(scale: 0.99))
        .accessibilityHint("Ouvre \(title)")
    }
}
