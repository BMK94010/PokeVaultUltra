import SwiftUI

struct MultiStockSummaryStrip: View {
    let items: [StockItem]
    let onSelectBucket: (StockBucket?) -> Void

    var body: some View {
        let blocks: [(title: String, value: Double, count: Int, bucket: StockBucket?)] = [
            ("Classeur FR", sum(.binderFR), count(.binderFR), .binderFR),
            ("Coréen", sum(.binderKR), count(.binderKR), .binderKR),
            ("Scellé FR", sum(.sealedFR), count(.sealedFR), .sealedFR),
            ("Total", items.reduce(0) { $0 + $1.totalMarketValue }, items.reduce(0) { $0 + $1.quantity }, nil)
        ]

        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            ForEach(blocks, id: \.title) { block in
                Button {
                    onSelectBucket(block.bucket)
                    Haptics.selection()
                } label: {
                    MetricCard(
                        title: "\(block.title) (\(block.count))",
                        value: block.value.formattedEUR(),
                        icon: block.bucket?.icon ?? "square.stack.3d.up.fill"
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func sum(_ bucket: StockBucket) -> Double {
        items.filter { $0.stockBucket == bucket }.reduce(0) { $0 + $1.totalMarketValue }
    }

    private func count(_ bucket: StockBucket) -> Int {
        items.filter { $0.stockBucket == bucket }.reduce(0) { $0 + $1.quantity }
    }
}
