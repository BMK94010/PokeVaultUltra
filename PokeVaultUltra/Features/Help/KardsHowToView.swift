import SwiftUI

/// One how-to: a goal, its steps in order, and the button that starts it.
struct KardsHowTo: Identifiable, Equatable {
    let title: String
    let icon: String
    let steps: [String]
    let actionTitle: String
    let link: String

    var id: String { title }

    static let all: [KardsHowTo] = [
        .init(title: "Ajouter une carte au stock", icon: "camera.viewfinder",
              steps: ["Ouvre Scan et vise la carte.", "Touche le bouton central : la carte est reconnue et cotée.",
                      "Valide : elle est dans le Stock."],
              actionTitle: "Ouvrir le Scan", link: "pokevault://scanner"),
        .init(title: "Prendre les photos pour Vinted", icon: "camera.fill",
              steps: ["Photographie le devant, puis le dos.", "Choisis la carte dans la liste.",
                      "Les deux photos sont rangées sur sa fiche, à la verticale et allégées."],
              actionTitle: "Ouvrir le Studio photo", link: "pokevault://photos"),
        .init(title: "Mettre une carte en vente", icon: "tag.fill",
              steps: ["Dans Stock, touche la carte, puis Plus > Générer l'annonce.",
                      "Choisis le prix conseillé : la marge nette est affichée.",
                      "L'annonce est copiée : colle-la dans Vinted.",
                      "Pour plusieurs cartes : sélection multiple dans Stock, puis Annonces."],
              actionTitle: "Voir les annonces", link: "pokevault://vinted"),
        .init(title: "Enregistrer une vente et expédier", icon: "shippingbox.fill",
              steps: ["Dans Vendre > Ventes, touche Ajouter une vente.", "Le colis est créé avec la vente.",
                      "Dans Colis, touche Imprimer les bordereaux du jour.",
                      "Marque le colis emballé, puis expédié."],
              actionTitle: "Ouvrir les colis", link: "pokevault://colis"),
        .init(title: "Faire une vidéo TikTok ou YouTube Shorts", icon: "video.fill",
              steps: ["Sur la fiche d'une carte : Plus > Faire une vidéo. La légende est copiée.",
                      "Filme en vertical, puis monte et planifie dans Vidéos."],
              actionTitle: "Filmer", link: "pokevault://videos")
    ]
}

struct KardsHowToView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            KardsScreen(spacing: KardsMetrics.s4) {
                ForEach(KardsHowTo.all) { guide in
                    VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                        Label(guide.title, systemImage: guide.icon)
                            .kardsText(.bodyStrong)
                            .foregroundStyle(KardsTokens.text)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(Array(guide.steps.enumerated()), id: \.offset) { index, step in
                            HStack(alignment: .firstTextBaseline, spacing: KardsMetrics.s2) {
                                Text("\(index + 1).")
                                    .kardsText(.callout)
                                    .foregroundStyle(KardsTokens.textSecondary)
                                Text(step)
                                    .kardsText(.callout)
                                    .foregroundStyle(KardsTokens.text)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel("Étape \(index + 1) : \(step)")
                        }
                        KardsButton(guide.actionTitle, icon: "arrow.right", kind: .secondary, compact: true) {
                            guard let url = URL(string: guide.link) else { return }
                            dismiss()
                            container.handleDeepLink(url)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .kardsCard(padding: KardsMetrics.s4)
                }
            }
            .navigationTitle("Comment faire")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
        }
    }
}
