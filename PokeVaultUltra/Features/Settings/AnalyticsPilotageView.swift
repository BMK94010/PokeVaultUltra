import SwiftUI
import SwiftData
import Charts

struct AnalyticsPilotageView: View {
    @Environment(AppContainer.self) private var container
    @Query private var items: [StockItem]
    @Query private var sales: [SaleRecord]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Value by bucket chart
                VStack(alignment: .leading, spacing: 10) {
                    Text("Répartition par Stock")
                        .font(KardsFont.cardTitle)
                    Chart(StockBucket.allCases) { bucket in
                        let val = items.filter { $0.stockBucket == bucket }.reduce(0.0) { $0 + $1.totalMarketValue }
                        BarMark(
                            x: .value("Stock", bucket.shortLabel),
                            y: .value("Valeur (€)", val)
                        )
                        .foregroundStyle(KardsTokens.accent())
                        .cornerRadius(6)
                    }
                    .frame(height: 180)
                }
                .kardsCard()

                // Sales by channel chart
                VStack(alignment: .leading, spacing: 10) {
                    Text("Chiffre d'affaires par Canal")
                        .font(KardsFont.cardTitle)
                    Chart(SaleChannel.allCases) { channel in
                        let rev = sales.filter { $0.channel == channel }.reduce(0.0) { $0 + $1.grossAmountEUR }
                        BarMark(
                            x: .value("Canal", channel.label),
                            y: .value("CA (€)", rev)
                        )
                        .foregroundStyle(channel.badgeColor)
                        .cornerRadius(6)
                    }
                    .frame(height: 180)
                }
                .kardsCard()

                // Dormant stock radar
                let dormant = items.filter(\.isDormant).sorted { $0.purchaseDate < $1.purchaseDate }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Radar Stock Dormant (> 30 jours) : \(dormant.count)")
                        .font(KardsFont.cardTitle)
                    if dormant.isEmpty {
                        Text("Aucun stock dormant détecté.")
                            .font(KardsFont.caption)
                            .foregroundStyle(KardsTokens.textSecondary)
                    } else {
                        ForEach(dormant.prefix(8)) { item in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(item.name).font(KardsFont.caption)
                                    Text("\(item.purchaseDate.daysSince()) jours en stock")
                                        .font(KardsFont.micro)
                                        .foregroundStyle(KardsTokens.warning)
                                }
                                Spacer()
                                Text("Décote suggérée : -10 %")
                                    .font(KardsFont.micro)
                                    .foregroundStyle(KardsTokens.textSecondary)
                            }
                        }
                    }
                }
                .kardsCard()
            }
            .padding()
        }
        .background(KardsTokens.canvas)
        .navigationTitle("Analytics & Pilotage")
    }
}
