import SwiftUI

struct MultiStockSummaryStrip: View {
    let items: [StockItem]
    let onSelectBucket: (StockBucket?) -> Void

    private struct BucketBlock: Identifiable {
        let id: String
        let title: String
        let value: Double
        let count: Int
        let bucket: StockBucket?
        let icon: String
        let tint: Color
    }

    private var blocks: [BucketBlock] {
        var frVal = 0.0, frCnt = 0
        var krVal = 0.0, krCnt = 0
        var sealedVal = 0.0, sealedCnt = 0
        var totalVal = 0.0, totalCnt = 0

        for item in items {
            let val = item.totalMarketValue
            let qty = item.quantity
            totalVal += val
            totalCnt += qty
            switch item.stockBucket {
            case .binderFR:
                frVal += val; frCnt += qty
            case .binderKR:
                krVal += val; krCnt += qty
            case .sealedFR:
                sealedVal += val; sealedCnt += qty
            default:
                break
            }
        }

        return [
            BucketBlock(id: "fr", title: "Classeur FR", value: frVal, count: frCnt, bucket: .binderFR, icon: StockBucket.binderFR.icon, tint: PVTheme.accentPrimary),
            BucketBlock(id: "kr", title: "Coréen", value: krVal, count: krCnt, bucket: .binderKR, icon: StockBucket.binderKR.icon, tint: PVTheme.accentViolet),
            BucketBlock(id: "sealed", title: "Scellé FR", value: sealedVal, count: sealedCnt, bucket: .sealedFR, icon: StockBucket.sealedFR.icon, tint: PVTheme.warning),
            BucketBlock(id: "total", title: "Total", value: totalVal, count: totalCnt, bucket: nil, icon: "square.stack.3d.up.fill", tint: PVTheme.positive)
        ]
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(blocks) { block in
                Button {
                    onSelectBucket(block.bucket)
                    Haptics.selection()
                } label: {
                    MetricCard(
                        title: "\(block.title) · \(block.count)",
                        value: block.value.formattedEUR(),
                        icon: block.icon,
                        iconTint: block.tint
                    )
                }
                .buttonStyle(PVScaleButtonStyle())
            }
        }
    }
}
