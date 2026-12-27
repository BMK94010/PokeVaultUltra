import SwiftUI
import SwiftData
import Charts

struct AnalyticsPilotageView: View {
    @Environment(AppContainer.self) private var container
    @Query private var items: [StockItem]
    @Query private var sales: [SaleRecord]

    var body: some View {
        let summary = PilotageSummary(items: items, sales: sales)
        ScrollView {
            VStack(spacing: 16) {
                // Value by bucket chart
                VStack(alignment: .leading, spacing: 10) {
                    Text("Répartition par Stock")
                        .font(KardsFont.cardTitle)
                    Chart(StockBucket.activeCases) { bucket in
                        let val = summary.valueByBucket[bucket, default: 0]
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
                        let rev = summary.revenueByChannel[channel, default: 0]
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
                VStack(alignment: .leading, spacing: 8) {
                    Text("Radar Stock Dormant (> 30 jours) : \(summary.dormantCount)")
                        .font(KardsFont.cardTitle)
                    if summary.oldestDormant.isEmpty {
                        Text("Aucun stock dormant détecté.")
                            .font(KardsFont.caption)
                            .foregroundStyle(KardsTokens.textSecondary)
                    } else {
                        ForEach(summary.oldestDormant) { item in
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
        .background(KardsBackdrop())
        .navigationTitle("Pilotage")
    }
}

private struct PilotageSummary {
    static let dormantDisplayLimit = 8

    private(set) var valueByBucket: [StockBucket: Double] = [:]
    private(set) var revenueByChannel: [SaleChannel: Double] = [:]
    private(set) var dormantCount = 0
    private(set) var oldestDormant: [StockItem] = []

    init(items: [StockItem], sales: [SaleRecord]) {
        for item in items {
            valueByBucket[item.stockBucket, default: 0] += item.totalMarketValue
            guard item.isDormant else { continue }
            dormantCount += 1
            insertIfAmongOldest(item)
        }
        for sale in sales {
            revenueByChannel[sale.channel, default: 0] += sale.grossAmountEUR
        }
    }

    private mutating func insertIfAmongOldest(_ item: StockItem) {
        let limit = Self.dormantDisplayLimit
        if oldestDormant.count == limit,
           let newest = oldestDormant.last,
           item.purchaseDate >= newest.purchaseDate {
            return
        }
        let index = oldestDormant.firstIndex { item.purchaseDate < $0.purchaseDate } ?? oldestDormant.count
        oldestDormant.insert(item, at: index)
        if oldestDormant.count > limit { oldestDormant.removeLast() }
    }
}
