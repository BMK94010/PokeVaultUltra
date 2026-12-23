import SwiftUI
import SwiftData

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
