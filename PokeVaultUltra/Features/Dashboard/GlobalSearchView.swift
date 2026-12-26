import SwiftData
import SwiftUI

/// One search box for cards, sales and clients (from Accueil).
struct GlobalSearchView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \StockItem.name) private var items: [StockItem]
    @Query(sort: \SaleRecord.date, order: .reverse) private var sales: [SaleRecord]
    @Query(sort: \ClientContact.name) private var clients: [ClientContact]
    @State private var query = ""
    @State private var selectedItem: StockItem?

    private var q: String { query.normalizedForSearch }

    var body: some View {
        NavigationStack {
            List {
                if q.count >= 2 {
                    let cardHits = items.filter {
                        $0.name.normalizedForSearch.contains(q) || $0.setName.normalizedForSearch.contains(q)
                            || ($0.cardNumber ?? "").normalizedForSearch.contains(q) || $0.storageLocation.normalizedForSearch.contains(q)
                    }.prefix(30)
                    let saleHits = sales.filter {
                        $0.itemName.normalizedForSearch.contains(q) || $0.buyerName.normalizedForSearch.contains(q)
                            || $0.receiptNumber.normalizedForSearch.contains(q)
                    }.prefix(30)
                    let clientHits = clients.filter {
                        $0.name.normalizedForSearch.contains(q) || $0.handle.normalizedForSearch.contains(q)
                    }.prefix(30)

                    if !cardHits.isEmpty {
                        Section("Cartes (\(cardHits.count))") {
                            ForEach(Array(cardHits)) { item in
                                Button { selectedItem = item } label: {
                                    row(item.name, "\(item.setName) · \(item.cardNumber ?? "") · \(item.storageLocation)",
                                        item.effectiveValuationUnit)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Ouvrir \(item.name)")
                            }
                        }
                    }
                    if !saleHits.isEmpty {
                        Section("Ventes (\(saleHits.count))") {
                            ForEach(Array(saleHits)) { sale in
                                row(sale.itemName, "\(sale.buyerName) · \(sale.date.formatted(date: .abbreviated, time: .omitted))",
                                    sale.grossAmountEUR)
                            }
                        }
                    }
                    if !clientHits.isEmpty {
                        Section("Clients (\(clientHits.count))") {
                            ForEach(Array(clientHits)) { client in
                                row(client.name, "\(client.handle) · \(client.orderCount) commande(s)", client.totalSpentEUR)
                            }
                        }
                    }
                    if cardHits.isEmpty && saleHits.isEmpty && clientHits.isEmpty {
                        Text("Aucun résultat pour « \(query) »")
                            .foregroundStyle(KardsTokens.textSecondary)
                    }
                } else {
                    Text("Tape au moins 2 lettres : nom, numéro, série, emplacement, acheteur…")
                        .foregroundStyle(KardsTokens.textSecondary)
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Rechercher partout")
            .autocorrectionDisabled()
            .kardsListStyle()
            .navigationTitle("Recherche")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $selectedItem) { ItemDetailView(item: $0) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
        }
    }

    private func row(_ title: String, _ subtitle: String, _ amount: Double) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(subtitle).font(.caption).foregroundStyle(KardsTokens.textSecondary).lineLimit(1)
            }
            Spacer()
            Text(amount.formatted(.currency(code: "EUR")))
                .font(.subheadline.monospacedDigit())
                .lineLimit(1)
                .fixedSize()
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}
