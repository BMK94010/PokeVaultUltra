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
            .background(PVTheme.bgPrimary)
            .navigationTitle(step == 1 ? "Étape 1/2 — Carte reconnue" : "Étape 2/2 — Version & Stock")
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
                let pool = searchResults.isEmpty ? candidates : searchResults

                if let active = selectedCandidate ?? pool.first {
                    VStack(spacing: 10) {
                        AsyncCachedImage(urlString: active.imageURL, localFilename: nil, fallbackText: active.name)
                            .frame(width: 170)
                            .aspectRatio(PVTheme.cardAspectRatio, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 12))

                        Text(active.name)
                            .font(.title3.bold())
                        Text("\(active.setName)\(active.cardNumber.map { " • #\($0)" } ?? "")\(active.rarity.map { " • \($0)" } ?? "")")
                            .font(PVTypography.caption)
                            .foregroundStyle(PVTheme.textSecondary)
                        if active.estimatedEUR > 0 {
                            StatusBadge(text: "Cote ~ \(active.estimatedEUR.formattedEUR())", color: PVTheme.positive)
                        }
                    }
                    .pvCardSurface()
                }

                if pool.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(pool) { cand in
                                Button {
                                    selectedCandidate = cand
                                    targetSalePrice = cand.estimatedEUR
                                    Haptics.selection()
                                } label: {
                                    VStack(spacing: 4) {
                                        AsyncCachedImage(urlString: cand.imageURL, localFilename: nil, fallbackText: cand.name)
                                            .frame(width: 70)
                                            .aspectRatio(PVTheme.cardAspectRatio, contentMode: .fit)
                                            .clipShape(RoundedRectangle(cornerRadius: 6))
                                        Text(cand.name).font(PVTypography.micro).lineLimit(1)
                                    }
                                    .padding(6)
                                    .background(selectedCandidate?.id == cand.id ? PVTheme.accentPrimary.opacity(0.25) : PVTheme.bgSurface)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                // Assisted Search
                VStack(alignment: .leading, spacing: 8) {
                    Text("Recherche assistée TCGdex (46 000+ cartes)")
                        .font(PVTypography.caption)
                        .foregroundStyle(PVTheme.textSecondary)
                    HStack {
                        TextField("Nom de la carte (ex: Dracaufeu, Pikachu…)", text: $manualQuery)
                            .textFieldStyle(.roundedBorder)
                            .submitLabel(.search)
                            .onSubmit { runAssistedSearch() }
                        Button("Chercher") { runAssistedSearch() }
                            .buttonStyle(.borderedProminent)
                            .tint(PVTheme.accentPrimary)
                            .disabled(manualQuery.trimmingCharacters(in: .whitespaces).isEmpty || isSearching)
                    }
                    if isSearching {
                        ProgressView("Recherche sur TCGdex…")
                            .font(PVTypography.caption)
                    }
                }
                .pvCardSurface()

                Button {
                    if selectedCandidate == nil { selectedCandidate = pool.first }
                    if let est = selectedCandidate?.estimatedEUR, est > 0, targetSalePrice == 0 {
                        targetSalePrice = est
                    }
                    step = 2
                    Haptics.selection()
                } label: {
                    Text("Continuer vers Étape 2/2")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .foregroundStyle(.white)
                        .background(PVTheme.holoGradient)
                        .clipShape(RoundedRectangle(cornerRadius: PVTheme.cornerMedium))
                }
                .disabled(selectedCandidate == nil && pool.isEmpty)
            }
            .padding()
        }
    }

    private var stepTwoView: some View {
        Form {
            Section("Version & Langue") {
                Picker("Version", selection: $selectedVariant) {
                    ForEach(CardVariant.allCases) { v in Text(v.label).tag(v) }
                }
                Picker("Langue", selection: $selectedLanguage) {
                    ForEach(CardLanguage.allCases) { l in Text(l.label).tag(l) }
                }
                Picker("État", selection: $selectedCondition) {
                    ForEach(CardCondition.allCases) { c in Text(c.label).tag(c) }
                }
                Picker("Classeur / Stock", selection: $selectedBucket) {
                    ForEach(StockBucket.allCases) { b in Text(b.label).tag(b) }
                }
            }

            Section("Logistique & Prix") {
                TextField("Emplacement (ex: B1-T12)", text: $storageLocation)
                HStack {
                    Text("Prix d'achat (€)")
                    Spacer()
                    TextField("0,00", value: $purchasePrice, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                }
                HStack {
                    Text("Prix cible (€)")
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
                .buttonStyle(.borderedProminent)
                .tint(PVTheme.positive)

                Button("Retour Étape 1/2") { step = 1 }
            }
        }
    }

    private func runAssistedSearch() {
        let q = manualQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isSearching = true
        Task {
            defer { isSearching = false }
            let matcher = CardMatcherService(tcgdex: container.tcgdexService)
            let results = await matcher.match(
                extraction: OCRCardExtraction(candidateName: q, cardNumber: nil, rawLines: [q]),
                language: selectedLanguage
            )
            searchResults = results
            selectedCandidate = results.first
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
        try? modelContext.save()
        SpotlightIndexer.index(item: item)
        Haptics.notification(.success)
        onSaved(storageLocation, selectedCondition)
        dismiss()
    }
}
