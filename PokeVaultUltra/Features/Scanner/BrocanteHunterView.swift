import SwiftUI
import SwiftData

struct BrocanteHunterView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    @Query private var items: [StockItem]

    @State private var query: String = ""
    @State private var customQuoteEUR: Double = 50
    @State private var askingPriceEUR: Double = 30
    @State private var packagingCostEUR: Double = 0.50
    @State private var selectedName: String = "Achat Brocante"
    @State private var savedBanner: String?
    @State private var localMatches: [StockItem] = []
    @State private var catalogMatches: [MatchedCardCandidate] = []
    @State private var stockIndex = StockSearchIndex()

    private var urssafCostEUR: Double {
        customQuoteEUR * (container.effectiveTaxRatePercent / 100.0)
    }

    private var estimatedNetProfitEUR: Double {
        customQuoteEUR - askingPriceEUR - urssafCostEUR - packagingCostEUR
    }

    private var netMarginPercent: Double {
        guard askingPriceEUR > 0 else { return 0 }
        return (estimatedNetProfitEUR / askingPriceEUR) * 100.0
    }

    private var verdict: (label: String, color: Color, icon: String) {
        if netMarginPercent >= 35 {
            return ("TRÈS BONNE AFFAIRE", KardsTokens.gain, "checkmark.seal.fill")
        } else if netMarginPercent >= 15 {
            return ("AFFAIRE CORRECTE", KardsTokens.warning, "hand.thumbsup.fill")
        } else {
            return ("TROP CHER", KardsTokens.loss, "xmark.octagon.fill")
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Traffic light verdict card
                    VStack(spacing: 8) {
                        Label(verdict.label, systemImage: verdict.icon)
                            .font(.footnote.bold())
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .foregroundStyle(KardsTokens.onAccent)
                            .background(verdict.color)
                            .clipShape(Capsule())

                        Text(estimatedNetProfitEUR.formattedSignedEUR())
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .kardsFont(44, weight: .black, design: .rounded)
                            .foregroundStyle(verdict.color)
                            .contentTransition(.numericText())
                            .currencyStyle()

                        Text("Net après URSSAF (\(String(format: "%.1f", container.effectiveTaxRatePercent)) %) et emballage · marge \(String(format: "%.0f", netMarginPercent)) %")
                            .font(KardsFont.micro)
                            .foregroundStyle(KardsTokens.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .kardsCard(.hero, padding: KardsMetrics.s5)

                    // Inputs
                    VStack(spacing: 12) {
                        HStack {
                            Text("Cote marché (€)")
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Spacer()
                            TextField("50", value: $customQuoteEUR, format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 110)
                        }
                        HStack {
                            Text("Prix demandé vendeur (€)")
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Spacer()
                            TextField("30", value: $askingPriceEUR, format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 110)
                        }
                        HStack {
                            Text("Fournitures / port (€)")
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Spacer()
                            TextField("0,50", value: $packagingCostEUR, format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 110)
                        }
                    }
                    .kardsCard()

                    // 1-tap buy & add to stock
                    Button {
                        let newItem = StockItem(
                            stockBucket: .binderFR,
                            itemType: .singleCard,
                            name: selectedName,
                            setName: "Brocante",
                            language: .fr,
                            condition: .nearMint,
                            quantity: 1,
                            purchasePriceUnit: askingPriceEUR,
                            targetSalePriceUnit: customQuoteEUR,
                            marketQuoteUnit: customQuoteEUR
                        )
                        modelContext.insert(newItem)
                        KardsPersistence.save(modelContext)
                        savedBanner = "\(selectedName) ajouté en stock (PRU \(askingPriceEUR.formattedEUR())) !"
                        Haptics.notification(.success)
                    } label: {
                        Label("Acheter et ajouter au stock · \(askingPriceEUR.formattedEUR())", systemImage: "cart.badge.plus")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .foregroundStyle(KardsTokens.onAccent)
                            .background(KardsTokens.accent())
                            .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
                    }
                    .buttonStyle(KardsPressStyle())

                    if let savedBanner {
                        Text(savedBanner)
                            .font(KardsFont.caption)
                            .foregroundStyle(KardsTokens.gain)
                    }

                    if !localMatches.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Cotes dans ton stock local")
                                .font(KardsFont.caption)
                                .foregroundStyle(KardsTokens.textSecondary)
                            ForEach(localMatches) { item in
                                Button {
                                    selectedName = item.name
                                    customQuoteEUR = item.effectiveValuationUnit
                                    Haptics.selection()
                                } label: {
                                    HStack {
                                        Text("\(item.name) (\(item.setName))").font(KardsFont.caption)
                                        Spacer()
                                        Text(item.effectiveValuationUnit.formattedEUR())
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.75)
                                            .font(KardsFont.caption)
                                            .foregroundStyle(KardsTokens.accent())
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .kardsCard()
                    }

                    if !PriorityBlocksCatalog.shared.isReady && !query.trimmingCharacters(in: .whitespaces).isEmpty {
                        ProgressView("Chargement du catalogue hors ligne…")
                            .tint(KardsTokens.accent())
                            .frame(maxWidth: .infinity)
                            .kardsCard()
                    } else if !catalogMatches.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Catalogue hors ligne")
                                .font(KardsFont.caption)
                                .foregroundStyle(KardsTokens.textSecondary)
                            ForEach(catalogMatches) { cand in
                                Button {
                                    selectedName = cand.name
                                    Haptics.selection()
                                    Task {
                                        let matcher = CardMatcherService(tcgdex: container.tcgdexService)
                                        let enriched = await matcher.enrichWithLivePrice(cand)
                                        if enriched.estimatedEUR > 0 {
                                            customQuoteEUR = enriched.estimatedEUR
                                        }
                                    }
                                } label: {
                                    HStack {
                                        Text("\(cand.name) · #\(cand.cardNumber ?? "")").font(KardsFont.caption)
                                        Spacer()
                                        Text(cand.setName).font(KardsFont.micro).foregroundStyle(KardsTokens.textSecondary)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .kardsCard()
                    }
                }
                .padding()
            }
            .background(KardsBackdrop())
            .searchable(text: $query, prompt: "Chercher une carte")
            .task { await PriorityBlocksCatalog.shared.load() }
            .autocorrectionDisabled()
            .task(id: "\(query)|\(items.count)") { await refreshMatches() }
            .navigationTitle("Chasse en brocante")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
        }
    }

    private func refreshMatches() async {
        let raw = query
        let q = raw.normalizedForSearch
        localMatches = []
        catalogMatches = []
        guard !q.isEmpty else { return }
        do {
            try await Task.sleep(for: .milliseconds(180))
        } catch {
            return
        }
        localMatches = stockIndex.matches(normalizedQuery: q, in: items, limit: 4)
        let found = await Task.detached(priority: .userInitiated) {
            PriorityBlocksCatalog.shared.search(query: raw, limit: 5)
        }.value
        guard !Task.isCancelled else { return }
        catalogMatches = found
    }
}
