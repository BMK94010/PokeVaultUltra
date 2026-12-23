import SwiftUI
import SwiftData

struct KardsCatalogCardDetailView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext

    let card: KardsCatalogCard
    @State private var ownQuote: KardsQuote?

    private var koreanPriceKey: String {
        KardsKoreanPriceBook.key(cardId: card.cardId, name: card.name, number: card.numberLabel)
    }

    private func loadOwnQuote() async {
        guard card.language == .kr else { return }
        ownQuote = await KardsKoreanPriceBook.shared.quote(for: koreanPriceKey)
    }

    @State private var twins: [KardsCatalogCard] = []
    @State private var added = false
    @State private var ambient: Color? = nil

    var body: some View {
        let theme = container.surfaceTheme
        KardsScreen(ambient: ambient, spacing: KardsMetrics.s5) {
            artwork(theme: theme)
            identity(theme: theme)
            if let own = ownQuote {
                KardsPriceBar(quote: own, theme: theme)
            } else if let quote = card.quote {
                KardsPriceBar(quote: quote, theme: theme, footnote: "Référence : état NM")
            } else {
                Text("Pas de cote pour cette carte.")
                    .kardsText(.callout)
                    .foregroundStyle(theme.textSecondary)
            }
            if card.language == .kr {
                KardsKoreanPriceHistoryView(priceKey: koreanPriceKey, onChange: { Task { await loadOwnQuote() } })
            }
            twinsSection(theme: theme)
        } actionBar: {
            KardsActionBar(primary: .init(added ? "Ajoutée au stock" : "Ajouter au stock",
                                          icon: added ? "checkmark" : "plus", isEnabled: !added) { addToStock() })
        }
        .navigationTitle(card.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            twins = await KardsCatalogEngine.shared.twins(of: card)
            await loadOwnQuote()
            ambient = await KardsAmbient.tint(urlString: card.imageURL.isEmpty ? nil : card.imageURL, localFilename: nil)
        }
    }

    private func artwork(theme: KardsSurfaceTheme) -> some View {
        VStack(spacing: KardsMetrics.s2) {
            KardsCardImage(urlString: card.imageURL.isEmpty ? nil : card.imageURL, name: card.name, size: .hero)
                .containerRelativeFrame(.horizontal) { width, _ in width * 0.7 }
                .padding(.vertical, KardsMetrics.s3)
            if let note = card.imageNote {
                Text(note)
                    .kardsText(.caption)
                    .foregroundStyle(theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func identity(theme: KardsSurfaceTheme) -> some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s1) {
            Text(card.name)
                .kardsText(.display)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
            if card.language == .kr {
                if !card.nameFR.isEmpty {
                    Text("En français : \(card.nameFR)").kardsText(.body).foregroundStyle(theme.textSecondary)
                }
                if !card.hasNativeName {
                    Text("Nom coréen non disponible, nom japonais affiché.")
                        .kardsText(.caption).foregroundStyle(theme.textSecondary)
                }
            }
            Text("\(card.setName) · \(card.numberLabel) · \(card.language.shortCode)")
                .kardsText(.body).foregroundStyle(theme.textSecondary)
            if !card.rarity.isEmpty {
                Text(card.rarity).kardsText(.callout).foregroundStyle(theme.textSecondary)
            }
            if !card.illustrator.isEmpty {
                Text("Illustration : \(card.illustrator)").kardsText(.callout).foregroundStyle(theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func twinsSection(theme: KardsSurfaceTheme) -> some View {
        if !twins.isEmpty {
            KardsSection(card.language == .kr ? "La même en français" : "La même en coréen",
                         subtitle: "Même Pokémon, même illustrateur")
            ForEach(twins) { twin in
                NavigationLink {
                    KardsCatalogCardDetailView(card: twin)
                } label: {
                    KardsCatalogCardRow(card: twin, theme: theme)
                }
                .buttonStyle(KardsPressStyle(scale: 0.99))
            }
        }
    }

    private func addToStock() {
        let item = StockItem(
            stockBucket: card.language == .kr ? .binderKR : .binderFR,
            itemType: .singleCard,
            apiCardId: card.cardId,
            name: card.name,
            setId: card.setId,
            setName: card.setName,
            cardNumber: card.numberLabel,
            rarity: card.rarity,
            imageURLString: card.imageURL.isEmpty ? nil : card.imageURL,
            language: card.language,
            marketQuoteUnit: (ownQuote ?? card.quote)?.marketEUR ?? 0,
            lastQuoteUpdate: (ownQuote ?? card.quote) == nil ? nil : Date()
        )
        item.isPersonal = container.activeWorkspace == .perso
        modelContext.insert(item)
        try? modelContext.save()
        added = true
        Haptics.success()
        container.showKardsToast("\(card.name) ajoutée au stock") { [modelContext] in
            modelContext.delete(item)
            try? modelContext.save()
        }
    }
}

// MARK: - Sealed

/// Flat product photo of a sealed item. Falls back to the catalog photo with the same product name,
/// then to a neutral placeholder.
struct KardsSealedPhotoView: View {
    let name: String
    var imageURLString: String? = nil
    var localFilename: String? = nil
    let theme: KardsSurfaceTheme
    var height: CGFloat = 280

    @State private var catalogURL: String?

    private var resolvedURL: String? {
        if let imageURLString, !imageURLString.isEmpty { return imageURLString }
        return catalogURL
    }

    private var hasPhoto: Bool {
        resolvedURL != nil || !(localFilename ?? "").isEmpty
    }

    var body: some View {
        Group {
            if hasPhoto {
                AsyncCachedImage(urlString: resolvedURL, localFilename: localFilename,
                                 fallbackText: name, contentMode: .fit)
                    .padding(12)
                    // Product shots have a white studio background: keep the panel white on every surface.
                    .background(Color.white)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "shippingbox")
                        .font(.largeTitle)
                    Text("Pas de photo pour ce produit")
                        .font(.footnote)
                }
                .foregroundStyle(theme.textSecondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.surfaceElevated)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: hasPhoto ? height : 140)
        .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous))
        .task(id: name) {
            guard (imageURLString ?? "").isEmpty, (localFilename ?? "").isEmpty else { return }
            catalogURL = await KardsCatalogEngine.shared.sealedImageURL(named: name)
        }
        .accessibilityLabel(hasPhoto ? "Photo de \(name)" : "Pas de photo pour \(name)")
    }
}
