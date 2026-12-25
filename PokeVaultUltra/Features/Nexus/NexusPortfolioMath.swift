import SwiftUI

enum NexusRange: String, CaseIterable, Identifiable {
    case week, month, quarter, all
    var id: String { rawValue }
    var label: String {
        switch self {
        case .week: return "7 j"
        case .month: return "1 mois"
        case .quarter: return "3 mois"
        case .all: return "Tout"
        }
    }
    var start: Date? {
        let days: Double? = switch self {
        case .week: 7
        case .month: 30
        case .quarter: 90
        case .all: nil
        }
        return days.map { Date().addingTimeInterval(-$0 * 86_400) }
    }
}

struct NexusPoint: Identifiable {
    let date: Date
    let value: Double
    var id: Date { date }
}

struct NexusMover: Identifiable {
    let item: StockItem
    let percent: Double
    var id: UUID { item.id }
}

struct NexusSlice: Identifiable {
    let label: String
    let value: Double
    let tint: Color
    var id: String { label }
}

/// Pure portfolio maths for the Portefeuille screen.
enum NexusPortfolioMath {
    static func curve(_ snapshots: [PriceSnapshot], range: NexusRange) -> [NexusPoint] {
        snapshots
            .filter { snapshot in snapshot.isGlobalPortfolio && (range.start.map { snapshot.date >= $0 } ?? true) }
            .map { NexusPoint(date: $0.date, value: $0.valueEUR) }
    }

    /// Biggest moves between the two latest quotes of each holding, gains and losses mixed.
    static func movers(_ items: [StockItem], limit: Int = 8) -> [NexusMover] {
        items.compactMap { item -> NexusMover? in
            let history = (item.priceHistory ?? []).sorted { $0.date < $1.date }
            guard history.count >= 2 else { return nil }
            let previous = history[history.count - 2].valueEUR
            let latest = history[history.count - 1].valueEUR
            guard previous > 0, latest != previous else { return nil }
            return NexusMover(item: item, percent: (latest - previous) / previous * 100)
        }
        .sorted { abs($0.percent) > abs($1.percent) }
        .prefix(limit)
        .map { $0 }
    }

    static func allocation(_ items: [StockItem]) -> [NexusSlice] {
        func value(_ include: (StockItem) -> Bool) -> Double {
            items.filter(include).reduce(0) { $0 + $1.totalMarketValue }
        }
        let slices = [
            NexusSlice(label: "Cartes FR", value: value { $0.itemType == .singleCard && $0.language != .jp }, tint: KardsTokens.info),
            NexusSlice(label: "Cartes JP", value: value { $0.itemType == .singleCard && $0.language == .jp }, tint: KardsTokens.loss),
            NexusSlice(label: "Scellé", value: value { $0.itemType == .sealedProduct }, tint: KardsTokens.warning),
            NexusSlice(label: "Gradé", value: value { $0.itemType == .gradedCard }, tint: KardsTokens.studio)
        ]
        return slices.filter { $0.value > 0 }
    }
}
