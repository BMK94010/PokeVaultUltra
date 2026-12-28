import SwiftUI
import SwiftData

struct EditItemSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let existingItem: StockItem?

    @State private var name: String = ""
    @State private var setName: String = ""
    @State private var cardNumber: String = ""
    @State private var rarity: String = ""
    @State private var stockBucket: StockBucket = .binderFR
    @State private var itemType: ItemType = .singleCard
    @State private var language: CardLanguage = .fr
    @State private var condition: CardCondition = .nearMint
    @State private var variant: CardVariant = .normal
    @State private var sealedCategory: SealedCategory = .etb
    @State private var gradingCompany: GradingCompany = .psa
    @State private var gradeValue: String = "10"
    @State private var certNumber: String = ""
    @State private var storageLocation: String = ""
    @State private var quantity: Int = 1
    @State private var purchasePrice: Double = 0
    @State private var targetSalePrice: Double = 0
    @State private var marketQuote: Double = 0
    @State private var isManualPriceOverride: Bool = false
    @State private var purchaseSource: String = ""
    @State private var imageURLString: String = ""
    @State private var isListedOnVinted: Bool = false
    @State private var isListedOnCardmarket: Bool = false
    @State private var isListedOnLeboncoin: Bool = false
    @State private var isListedInShop: Bool = false
    @State private var notes: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section("Identification") {
                    TextField("Nom de la carte / produit", text: $name)
                    TextField("Extension (ex: 151, Évolutions Prismatiques)", text: $setName)
                    HStack {
                        TextField("Numéro (ex: 199/165)", text: $cardNumber)
                        TextField("Rareté (ex: SAR)", text: $rarity)
                    }
                    Picker("Type", selection: $itemType) {
                        ForEach(ItemType.allCases) { t in Text(t.label).tag(t) }
                    }
                    Picker("Stock", selection: $stockBucket) {
                        ForEach(StockBucket.activeCases) { b in Text(b.label).tag(b) }
                    }
                }

                Section("Attributs") {
                    Picker("Langue", selection: $language) {
                        ForEach(CardLanguage.activeCases) { l in Text(l.label).tag(l) }
                    }
                    Picker("État", selection: $condition) {
                        ForEach(CardCondition.allCases) { c in Text(c.label).tag(c) }
                    }
                    Picker("Variante", selection: $variant) {
                        ForEach(CardVariant.allCases) { v in Text(v.label).tag(v) }
                    }
                    if itemType == .sealedProduct {
                        Picker("Catégorie scellé", selection: $sealedCategory) {
                            ForEach(SealedCategory.allCases) { sc in Text(sc.label).tag(sc) }
                        }
                    }
                    if itemType == .gradedCard {
                        Picker("Société de grading", selection: $gradingCompany) {
                            ForEach(GradingCompany.allCases) { g in Text(g.label).tag(g) }
                        }
                        TextField("Note (ex: 10, 9.5)", text: $gradeValue)
                        TextField("N° de certification", text: $certNumber)
                    }
                }

                Section("Stock & Finances") {
                    LabeledContent("Quantité") { KardsStepper(value: $quantity) }
                    TextField("Emplacement (ex: B1-T12)", text: $storageLocation)
                    HStack {
                        Text("PRU unitaire (€)")
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Spacer()
                        TextField("0,00", value: $purchasePrice, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("Cote marché (€)")
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Spacer()
                        TextField("0,00", value: $marketQuote, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("Prix de vente cible (€)")
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Spacer()
                        TextField("0,00", value: $targetSalePrice, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    Toggle("Verrouiller la cote manuelle", isOn: $isManualPriceOverride)
                    TextField("Source d'achat (brocante, lot…)", text: $purchaseSource)
                }

                Section("Plateformes") {
                    Toggle("Listée sur Vinted", isOn: $isListedOnVinted)
                    Toggle("Listée sur Cardmarket", isOn: $isListedOnCardmarket)
                    Toggle("Listée sur Leboncoin", isOn: $isListedOnLeboncoin)
                    Toggle("En boutique", isOn: $isListedInShop)
                }

                Section("Visuel & Notes") {
                    TextField("URL image (optionnel)", text: $imageURLString)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                    TextField("Notes", text: $notes, axis: .vertical)
                        .lineLimit(3...6)
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle(existingItem == nil ? "Ajouter" : "Modifier")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                KardsActionBar(primary: .init(existingItem == nil ? "Ajouter au stock" : "Enregistrer",
                                              isEnabled: !name.trimmingCharacters(in: .whitespaces).isEmpty) {
                    save()
                })
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: {
                        Image(systemName: "checkmark").frame(width: KardsMetrics.minTapTarget, height: KardsMetrics.minTapTarget)
                    }
                        .accessibilityLabel("Enregistrer")
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { populateIfEditing() }
        }
    }

    private func populateIfEditing() {
        guard let item = existingItem else { return }
        name = item.name
        setName = item.setName
        cardNumber = item.cardNumber ?? ""
        rarity = item.rarity ?? ""
        stockBucket = item.stockBucket
        itemType = item.itemType
        language = item.language
        condition = item.condition
        variant = item.variant
        sealedCategory = item.sealedCategory ?? .etb
        gradingCompany = item.gradingCompany ?? .psa
        gradeValue = item.gradeValue ?? ""
        certNumber = item.certNumber ?? ""
        storageLocation = item.storageLocation
        quantity = item.quantity
        purchasePrice = item.purchasePriceUnit
        targetSalePrice = item.targetSalePriceUnit
        marketQuote = item.marketQuoteUnit
        isManualPriceOverride = item.isManualPriceOverride
        purchaseSource = item.purchaseSource
        imageURLString = item.imageURLString ?? ""
        isListedOnVinted = item.isListedOnVinted
        isListedOnCardmarket = item.isListedOnCardmarket
        isListedOnLeboncoin = item.isListedOnLeboncoin
        isListedInShop = item.isListedInShop
        notes = item.notes
    }

    private func save() {
        let target = existingItem ?? StockItem()
        target.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        target.setName = setName.trimmingCharacters(in: .whitespacesAndNewlines)
        target.cardNumber = cardNumber.isEmpty ? nil : cardNumber
        target.rarity = rarity.isEmpty ? nil : rarity
        target.stockBucket = stockBucket
        target.itemType = itemType
        target.language = language
        target.condition = condition
        target.variant = variant
        target.sealedCategory = itemType == .sealedProduct ? sealedCategory : nil
        target.gradingCompany = itemType == .gradedCard ? gradingCompany : nil
        target.gradeValue = itemType == .gradedCard ? gradeValue : nil
        target.certNumber = itemType == .gradedCard ? certNumber : nil
        target.storageLocation = storageLocation
        target.quantity = quantity
        target.purchasePriceUnit = purchasePrice
        target.targetSalePriceUnit = targetSalePrice > 0 ? targetSalePrice : marketQuote
        target.marketQuoteUnit = marketQuote
        target.isManualPriceOverride = isManualPriceOverride
        target.purchaseSource = purchaseSource
        target.imageURLString = imageURLString.isEmpty ? nil : imageURLString
        target.isListedOnVinted = isListedOnVinted
        target.isListedOnCardmarket = isListedOnCardmarket
        target.isListedOnLeboncoin = isListedOnLeboncoin
        target.isListedInShop = isListedInShop
        target.notes = notes
        target.updatedAt = Date()

        if existingItem == nil {
            modelContext.insert(target)
        }
        KardsPersistence.save(modelContext)
        SpotlightIndexer.index(item: target)
        Haptics.notification(.success)
        dismiss()
    }
}
