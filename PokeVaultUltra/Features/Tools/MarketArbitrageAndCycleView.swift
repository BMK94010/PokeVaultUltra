import SwiftUI
import SwiftData

/// SOTA Market Cycle, Reprint Risk & Arbitrage Radar (0 € local quantitative model)
struct MarketArbitrageAndCycleView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var stockItems: [StockItem]

    struct BlockCycleInsight: Identifiable {
        let id: String
        let blockName: String
        let reprintRisk: String
        let cyclePhase: String
        let tint: Color
        let strategy: String
    }

    private let blockInsights: [BlockCycleInsight] = [
        BlockCycleInsight(
            id: "30th",
            blockName: "30ᵉ Anniversaire (30th / 30th-c)",
            reprintRisk: "Moyen (vagues 2026–2027)",
            cyclePhase: "Hype Lancement",
            tint: KardsTokens.warning,
            strategy: "Revendre les doublons chers vite, garder 1 Master Set + UPC scellé long terme."
        ),
        BlockCycleInsight(
            id: "me",
            blockName: "Méga-Évolution (ME01–ME06)",
            reprintRisk: "Élevé (en rotation Standard)",
            cyclePhase: "Distribution Active",
            tint: KardsTokens.accent(),
            strategy: "Acheter en creux de réimpression, viser les SIR/Alt Art sous-cotées."
        ),
        BlockCycleInsight(
            id: "sv",
            blockName: "Écarlate & Violet (EV01–EV10)",
            reprintRisk: "Faible (fin de cycle)",
            cyclePhase: "Accumulation / Décollage",
            tint: KardsTokens.gain,
            strategy: "Zone optimale d'achat sur 151, Évolutions Prismatiques et SIR phares."
        ),
        BlockCycleInsight(
            id: "sm",
            blockName: "Soleil & Lune (SL1–SL12)",
            reprintRisk: "Nul (Hors Print)",
            cyclePhase: "Haussier Vintage Moderne",
            tint: KardsTokens.gain,
            strategy: "Conserver les Escouades (Tag Team) & GX Alt Art en NM / Gradé."
        ),
        BlockCycleInsight(
            id: "xy-bw",
            blockName: "XY & Noir & Blanc",
            reprintRisk: "Nul (Hors Print)",
            cyclePhase: "Rareté Structurelle",
            tint: KardsTokens.info,
            strategy: "Forte prime sur le Mint/PSA 9-10 ; privilégier l'état impeccable."
        )
    ]

    private var topArbitrageItems: [StockItem] {
        stockItems
            .filter { $0.quantity > 0 && $0.purchasePriceUnit > 0 && $0.marketQuoteUnit > $0.purchasePriceUnit * 1.25 }
            .sorted { (($0.marketQuoteUnit - $0.purchasePriceUnit) / $0.purchasePriceUnit) > (($1.marketQuoteUnit - $1.purchasePriceUnit) / $1.purchasePriceUnit) }
    }

    var body: some View {
        NavigationStack {
            List {
                Group {
                Section("Cycles de Marché & Risque de Reprint (5 Blocs + 30 ans)") {
                    ForEach(blockInsights) { insight in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(insight.blockName)
                                    .font(KardsFont.cardTitle)
                                    .foregroundStyle(KardsTokens.text)
                                Spacer()
                                Text(insight.cyclePhase)
                                    .kardsFont(10, weight: .bold)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(insight.tint.opacity(0.18), in: Capsule())
                                    .foregroundStyle(insight.tint)
                            }
                            Text("Risque Reprint : \(insight.reprintRisk)")
                                .font(KardsFont.caption)
                                .foregroundStyle(KardsTokens.textSecondary)
                            Text(insight.strategy)
                                .font(KardsFont.caption)
                                .foregroundStyle(KardsTokens.text)
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Radar Plus-Values & Arbitrage dans ton Stock (\(topArbitrageItems.count))") {
                    if topArbitrageItems.isEmpty {
                        Text("Ajoute des prix d'achat (PRU) et cotes marché sur tes cartes pour détecter les plus fortes plus-values latentes.")
                            .font(KardsFont.caption)
                            .foregroundStyle(KardsTokens.textSecondary)
                    } else {
                        ForEach(topArbitrageItems.prefix(20)) { item in
                            let roi = ((item.marketQuoteUnit - item.purchasePriceUnit) / item.purchasePriceUnit) * 100
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).font(KardsFont.cardTitle)
                                    Text("PRU \(item.purchasePriceUnit.formattedEUR()) → Cote \(item.marketQuoteUnit.formattedEUR())")
                                        .font(KardsFont.caption)
                                        .foregroundStyle(KardsTokens.textSecondary)
                                }
                                Spacer()
                                Text(String(format: "+%.0f%%", roi))
                                    .font(KardsFont.cardTitle.monospacedDigit())
                                    .foregroundStyle(KardsTokens.gain)
                            }
                        }
                    }
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle("Cycles du marché")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}
