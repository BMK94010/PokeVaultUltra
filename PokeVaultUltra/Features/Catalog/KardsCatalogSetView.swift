import SwiftUI

struct KardsCatalogCardRow: View {
    let card: KardsCatalogCard
    let theme: KardsSurfaceTheme

    var body: some View {
        HStack(spacing: 12) {
            AsyncCachedImage(urlString: card.imageURL.isEmpty ? nil : card.imageURL.replacingOccurrences(of: "/high.webp", with: "/low.webp"),
                             localFilename: nil, fallbackText: card.name, contentMode: .fit)
                .frame(width: 56, height: 78)
                .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rXS, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(card.name).kardsText(.body).fontWeight(.semibold).foregroundStyle(theme.textPrimary).lineLimit(1)
                if card.language == .kr, !card.nameFR.isEmpty {
                    Text(card.nameFR).kardsText(.caption).foregroundStyle(theme.textSecondary).lineLimit(1)
                }
                Text("\(card.setName) · \(card.numberLabel)")
                    .kardsText(.caption).foregroundStyle(theme.textSecondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if let quote = card.quote {
                VStack(alignment: .trailing, spacing: 3) {
                    Text(quote.marketEUR.formatted(.currency(code: "EUR")))
                        .kardsText(.amountS).foregroundStyle(theme.textPrimary)
                    KardsConfidenceBadge(confidence: quote.confidence)
                }
            }
        }
        .frame(minHeight: 78)
        .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
        .accessibilityElement(children: .combine)
    }
}

struct KardsCatalogSetView: View {
    @Environment(AppContainer.self) private var container
    let set: KardsCatalogSet
    @State private var cards: [KardsCatalogCard] = []
    @State private var isLoading = true

    private var pricedTotal: Double { cards.compactMap { $0.quote?.marketEUR }.reduce(0, +) }

    var body: some View {
        let theme = container.surfaceTheme
        ScrollView {
            LazyVStack(spacing: 10) {
                if isLoading {
                    ForEach(0..<6, id: \.self) { _ in KardsListRowSkeleton() }
                } else if cards.isEmpty {
                    KardsEmptyState(title: "Aucune carte", message: "Ce set ne contient aucune carte indexée.")
                } else {
                    Text("\(cards.count) cartes · valeur du set complet \(pricedTotal.formatted(.currency(code: "EUR").precision(.fractionLength(0))))")
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(cards) { card in
                        NavigationLink {
                            KardsCatalogCardDetailView(card: card)
                        } label: {
                            KardsCatalogCardRow(card: card, theme: theme)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16)
        }
        .background(theme.canvas.ignoresSafeArea())
        .navigationTitle(set.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            isLoading = true
            cards = await KardsCatalogEngine.shared.cards(inSet: set.setId, language: set.language)
            isLoading = false
        }
    }
}
