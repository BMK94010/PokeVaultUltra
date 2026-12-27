import Foundation
import Observation

@Observable
@MainActor
final class QGDashboardViewModel {
    var selectedTimeframe: ChartTimeframe = .oneMonth

    func portfolioValue(items: [StockItem]) -> Double {
        items.reduce(0) { $0 + $1.totalMarketValue }
    }

    func portfolioCost(items: [StockItem]) -> Double {
        items.reduce(0) { $0 + $1.totalPurchaseCost }
    }

    func unrealizedProfit(items: [StockItem]) -> Double {
        portfolioValue(items: items) - portfolioCost(items: items)
    }

    func unrealizedProfitPercent(items: [StockItem]) -> Double {
        let cost = portfolioCost(items: items)
        guard cost > 0 else { return 0 }
        return (unrealizedProfit(items: items) / cost) * 100.0
    }

    func filteredSnapshots(_ snapshots: [PriceSnapshot]) -> [PriceSnapshot] {
        let globals = snapshots
            .filter(\.isGlobalPortfolio)
            .sorted { $0.date < $1.date }
        guard let start = selectedTimeframe.startDate else { return globals }
        return globals.filter { $0.date >= start }
    }
}
