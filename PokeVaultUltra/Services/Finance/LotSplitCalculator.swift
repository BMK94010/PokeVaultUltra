import Foundation

struct LotSplitInputItem: Identifiable, Sendable {
    let id: UUID
    var name: String
    var marketQuoteEUR: Double
    var quantity: Int

    init(id: UUID = UUID(), name: String, marketQuoteEUR: Double, quantity: Int = 1) {
        self.id = id
        self.name = name
        self.marketQuoteEUR = marketQuoteEUR
        self.quantity = max(1, quantity)
    }

    var totalQuoteEUR: Double {
        marketQuoteEUR * Double(quantity)
    }
}

struct LotSplitResultItem: Identifiable, Sendable {
    let id: UUID
    let name: String
    let quantity: Int
    let marketQuoteUnitEUR: Double
    let allocatedPRUUnitEUR: Double
    let weightPercent: Double
}

enum LotSplitCalculator {
    /// Allocates lot cost `C` proportionally to each item's market quote: PRU_i = C * (q_i / sum(q_k)).
    static func split(totalLotCostEUR: Double, items: [LotSplitInputItem]) -> [LotSplitResultItem] {
        guard !items.isEmpty, totalLotCostEUR >= 0 else { return [] }
        let totalQuotes = items.reduce(0.0) { $0 + max(0, $1.totalQuoteEUR) }
        let totalQty = items.reduce(0) { $0 + max(1, $1.quantity) }

        return items.map { item in
            let weight: Double
            if totalQuotes > 0 {
                weight = max(0, item.totalQuoteEUR) / totalQuotes
            } else {
                weight = Double(max(1, item.quantity)) / Double(max(1, totalQty))
            }
            let allocatedTotal = totalLotCostEUR * weight
            let pruUnit = allocatedTotal / Double(max(1, item.quantity))
            return LotSplitResultItem(
                id: item.id,
                name: item.name,
                quantity: item.quantity,
                marketQuoteUnitEUR: item.marketQuoteEUR,
                allocatedPRUUnitEUR: (pruUnit * 100).rounded() / 100,
                weightPercent: weight * 100.0
            )
        }
    }

    /// Computes weighted average PRU when merging duplicates: (q1*p1 + q2*p2) / (q1 + q2).
    static func weightedAveragePRU(q1: Int, p1: Double, q2: Int, p2: Double) -> Double {
        let totalQty = max(0, q1) + max(0, q2)
        guard totalQty > 0 else { return 0 }
        let weighted = (Double(max(0, q1)) * p1 + Double(max(0, q2)) * p2) / Double(totalQty)
        return (weighted * 100).rounded() / 100
    }
}
