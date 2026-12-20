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

struct KardsSealedRow: View {
    let product: KardsSealedProduct
    let theme: KardsSurfaceTheme

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if product.imageURL.isEmpty {
                    Image(systemName: "shippingbox.fill")
                        .font(.title3)
                        .foregroundStyle(theme.textSecondary)
                } else {
                    AsyncCachedImage(urlString: product.imageURL.replacingOccurrences(of: "_in_1000x1000", with: "_200w"),
                                     localFilename: nil, fallbackText: product.name, contentMode: .fit)
                }
            }
            .frame(width: 48, height: 48)
            .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
            .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rS))
            VStack(alignment: .leading, spacing: 2) {
                Text(product.name).font(.subheadline.weight(.semibold)).foregroundStyle(theme.textPrimary).lineLimit(2)
                Text("\(product.category.label) · \(product.dateAdded.prefix(4))")
                    .font(.caption).foregroundStyle(theme.textSecondary)
            }
            Spacer(minLength: 4)
            if let quote = product.quote {
                Text(quote.marketEUR.formatted(.currency(code: "EUR")))
                    .font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(theme.textPrimary)
            } else {
                Text("—").foregroundStyle(theme.textSecondary)
            }
        }
        .frame(minHeight: 48)
        .kardsCard(theme: theme, padding: 10)
    }
}

struct KardsSealedDetailView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL

    let product: KardsSealedProduct
    @State private var siblings: [KardsSealedProduct] = []
    @State private var added = false

    var body: some View {
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                KardsSealedPhotoView(name: product.name,
                                     imageURLString: product.imageURL.isEmpty ? nil : product.imageURL,
                                     theme: theme)
                if !product.imageURL.isEmpty, !product.imageIsExact {
                    Text("Photo du produit le plus proche trouvé, pas forcément exactement celui-ci.")
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                }

                Text(product.name).font(.title3.weight(.bold)).foregroundStyle(theme.textPrimary)
                Text("\(product.category.label) · \(product.expansionName)")
                    .font(.subheadline).foregroundStyle(theme.textSecondary)

                if let quote = product.quote {
                    KardsPriceBar(quote: quote, theme: theme, footnote: "Cote toutes langues confondues")
                } else {
                    Text("Pas de cote Cardmarket pour ce produit.")
                        .font(.footnote).foregroundStyle(theme.textSecondary)
                }

                if let url = product.cardmarketURL {
                    Button {
                        openURL(url)
                    } label: {
                        Label("Voir sur Cardmarket", systemImage: "arrow.up.right.square")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .foregroundStyle(accent)
                            .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                siblingsSection(theme: theme)
            }
            .padding(16)
            .padding(.bottom, 72)
        }
        .background(theme.canvas.ignoresSafeArea())
        .navigationTitle(product.category.label)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { addButton(theme: theme, accent: accent) }
        .task {
            siblings = await KardsCatalogEngine.shared.sealed(inExpansion: product.expansionId)
                .filter { $0.id != product.id }
        }
    }

    @ViewBuilder
    private func siblingsSection(theme: KardsSurfaceTheme) -> some View {
        if !siblings.isEmpty {
            Text("Même extension")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(theme.textPrimary)
            ForEach(siblings.prefix(20)) { sibling in
                NavigationLink {
                    KardsSealedDetailView(product: sibling)
                } label: {
                    KardsSealedRow(product: sibling, theme: theme)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func addButton(theme: KardsSurfaceTheme, accent: Color) -> some View {
        Button {
            let item = StockItem(
                stockBucket: .sealedFR,
                itemType: .sealedProduct,
                name: product.name,
                setName: product.expansionName,
                imageURLString: product.imageURL.isEmpty ? nil : product.imageURL,
                sealedCategory: product.category,
                marketQuoteUnit: product.quote?.marketEUR ?? 0,
                lastQuoteUpdate: product.quote == nil ? nil : Date(),
                notes: "Cardmarket #\(product.productId)"
            )
            item.isPersonal = container.activeWorkspace == .perso
            modelContext.insert(item)
            try? modelContext.save()
            added = true
            Haptics.success()
        } label: {
            Label(added ? "Ajouté au stock" : "Ajouter au stock", systemImage: added ? "checkmark" : "plus")
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(KardsTokens.onAccent)
                .background(accent, in: RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(added)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(theme.canvas)
    }
}
