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
    @State private var savedBanner: String?

    private var totalMarketValue: Double {
        lines.reduce(0) { $0 + ($1.marketPriceEUR * Double($1.quantity)) }
    }

    private func offerTier(percent: Double) -> (buyPrice: Double, netAfterURSSAF: Double) {
        let buy = (totalMarketValue * percent).rounded()
        let netSale = totalMarketValue * (1.0 - container.urssafRatePercent / 100.0)
        return (buy, netSale - buy)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // Live buyout recommendation card
                    VStack(spacing: 10) {
                        HStack {
                            Text("Cote totale du lot (\(lines.reduce(0) { $0 + $1.quantity }) cartes)")
                                .font(PVTypography.caption)
                                .foregroundStyle(PVTheme.textSecondary)
                            Spacer()
                            Text(totalMarketValue.formattedEUR())
                                .font(.title2.bold())
                                .monospacedDigit()
                                .foregroundStyle(PVTheme.accentSecondary)
                        }

                        HStack(spacing: 8) {
                            tierPill(label: "60 % (Agressif)", percent: 0.60, tint: PVTheme.positive)
                            tierPill(label: "65 % (Cible)", percent: 0.65, tint: PVTheme.accentPrimary)
                            tierPill(label: "70 % (Max)", percent: 0.70, tint: PVTheme.warning)
                        }
                    }
                    .pvCardSurface()

                    // Fast 5-block catalog search
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Ajouter une carte (5 blocs ME · EV · SL · XY · NB)")
                            .font(PVTypography.caption)
                            .foregroundStyle(PVTheme.textSecondary)
                        TextField("Rechercher (ex: Dracaufeu, Pikachu 151…)", text: $searchQuery)
                            .textFieldStyle(.roundedBorder)
                            .onChange(of: searchQuery) { _, q in
                                searchResults = PriorityBlocksCatalog.shared.search(query: q, limit: 6)
                            }

                        ForEach(searchResults) { card in
                            Button {
                                addCandidate(card)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(card.name).font(.caption.bold()).foregroundStyle(PVTheme.textPrimary)
                                        Text("\(card.setName) · #\(card.localId)").font(.caption2).foregroundStyle(PVTheme.textSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: "plus.circle.fill").foregroundStyle(PVTheme.accentPrimary)
                                }
                                .padding(.vertical, 4)
                            }
                        }

                        Divider().overlay(PVTheme.borderSubtle)

                        HStack(spacing: 8) {
                            TextField("Ajout rapide libre", text: $manualName)
                                .textFieldStyle(.roundedBorder)
                            TextField("Cote €", text: $manualQuoteText)
                                .keyboardType(.decimalPad)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 82)
                            Button {
                                let price = Double(manualQuoteText.replacingOccurrences(of: ",", with: ".")) ?? 0
                                guard !manualName.isEmpty, price > 0 else { return }
                                lines.append(LotLine(name: manualName, setName: "Lot brocante", cardId: nil, imageURL: nil, marketPriceEUR: price))
                                manualName = ""; manualQuoteText = ""
                                Haptics.impact(.light)
                            } label: {
                                Image(systemName: "plus")
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                    .pvCardSurface()

                    // Current lot lines
                    if !lines.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Cartes du lot")
                                    .font(PVTypography.sectionTitle)
                                Spacer()
                                Button("Vider") { lines.removeAll() }
                                    .font(.caption)
                                    .foregroundStyle(PVTheme.negative)
                            }

                            ForEach($lines) { $line in
                                HStack(spacing: 8) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(line.name).font(.caption.bold()).lineLimit(1)
                                        Text(line.setName).font(.caption2).foregroundStyle(PVTheme.textSecondary).lineLimit(1)
                                    }
                                    Spacer()
                                    TextField("€", value: $line.marketPriceEUR, format: .number)
                                        .keyboardType(.decimalPad)
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 66)
                                    Stepper("\(line.quantity)×", value: $line.quantity, in: 1...99)
                                        .labelsHidden()
                                    Text("\(line.quantity)×")
                                        .font(.caption.bold())
                                        .monospacedDigit()
                                }
                            }

                            Button {
                                saveLotToStock(atPercent: 0.65)
                            } label: {
                                Label("Valider l'achat à 65 % → Ajouter au stock", systemImage: "checkmark.seal.fill")
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(PVTheme.positive)
                            .padding(.top, 4)

                            if let savedBanner {
                                Text(savedBanner)
                                    .font(PVTypography.caption)
                                    .foregroundStyle(PVTheme.positive)
                            }
                        }
                        .pvCardSurface()
                    }
                }
                .padding()
            }
            .background(PVTheme.bgPrimary)
            .navigationTitle("Rachat de Lot Express")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
        }
    }

    private func tierPill(label: String, percent: Double, tint: Color) -> some View {
        let tier = offerTier(percent: percent)
        return VStack(spacing: 3) {
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(PVTheme.textSecondary)
            Text(tier.buyPrice.formattedEUR())
                .font(.subheadline.bold())
                .monospacedDigit()
                .foregroundStyle(tint)
            Text("Net +\(tier.netAfterURSSAF.formattedEUR())")
                .font(.system(size: 9, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(PVTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(PVTheme.bgElevated)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func addCandidate(_ card: MatchedCardCandidate) {
        let line = LotLine(
            name: card.name,
            setName: card.setName,
            cardId: card.id,
            imageURL: card.imageURL,
            marketPriceEUR: card.marketPriceEUR ?? 10.0
        )
        lines.append(line)
        searchQuery = ""
        searchResults = []
        Haptics.impact(.light)

        // Fetch live price in background and update line automatically
        Task {
            let enriched = await CardMatcherService(tcgdex: container.tcgdexService).enrichWithLivePrice(card)
            if let price = enriched.marketPriceEUR, price > 0,
               let idx = lines.firstIndex(where: { $0.id == line.id }) {
                lines[idx].marketPriceEUR = price
            }
        }
    }

    private func saveLotToStock(atPercent pct: Double) {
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
            modelContext.insert(item)
        }
        try? modelContext.save()
        savedBanner = "\(lines.count) références ajoutées au stock !"
        lines.removeAll()
        Haptics.notification(.success)
    }
}
