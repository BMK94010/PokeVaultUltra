import SwiftUI
import SwiftData

struct SealedCatalogSearchView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container

    let initialEAN: String?

    @State private var query: String = ""
    @State private var selectedCategory: SealedCategory? = nil
    @State private var results: [SealedCatalogItemDTO] = []
    @State private var purchasePrice: Double = 0
    @State private var quantity: Int = 1
    @State private var selectedProduct: SealedCatalogItemDTO?

    var body: some View {
        NavigationStack {
            List {
                Group {
                if let initialEAN, !initialEAN.isEmpty {
                    Section("Code-barres scanné") {
                        Label("EAN-13 : \(initialEAN)", systemImage: "barcode")
                            .font(KardsFont.caption)
                    }
                }

                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            categoryPill("Tout", nil)
                            ForEach(SealedCategory.allCases) { cat in
                                categoryPill(cat.label, cat)
                            }
                        }
                    }
                }

                Section("\(results.count) produits") {
                    ForEach(results) { product in
                        Button {
                            selectedProduct = product
                            purchasePrice = product.msrpEUR
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(product.name)
                                        .font(KardsFont.cardTitle)
                                        .foregroundStyle(KardsTokens.text)
                                    Text([product.setName, product.category.label].filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(KardsFont.caption)
                                        .foregroundStyle(KardsTokens.textSecondary)
                                }
                                Spacer()
                                Text(product.estimatedMarketEUR > 0 ? product.estimatedMarketEUR.formattedEUR() : "Sans cote")
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .font(KardsFont.caption)
                                    .foregroundStyle(product.estimatedMarketEUR > 0 ? KardsTokens.text : KardsTokens.textTertiary)
                                    .currencyStyle()
                            }
                        }
                    }
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .searchable(text: $query, prompt: "Nom en anglais")
            .autocorrectionDisabled()
            .navigationTitle("Scellés")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .task(id: "\(query)|\(selectedCategory?.rawValue ?? "")") {
                results = await container.sealedCatalogService.search(query: query, category: selectedCategory)
            }
            .alert(item: $selectedProduct) { prod in
                Alert(
                    title: Text("Ajouter \(prod.name) ?"),
                    message: Text(prod.estimatedMarketEUR > 0 ? "Cote Cardmarket : \(prod.estimatedMarketEUR.formattedEUR())" : "Pas de cote Cardmarket pour ce produit."),
                    primaryButton: .default(Text("Ajouter au Stock Scellé")) {
                        addSealed(prod)
                    },
                    secondaryButton: .cancel()
                )
            }
        }
    }

    private func categoryPill(_ title: String, _ cat: SealedCategory?) -> some View {
        Button {
            selectedCategory = cat
            Haptics.selection()
        } label: {
            Text(title)
                .font(KardsFont.micro)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .foregroundStyle(selectedCategory == cat ? KardsTokens.onAccent : KardsTokens.text)
                .background(selectedCategory == cat ? KardsTokens.accent() : KardsTokens.surfaceElevated)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func addSealed(_ product: SealedCatalogItemDTO) {
        if let initialEAN, !initialEAN.isEmpty {
            Task { await container.sealedCatalogService.learn(ean13: initialEAN, item: product) }
        }
        let item = StockItem(
            stockBucket: .sealedFR,
            itemType: .sealedProduct,
            eanCode: initialEAN ?? product.ean13,
            name: product.name,
            setId: product.setCode,
            setName: product.setName,
            language: product.language,
            condition: .mint,
            sealedCategory: product.category,
            quantity: quantity,
            purchasePriceUnit: purchasePrice > 0 ? purchasePrice : product.msrpEUR,
            targetSalePriceUnit: product.estimatedMarketEUR,
            marketQuoteUnit: product.estimatedMarketEUR
        )
        modelContext.insert(item)
        KardsPersistence.save(modelContext)
        Haptics.notification(.success)
        dismiss()
    }
}
