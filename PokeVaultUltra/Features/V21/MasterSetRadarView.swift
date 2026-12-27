import SwiftData
import SwiftUI

/// Ajout #3 — set completion (FR / JP), wishlist budget and duplicates to resell. One copy always stays in the collection.
struct MasterSetRadarView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<StockItem> { $0.quantity > 0 }) private var items: [StockItem]
    @Query(sort: \WishlistItem.priority) private var wishlist: [WishlistItem]
    @State private var catalogSets: [KardsCatalogSet] = []
    @State private var queuedIDs: Set<UUID> = []
    @State private var errorMessage: String?
    @State private var rows: [MasterSetProgressRow] = []
    @State private var duplicates: [DuplicateCandidate] = []
    @State private var duplicatesValue: Double = 0
    @State private var hasComputed = false
    @State private var refreshToken = 0

    private struct ComputeKey: Equatable {
        let itemCount: Int
        let catalogSetCount: Int
        let refreshToken: Int
    }

    var body: some View {
        let wishlistBudget = wishlist.reduce(0) { $0 + $1.targetPriceEUR }
        KardsScreen("Master Sets & doublons") {
            HStack(spacing: KardsMetrics.s3) {
                KardsStatTile(label: "Doublons vendables", value: euro(duplicatesValue), tint: KardsTokens.gain, icon: "square.on.square")
                KardsStatTile(label: "Budget wishlist", value: euro(wishlistBudget), tint: KardsTokens.warning, icon: "star.fill")
            }
            if wishlistBudget > 0 {
                Text("Tes doublons couvrent \(min(100, Int(duplicatesValue / wishlistBudget * 100))) % de ta wishlist.")
                    .kardsText(.callout)
                    .foregroundStyle(KardsTokens.textSecondary)
            }
            if let errorMessage {
                Text(errorMessage).kardsText(.callout).foregroundStyle(KardsTokens.loss)
            }

            KardsSection("Progression par série", subtitle: "Cartes distinctes possédées, FR et JP")
            if hasComputed && rows.isEmpty {
                Text("Ajoute des cartes au stock pour suivre tes séries.")
                    .kardsText(.callout)
                    .foregroundStyle(KardsTokens.textSecondary)
            }
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                    HStack {
                        Text(row.setName).kardsText(.bodyStrong).foregroundStyle(KardsTokens.text).lineLimit(1)
                        Spacer()
                        Text(row.language.shortCode).kardsText(.caption).foregroundStyle(KardsTokens.textSecondary)
                    }
                    if let total = row.totalInSet {
                        KardsProgress(value: row.progress, tint: KardsTokens.gain)
                        Text("\(row.ownedDistinct) / \(total) · \(row.missing ?? 0) manquante(s)")
                            .kardsText(.caption)
                            .foregroundStyle(KardsTokens.textSecondary)
                    } else {
                        Text("\(row.ownedDistinct) carte(s) distincte(s)")
                            .kardsText(.caption)
                            .foregroundStyle(KardsTokens.textSecondary)
                    }
                }
                .kardsCard(padding: KardsMetrics.s3)
                .accessibilityElement(children: .combine)
            }

            KardsSection("Radar doublons", subtitle: "1 exemplaire reste toujours dans ta collection")
            if hasComputed && duplicates.isEmpty {
                Text("Aucun doublon de plus de 1 €.")
                    .kardsText(.callout)
                    .foregroundStyle(KardsTokens.textSecondary)
            }
            ForEach(duplicates) { duplicate in
                duplicateRow(duplicate)
            }
        }
        .task {
            catalogSets = await KardsCatalogEngine.shared.sets(language: .fr) + KardsCatalogEngine.shared.sets(language: .jp)
        }
        .task(id: ComputeKey(itemCount: items.count, catalogSetCount: catalogSets.count, refreshToken: refreshToken)) {
            recompute()
        }
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave).receive(on: RunLoop.main)) { _ in
            refreshToken += 1
        }
    }

    @MainActor
    private func recompute() {
        rows = MasterSetEngine.progress(items: items, catalogSets: catalogSets)
        duplicates = MasterSetEngine.duplicates(items: items)
        duplicatesValue = duplicates.reduce(0) { $0 + $1.sellableValueEUR }
        hasComputed = true
    }

    private func duplicateRow(_ duplicate: DuplicateCandidate) -> some View {
        let queued = queuedIDs.contains(duplicate.id) || duplicate.item.vintedStatus != nil
        return HStack(spacing: KardsMetrics.s3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(duplicate.item.name).kardsText(.bodyStrong).foregroundStyle(KardsTokens.text).lineLimit(1)
                Text("\(duplicate.sellableQuantity) à vendre · \(euro(duplicate.sellableValueEUR))")
                    .kardsText(.caption)
                    .foregroundStyle(KardsTokens.textSecondary)
            }
            Spacer()
            Button {
                queueForVinted(duplicate.item)
            } label: {
                Label(queued ? "Dans Vinted" : "Vinted", systemImage: queued ? "checkmark" : "plus")
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .tint(KardsTokens.accent())
            .disabled(queued)
            .accessibilityLabel(Text(queued ? "Déjà dans la file Vinted" : "Ajouter \(duplicate.item.name) à la file Vinted"))
        }
        .kardsCard(padding: KardsMetrics.s3)
    }

    private func queueForVinted(_ item: StockItem) {
        item.vintedExcludedFromQueue = false
        item.vintedStatus = .draft
        item.updatedAt = Date()
        do {
            try modelContext.save()
            queuedIDs.insert(item.id)
            errorMessage = nil
            Haptics.success()
            KardsAnnouncer.announce("\(item.name) ajoutée à la file À publier")
        } catch {
            errorMessage = "Enregistrement impossible : \(error.localizedDescription)"
        }
    }

    private func euro(_ value: Double) -> String {
        value.formatted(.currency(code: "EUR"))
    }
}
