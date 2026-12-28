import SwiftData
import SwiftUI

struct VintedDraftRecoverySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppContainer.self) private var container
    @Query(sort: \StockItem.updatedAt, order: .reverse) private var items: [StockItem]
    @State private var query = ""
    @State private var selected: StockItem?
    @State private var error: String?
    var queue = VintedPublicationQueue.shared
    let onRecovered: () -> Void

    var body: some View {
        let scope = container.activeWorkspace
        let key = query.normalizedForSearch
        let candidates = items.filter {
            VintedPublicationQueue.canRecover($0, in: scope) &&
                (key.isEmpty || VintedHubCache.searchKey(for: $0).contains(key) ||
                    $0.resolvedSKU.normalizedForSearch.contains(key))
        }
        let pending = candidates.filter { queue.unconfirmed.contains($0.id) }
        NavigationStack {
            List {
                Section {
                    KardsSearchField(placeholder: "Nom, série, n° ou réf.", text: $query)
                        .accessibilityLabel("Rechercher une fiche dans le stock")
                } footer: {
                    Text("Vérifie d’abord tes brouillons sur Vinted. Choisis ici la fiche correspondante pour l’ajouter au dressing KARDS sans publier l’annonce.")
                }
                if let error { Text(error).foregroundStyle(KardsTokens.loss) }
                if !pending.isEmpty {
                    Section("À vérifier · \(pending.count)") { rows(pending) }
                }
                let others = candidates.filter { !queue.unconfirmed.contains($0.id) }
                if !others.isEmpty {
                    Section("Autres fiches hors ligne · \(scope.shortLabel)") { rows(others) }
                } else if pending.isEmpty {
                    Text("Aucune fiche hors ligne dans cette sélection.")
                }
            }
            .kardsListStyle()
            .navigationTitle("Brouillons Vinted")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }.frame(minHeight: KardsMetrics.touch)
                        .accessibilityLabel("Fermer les brouillons Vinted")
                }
            }
            .alert(item: $selected) { card in
                Alert(title: Text("Brouillon vérifié sur Vinted ?"),
                      message: Text("\(card.name) · \(card.resolvedSKU)\nLa fiche passera « En ligne » dans KARDS uniquement."),
                      primaryButton: .default(Text("Confirmer")) { recover(card, scope: scope) },
                      secondaryButton: .cancel(Text("Annuler")))
            }
        }
    }

    private func rows(_ cards: [StockItem]) -> some View {
        ForEach(cards) { card in
            Button { selected = card } label: {
                HStack(spacing: KardsMetrics.s3) {
                    KardsCardImage(urlString: card.imageURLString,
                                   localFilename: VaultPhotoGalleryStore.shared.primaryPhoto(for: card),
                                   name: card.name, size: .thumb)
                        .frame(width: KardsMetrics.minTapTarget)
                    VStack(alignment: .leading, spacing: KardsMetrics.s1) {
                        Text(card.name).kardsText(.bodyStrong)
                        Text("\(card.setName) · \(card.resolvedSKU)").kardsText(.caption)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").accessibilityHidden(true)
                }
                .frame(minHeight: KardsMetrics.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Vérifier le brouillon de \(card.name), \(card.setName), \(card.resolvedSKU)")
        }
    }

    private func recover(_ card: StockItem, scope: WorkspaceScope) {
        guard scope == container.activeWorkspace, card.modelContext === context,
              VintedPublicationQueue.canRecover(card, in: scope),
              queue.markOnline(card, link: nil, scope: scope, context: context) else {
            error = "Fiche non mise à jour. Vérifie le stock et l’espace actif."
            return
        }
        onRecovered()
        dismiss()
        container.showKardsToast("\(card.name) ajouté au dressing KARDS.")
    }
}
