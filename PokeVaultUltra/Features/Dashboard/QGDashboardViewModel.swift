import Foundation
import Observation

@Observable
@MainActor
final class QGDashboardViewModel {
    var selectedTimeframe: ChartTimeframe = .oneMonth

    struct PortfolioTotals {
        var value: Double = 0
        var cost: Double = 0
        var frValue: Double = 0
        var jpValue: Double = 0
        var quantity: Int = 0

        var profit: Double { value - cost }
        var profitPercent: Double { cost > 0 ? profit / cost * 100.0 : 0 }
    }

    /// Single pass over the scoped items: value, cost and language split for the hero card.
    func portfolioTotals(items: [StockItem]) -> PortfolioTotals {
        var totals = PortfolioTotals()
        for item in items {
            let value = item.totalMarketValue
            totals.value += value
            totals.cost += item.totalPurchaseCost
            totals.quantity += item.quantity
            switch item.language {
            case .fr: totals.frValue += value
            case .jp: totals.jpValue += value
            default: break
            }
        }
        return totals
    }

    func bucketValue(_ bucket: StockBucket, items: [StockItem]) -> Double {
        items.filter { $0.stockBucket == bucket }.reduce(0) { $0 + $1.totalMarketValue }
    }

    func bucketCount(_ bucket: StockBucket, items: [StockItem]) -> Int {
        items.filter { $0.stockBucket == bucket }.reduce(0) { $0 + $1.quantity }
    }

    /// `snapshots` comes from a query already restricted to global snapshots and sorted by date.
    func filteredSnapshots(_ snapshots: [PriceSnapshot]) -> [PriceSnapshot] {
        guard let start = selectedTimeframe.startDate else { return snapshots }
        let firstIndex = snapshots.firstIndex { $0.date >= start } ?? snapshots.endIndex
        return Array(snapshots[firstIndex...])
    }
}
