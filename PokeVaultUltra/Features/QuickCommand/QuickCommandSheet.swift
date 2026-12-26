import SwiftUI
import SwiftData

struct QuickCommandSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppContainer.self) private var container
    @Query private var items: [StockItem]
    @Query private var parcels: [Parcel]
    @Query private var clients: [ClientContact]

    @State private var query = ""

    private var matchingItems: [StockItem] {
        let q = query.normalizedForSearch
        guard !q.isEmpty else { return Array(items.prefix(5)) }
        return items.filter {
            $0.name.normalizedForSearch.contains(q)
                || $0.setName.normalizedForSearch.contains(q)
                || $0.storageLocation.normalizedForSearch.contains(q)
                || ($0.cardNumber?.normalizedForSearch.contains(q) ?? false)
        }.prefix(8).map { $0 }
    }

    private var matchingParcels: [Parcel] {
        let q = query.normalizedForSearch
        guard !q.isEmpty else { return [] }
        return parcels.filter {
            $0.trackingNumber.normalizedForSearch.contains(q)
                || $0.recipientName.normalizedForSearch.contains(q)
        }.prefix(5).map { $0 }
    }

    private var matchingClients: [ClientContact] {
        let q = query.normalizedForSearch
        guard !q.isEmpty else { return [] }
        return clients.filter {
            $0.name.normalizedForSearch.contains(q)
                || $0.handle.normalizedForSearch.contains(q)
        }.prefix(5).map { $0 }
    }

    var body: some View {
        NavigationStack {
            List {
                Group {
                Section("Actions rapides") {
                    Button {
                        container.selectedTab = .scanner
                        dismiss()
                    } label: {
                        Label("Ouvrir le Scanner Vision", systemImage: "camera.viewfinder")
                    }

                    Button {
                        container.privacyManager.toggleBlur()
                        dismiss()
                    } label: {
                        Label(
                            container.privacyManager.isBlurred ? "Désactiver le Mode Discrétion" : "Activer le Mode Discrétion",
                            systemImage: container.privacyManager.isBlurred ? "eye" : "eye.slash"
                        )
                    }

                    Button {
                        container.selectedTab = .sales
                        dismiss()
                    } label: {
                        Label("Ouvrir Ventes & Colis", systemImage: "shippingbox.fill")
                    }
                }

                if !matchingItems.isEmpty {
                    Section("Stocks (\(matchingItems.count))") {
                        ForEach(matchingItems) { item in
                            Button {
                                container.deepLinkedItemId = item.id
                                container.selectedTab = .stocks
                                dismiss()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name)
                                            .font(KardsFont.cardTitle)
                                            .foregroundStyle(KardsTokens.text)
                                        Text("\(item.setName) • \(item.storageLocation.isEmpty ? item.stockBucket.shortLabel : item.storageLocation)")
                                            .font(KardsFont.caption)
                                            .foregroundStyle(KardsTokens.textSecondary)
                                    }
                                    Spacer()
                                    Text(item.effectiveValuationUnit.formattedEUR())
                                        .font(KardsFont.caption)
                                        .foregroundStyle(KardsTokens.accent())
                                        .currencyStyle()
                                }
                            }
                        }
                    }
                }

                if !matchingParcels.isEmpty {
                    Section("Colis") {
                        ForEach(matchingParcels) { parcel in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(parcel.trackingNumber.isEmpty ? "Sans suivi" : parcel.trackingNumber)
                                        .font(KardsFont.cardTitle)
                                    Text("\(parcel.carrier) • \(parcel.recipientName)")
                                        .font(KardsFont.caption)
                                        .foregroundStyle(KardsTokens.textSecondary)
                                }
                                Spacer()
                                StatusBadge(text: parcel.status.label, color: parcel.status.color)
                            }
                        }
                    }
                }

                if !matchingClients.isEmpty {
                    Section("Clients") {
                        ForEach(matchingClients) { client in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(client.name).font(KardsFont.cardTitle)
                                    Text(client.handle).font(KardsFont.caption).foregroundStyle(KardsTokens.textSecondary)
                                }
                                Spacer()
                                Text(client.totalSpentEUR.formattedEUR())
                                    .font(KardsFont.caption)
                                    .currencyStyle()
                            }
                        }
                    }
                }
            }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Carte, set, B1-T12, colis, client…")
            .autocorrectionDisabled()
            .navigationTitle("Commande rapide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}
