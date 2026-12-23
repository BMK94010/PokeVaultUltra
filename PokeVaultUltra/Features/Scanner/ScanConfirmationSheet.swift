import SwiftUI
import SwiftData

struct ScanConfirmationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container

    let candidates: [MatchedCardCandidate]
    let defaultLocation: String
    let defaultCondition: CardCondition
    let onSaved: (String, CardCondition) -> Void

    @State private var step: Int = 1
    @State private var selectedCandidate: MatchedCardCandidate?
    @State private var manualQuery: String = ""
    @State private var searchResults: [MatchedCardCandidate] = []
    @State private var isSearching: Bool = false

    // Step 2
    @State private var selectedVariant: CardVariant = .normal
    @State private var selectedLanguage: CardLanguage = .fr
    @State private var selectedCondition: CardCondition = .nearMint
    @State private var selectedBucket: StockBucket = .binderFR
    @State private var storageLocation: String = ""
    @State private var purchasePrice: Double = 0
    @State private var targetSalePrice: Double = 0

    var body: some View {
        NavigationStack {
            VStack {
                if step == 1 {
                    stepOneView
                } else {
                    stepTwoView
                }
            }
            .background(KardsTokens.canvas)
            .navigationTitle(step == 1 ? "Proposition #1 (ME · EV · SL)" : "Version & Stock")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .onAppear {
                selectedCandidate = candidates.first
                storageLocation = defaultLocation
                selectedCondition = defaultCondition
                if let est = selectedCandidate?.estimatedEUR, est > 0 {
                    targetSalePrice = est
                }
            }
        }
    }

    private var stepOneView: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let active = selectedCandidate ?? searchResults.first ?? candidates.first {
                    VStack(spacing: 10) {
                        AsyncCachedImage(urlString: active.imageURL, localFilename: nil, fallbackText: active.name)
                            .frame(width: 175)
                            .aspectRatio(KardsMetrics.cardRatio, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))

                        Text(active.name)
                            .font(.title3.bold())
                        Text("\(active.setName)\(active.cardNumber.map { " • #\($0)" } ?? "")\(active.rarity.map { " • \($0)" } ?? "")")
                            .font(KardsFont.caption)
                            .foregroundStyle(KardsTokens.textSecondary)
                        if active.estimatedEUR > 0 {
                            StatusBadge(text: "Cote ~ \(active.estimatedEUR.formattedEUR())", color: KardsTokens.gain)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .kardsCard()
                }

                // Instant local offline search across ME / EV / SL (7 799 cards)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Recherche instantanée (ME · EV · SL — \(PriorityBlocksCatalog.shared.totalCardCount) cartes)")
                        .font(KardsFont.caption)
                        .foregroundStyle(KardsTokens.textSecondary)
                    HStack {
                        TextField("Nom ou n° (ex: Dracaufeu, 199, ME06…)", text: $manualQuery)
                            .textFieldStyle(.roundedBorder)
                            .submitLabel(.search)
                            .onSubmit { runAssistedSearch() }
                        Button("Chercher") { runAssistedSearch() }
                            .buttonStyle(KardsProminentStyle())
                            .tint(KardsTokens.accent())
                            .disabled(manualQuery.trimmingCharacters(in: .whitespaces).isEmpty || isSearching)
                    }
                    if isSearching {
                        ProgressView("Chargement de la cote…")
                            .font(KardsFont.caption)
                    }
                    if !searchResults.isEmpty {
                        ForEach(searchResults.prefix(5)) { cand in
                            Button {
                                selectedCandidate = cand
                                targetSalePrice = cand.estimatedEUR
                                Haptics.selection()
                                Task {
                                    let matcher = CardMatcherService(tcgdex: container.tcgdexService)
                                    let enriched = await matcher.enrichWithLivePrice(cand, language: selectedLanguage)
                                    selectedCandidate = enriched
                                    if enriched.estimatedEUR > 0 { targetSalePrice = enriched.estimatedEUR }
                                }
                            } label: {
                                HStack {
                                    Text(cand.name).font(.footnote.weight(.semibold))
                                    Spacer()
                                    Text("\(cand.setName) #\(cand.cardNumber ?? "")")
                                        .font(KardsFont.micro)
                                        .foregroundStyle(KardsTokens.textSecondary)
                                }
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .kardsCard()

                Button {
                    if selectedCandidate == nil { selectedCandidate = searchResults.first ?? candidates.first }
                    if let est = selectedCandidate?.estimatedEUR, est > 0, targetSalePrice == 0 {
                        targetSalePrice = est
                    }
                    step = 2
                    Haptics.selection()
                } label: {
                    Text("Continuer vers Stock & Prix")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .foregroundStyle(KardsTokens.onAccent)
                        .background(KardsTokens.accent())
                        .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
                }
                .buttonStyle(KardsPressStyle())
                .disabled(selectedCandidate == nil && searchResults.isEmpty && candidates.isEmpty)
            }
            .padding()
        }
    }

    private var stepTwoView: some View {
        Form {
            Group {
            Section("Version & Langue") {
                Picker("Version", selection: $selectedVariant) {
                    ForEach(CardVariant.allCases) { v in Text(v.label).tag(v) }
                }
                Picker("Langue", selection: $selectedLanguage) {
                    ForEach(CardLanguage.activeCases) { l in Text(l.label).tag(l) }
                }
                Picker("État", selection: $selectedCondition) {
                    ForEach(CardCondition.allCases) { c in Text(c.label).tag(c) }
                }
                Picker("Classeur / Stock", selection: $selectedBucket) {
                    ForEach(StockBucket.activeCases) { b in Text(b.label).tag(b) }
                }
            }

            Section("Logistique & Prix") {
                TextField("Emplacement (ex: C1-P04-02)", text: $storageLocation)
                HStack {
                    Text("Prix d'achat (€)")
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Spacer()
                    TextField("0,00", value: $purchasePrice, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                }
                HStack {
                    Text("Prix cible (€)")
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Spacer()
                    TextField("0,00", value: $targetSalePrice, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                }
            }

            Section {
                Button {
                    saveCard()
                } label: {
                    Text("Valider et ajouter à l'inventaire")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(KardsProminentStyle())
                .tint(KardsTokens.gain)

                Button("Retour") { step = 1 }
            }
        }
            .listRowBackground(KardsTokens.surface)
        }
        .kardsListStyle()
    }

    private func runAssistedSearch() {
        let q = manualQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        let instant = PriorityBlocksCatalog.shared.search(query: q, limit: 6)
        searchResults = instant
        selectedCandidate = instant.first

        if let first = instant.first {
            isSearching = true
            Task {
                defer { isSearching = false }
                let matcher = CardMatcherService(tcgdex: container.tcgdexService)
                let enriched = await matcher.enrichWithLivePrice(first, language: selectedLanguage)
                selectedCandidate = enriched
                if enriched.estimatedEUR > 0 { targetSalePrice = enriched.estimatedEUR }
            }
        }
    }

    private func saveCard() {
        guard let card = selectedCandidate else { return }
        let item = StockItem(
            stockBucket: selectedBucket,
            itemType: .singleCard,
            apiCardId: card.id,
            name: card.name,
            setId: card.setId,
            setName: card.setName,
            cardNumber: card.cardNumber,
            rarity: card.rarity,
            imageURLString: card.imageURL,
            language: selectedLanguage,
            condition: selectedCondition,
            variant: selectedVariant,
            storageLocation: storageLocation,
            quantity: 1,
            purchasePriceUnit: purchasePrice,
            targetSalePriceUnit: targetSalePrice > 0 ? targetSalePrice : card.estimatedEUR,
            marketQuoteUnit: card.estimatedEUR
        )
        modelContext.insert(item)
        KardsPersistence.save(modelContext)
        SpotlightIndexer.index(item: item)
        Haptics.notification(.success)
        onSaved(storageLocation, selectedCondition)
        dismiss()
    }
}
