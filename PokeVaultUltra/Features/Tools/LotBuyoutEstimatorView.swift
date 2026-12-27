import SwiftUI
import SwiftData

/// Rapid Lot Buyout Calculator (Brocante / Vinted): sums market quotes and recommends 60% / 65% / 70% max buyout offers.
struct LotBuyoutEstimatorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container

    struct LotLine: Identifiable {
        let id = UUID()
        let name: String
        let setName: String
        let cardId: String?
        let imageURL: String?
        var marketPriceEUR: Double
        var quantity: Int = 1
    }

    @State private var searchQuery = ""
    @State private var searchResults: [MatchedCardCandidate] = []
    @State private var lines: [LotLine] = []
    @State private var manualName = ""
    @State private var manualQuoteText = ""
    @State private var targetPersonal = false
    @State private var savedBanner: String?

    private var totalCardCount: Int {
        lines.reduce(0) { $0 + $1.quantity }
    }

    private var totalMarketValue: Double {
        lines.reduce(0) { $0 + ($1.marketPriceEUR * Double($1.quantity)) }
    }

    private func offerTier(percent: Double) -> (buyPrice: Double, netAfterURSSAF: Double) {
        let buy = (totalMarketValue * percent).rounded()
        let netSale = totalMarketValue * (1.0 - container.effectiveTaxRatePercent / 100.0)
        return (buy, netSale - buy)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    summaryCard
                    searchCard
                    if !lines.isEmpty {
                        lotLinesCard
                    }
                }
                .padding()
            }
            .background(KardsBackdrop())
            .task {
                await PriorityBlocksCatalog.shared.load()
                if !searchQuery.isEmpty {
                    searchResults = PriorityBlocksCatalog.shared.search(query: searchQuery, limit: 6)
                }
            }
            .navigationTitle("Rachat de lot")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
        }
    }

    private var summaryCard: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Cote totale (\(totalCardCount) cartes)")
                    .font(KardsFont.caption)
                    .foregroundStyle(KardsTokens.textSecondary)
                Spacer()
                Text(totalMarketValue.formattedEUR())
                    .font(.title2.bold())
                    .monospacedDigit()
                    .foregroundStyle(KardsTokens.accent())
            }

            HStack(spacing: 8) {
                tierPill(label: "60 % (Agressif)", percent: 0.60, tint: KardsTokens.gain)
                tierPill(label: "65 % (Cible)", percent: 0.65, tint: KardsTokens.accent())
                tierPill(label: "70 % (Max)", percent: 0.70, tint: KardsTokens.warning)
            }
        }
        .kardsCard()
    }

    private var searchCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ajouter une carte (5 blocs ME · EV · SL · XY · NB)")
                .font(KardsFont.caption)
                .foregroundStyle(KardsTokens.textSecondary)
            TextField("Rechercher (ex: Dracaufeu, Pikachu 151…)", text: $searchQuery)
                .textFieldStyle(.roundedBorder)
                .onChange(of: searchQuery) { _, q in
                    searchResults = PriorityBlocksCatalog.shared.search(query: q, limit: 6)
                }
            if !PriorityBlocksCatalog.shared.isReady && !searchQuery.isEmpty {
                ProgressView("Chargement du catalogue…")
                    .tint(KardsTokens.accent())
            }

            ForEach(searchResults) { card in
                Button {
                    addCandidate(card)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(card.name).font(.footnote.bold()).foregroundStyle(KardsTokens.text)
                            Text("\(card.setName)\(card.cardNumber.map { " · #\($0)" } ?? "")")
                                .font(.caption)
                                .foregroundStyle(KardsTokens.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "plus.circle.fill").foregroundStyle(KardsTokens.accent())
                    }
                    .padding(.vertical, 4)
                }
            }

            Divider().overlay(KardsTokens.hairline)

            HStack(spacing: 8) {
                TextField("Ajout libre", text: $manualName)
                    .textFieldStyle(.roundedBorder)
                TextField("Cote €", text: $manualQuoteText)
                    .keyboardType(.decimalPad)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 82)
                Button {
                    let price = Double(manualQuoteText.replacingOccurrences(of: ",", with: ".")) ?? 0
                    guard !manualName.isEmpty, price > 0 else { return }
                    lines.append(LotLine(name: manualName, setName: "Lot brocante", cardId: nil, imageURL: nil, marketPriceEUR: price))
                    manualName = ""
                    manualQuoteText = ""
                    Haptics.impact(.light)
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Ajouter")
                .buttonStyle(KardsProminentStyle())
            }
        }
        .kardsCard()
    }

    private var lotLinesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Cartes du lot")
                    .font(KardsFont.sectionTitle)
                Spacer()
                Button("Vider") { lines.removeAll() }
                    .font(.footnote)
                    .foregroundStyle(KardsTokens.loss)
            }

            ForEach($lines) { $line in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(line.name).font(.footnote.bold()).lineLimit(1)
                        Text(line.setName).font(.caption).foregroundStyle(KardsTokens.textSecondary).lineLimit(1)
                    }
                    Spacer()
                    TextField("€", value: $line.marketPriceEUR, format: .number)
                        .keyboardType(.decimalPad)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 66)
                    Stepper("\(line.quantity)×", value: $line.quantity, in: 1...99)
                        .labelsHidden()
                    Text("\(line.quantity)×")
                        .font(.footnote.bold())
                        .monospacedDigit()
                }
            }

            Toggle("Ajouter en Perso (Collection PC) au lieu de Pro", isOn: $targetPersonal)
                .font(.footnote)

            Button {
                saveLotToStock(atPercent: 0.65)
            } label: {
                Label("Valider l'achat à 65 % → Ajouter au stock", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(KardsProminentStyle())
            .tint(KardsTokens.gain)

            if let savedBanner {
                Text(savedBanner)
                    .font(KardsFont.caption)
                    .foregroundStyle(KardsTokens.gain)
            }
        }
        .kardsCard()
    }

    private func tierPill(label: String, percent: Double, tint: Color) -> some View {
        let tier = offerTier(percent: percent)
        return VStack(spacing: 3) {
            Text(label)
                .kardsFont(10, weight: .semibold)
                .foregroundStyle(KardsTokens.textSecondary)
            Text(tier.buyPrice.formattedEUR())
                .font(.subheadline.bold())
                .monospacedDigit()
                .foregroundStyle(tint)
            Text("Net +\(tier.netAfterURSSAF.formattedEUR())")
                .kardsFont(9, weight: .medium)
                .monospacedDigit()
                .foregroundStyle(KardsTokens.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(KardsTokens.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
    }

    private func addCandidate(_ card: MatchedCardCandidate) {
        let line = LotLine(
            name: card.name,
            setName: card.setName,
            cardId: card.id,
            imageURL: card.imageURL,
            marketPriceEUR: card.estimatedEUR > 0 ? card.estimatedEUR : 10.0
        )
        lines.append(line)
        searchQuery = ""
        searchResults = []
        Haptics.impact(.light)

        Task {
            let enriched = await CardMatcherService(tcgdex: container.tcgdexService).enrichWithLivePrice(card)
            if enriched.estimatedEUR > 0,
               let idx = lines.firstIndex(where: { $0.id == line.id }) {
                lines[idx].marketPriceEUR = enriched.estimatedEUR
            }
        }
    }

    private func saveLotToStock(atPercent pct: Double) {
        let count = lines.count
        for line in lines {
            let item = StockItem(
                stockBucket: .binderFR,
                itemType: .singleCard,
                apiCardId: line.cardId,
                name: line.name,
                setName: line.setName,
                imageURLString: line.imageURL,
                language: .fr,
                condition: .nearMint,
                quantity: line.quantity,
                purchasePriceUnit: (line.marketPriceEUR * pct * 100).rounded() / 100,
                purchaseSource: "Rachat Lot Express",
                marketQuoteUnit: line.marketPriceEUR
            )
            item.isPersonal = targetPersonal
            modelContext.insert(item)
        }
        KardsPersistence.save(modelContext)
        savedBanner = "\(count) références ajoutées (\(targetPersonal ? "Perso PC" : "Pro Revente")) !"
        lines.removeAll()
        Haptics.notification(.success)
    }
}
