import SwiftUI

/// Displays Top 3 Gainers & Top 3 Losers (market quote vs purchase PRU) on the QG Dashboard.
struct TopMoversCard: View {
    let items: [StockItem]

    private var ranked: [(item: StockItem, deltaEUR: Double, deltaPct: Double)] {
        items.compactMap { item in
            guard item.quantity > 0, item.purchasePriceUnit > 0, item.marketQuoteUnit > 0 else { return nil }
            let delta = (item.marketQuoteUnit - item.purchasePriceUnit) * Double(item.quantity)
            let pct = ((item.marketQuoteUnit - item.purchasePriceUnit) / item.purchasePriceUnit) * 100.0
            return (item, delta, pct)
        }
    }

    private var gainers: [(item: StockItem, deltaEUR: Double, deltaPct: Double)] {
        Array(ranked.filter { $0.deltaEUR > 0 }.sorted { $0.deltaEUR > $1.deltaEUR }.prefix(3))
    }

    private var losers: [(item: StockItem, deltaEUR: Double, deltaPct: Double)] {
        Array(ranked.filter { $0.deltaEUR < 0 }.sorted { $0.deltaEUR < $1.deltaEUR }.prefix(3))
    }

    var body: some View {
        if !gainers.isEmpty || !losers.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Top Gainers / Losers", systemImage: "chart.line.uptrend.xyaxis")
                        .font(KardsFont.sectionTitle)
                    Spacer()
                    Text("vs PRU")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(KardsTokens.textSecondary)
                }

                if !gainers.isEmpty {
                    ForEach(gainers, id: \.item.id) { entry in
                        moverRow(entry: entry, positive: true)
                    }
                }

                if !gainers.isEmpty && !losers.isEmpty {
                    Divider().overlay(KardsTokens.hairline)
                }

                if !losers.isEmpty {
                    ForEach(losers, id: \.item.id) { entry in
                        moverRow(entry: entry, positive: false)
                    }
                }
            }
            .kardsCard()
        }
    }

    private func moverRow(entry: (item: StockItem, deltaEUR: Double, deltaPct: Double), positive: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: positive ? "arrow.up.right.circle.fill" : "arrow.down.right.circle.fill")
                .foregroundStyle(positive ? KardsTokens.gain : KardsTokens.loss)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.item.name)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Text(entry.item.setName)
                    .font(.caption2)
                    .foregroundStyle(KardsTokens.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text((positive ? "+" : "") + entry.deltaEUR.formattedEUR())
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(positive ? KardsTokens.gain : KardsTokens.loss)
                Text(String(format: "%+.0f %%", entry.deltaPct))
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(KardsTokens.textSecondary)
            }
        }
    }
}
