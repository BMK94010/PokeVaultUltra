import SwiftUI
import SwiftData

struct BinderDetailView: View {
    @Environment(AppContainer.self) private var container
    let binder: Binder

    @State private var tab = 0
    @State private var setCards: [TCGdexCardBriefDTO] = []
    @State private var isLoadingSet = false

    private var ownedLocalIds: Set<String> {
        Set((binder.items ?? []).compactMap { $0.cardNumber?.split(separator: "/").first.map(String.init) })
    }

    private var missingCards: [TCGdexCardBriefDTO] {
        setCards.filter { card in
            guard let lid = card.localId else { return true }
            return !ownedLocalIds.contains(lid)
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("\(binder.ownedUniqueCount) / \(max(binder.totalCardsInSet, setCards.count)) cartes")
                        .font(.headline)
                    Spacer()
                    Text(binder.totalValue.formattedEUR())
                        .font(.subheadline.bold())
                        .foregroundStyle(KardsTokens.accent())
                        .currencyStyle()
                }
                ProgressView(value: binder.completionRatio).tint(KardsTokens.gain)
            }
            .kardsCard()
            .padding(.horizontal)

            Picker("Onglet", selection: $tab) {
                Text("Possédées (\((binder.items ?? []).count))").tag(0)
                Text("Manquantes (\(missingCards.count))").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)

            if tab == 0 {
                List(binder.items ?? []) { item in
                    Group {
                    HStack {
                        Text(item.name).font(KardsFont.cardTitle)
                        Spacer()
                        Text(item.cardNumber ?? "").font(KardsFont.caption).foregroundStyle(KardsTokens.textSecondary)
                    }
                }
                    .listRowBackground(KardsListRowBackground())
                }
                .kardsListStyle()
                .listStyle(.plain)
            } else {
                if isLoadingSet {
                    ProgressView("Chargement du set TCGdex…")
                    Spacer()
                } else if missingCards.isEmpty {
                    EmptyStateView(
                        title: "Aucune carte manquante chargée",
                        message: "Renseignez un ID de set TCGdex (ex: sv03.5) sur le classeur pour lister les manquantes.",
                        systemImage: "checklist"
                    )
                } else {
                    List(missingCards) { card in
                        Group {
                        HStack {
                            Text("#\(card.localId ?? "?")").font(KardsFont.micro).foregroundStyle(KardsTokens.textSecondary)
                            Text(card.name).font(KardsFont.cardTitle)
                        }
                    }
                        .listRowBackground(KardsListRowBackground())
                    }
                    .kardsListStyle()
                    .listStyle(.plain)
                }
            }
        }
        .background(KardsBackdrop())
        .navigationTitle(binder.name)
        .task {
            guard let setId = binder.setId, !setId.isEmpty else { return }
            isLoadingSet = true
            defer { isLoadingSet = false }
            if let detail = try? await container.tcgdexService.fetchSetDetail(setId: setId, language: .fr) {
                setCards = detail.cards ?? []
            }
        }
    }
}
