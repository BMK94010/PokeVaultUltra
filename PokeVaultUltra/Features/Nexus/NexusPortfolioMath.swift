import SwiftUI
import SwiftData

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
            guard let quotes = lastTwoQuotes(item.priceHistory ?? []),
                  quotes.previous > 0, quotes.latest != quotes.previous else { return nil }
            return NexusMover(item: item, percent: (quotes.latest - quotes.previous) / quotes.previous * 100)
        }
        .sorted { abs($0.percent) > abs($1.percent) }
        .prefix(limit)
        .map { $0 }
    }

    /// Previous and latest quote of one holding, found in a single pass instead of sorting its history.
    static func lastTwoQuotes(_ history: [PriceSnapshot]) -> (previous: Double, latest: Double)? {
        var latest: PriceSnapshot?
        var previous: PriceSnapshot?
        for snapshot in history {
            if let current = latest, snapshot.date < current.date {
                if previous.map({ snapshot.date >= $0.date }) ?? true { previous = snapshot }
            } else {
                previous = latest
                latest = snapshot
            }
        }
        guard let previous, let latest else { return nil }
        return (previous.valueEUR, latest.valueEUR)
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

/// Store-side filters for Accueil, so SwiftData only returns what the screen shows.
enum NexusPortfolioQueries {
    static let activityLimit = 8

    static func held(_ workspace: WorkspaceScope) -> Predicate<StockItem> {
        switch workspace {
        case .all: return #Predicate<StockItem> { $0.quantity > 0 }
        case .pro: return #Predicate<StockItem> { $0.quantity > 0 && $0.isPersonal == false }
        case .perso: return #Predicate<StockItem> { $0.quantity > 0 && $0.isPersonal == true }
        }
    }

    static func recentItems(_ workspace: WorkspaceScope) -> FetchDescriptor<StockItem> {
        let predicate: Predicate<StockItem>?
        switch workspace {
        case .all: predicate = nil
        case .pro: predicate = #Predicate<StockItem> { $0.isPersonal == false }
        case .perso: predicate = #Predicate<StockItem> { $0.isPersonal == true }
        }
        var descriptor = FetchDescriptor(predicate: predicate, sortBy: [SortDescriptor(\StockItem.createdAt, order: .reverse)])
        descriptor.fetchLimit = activityLimit
        return descriptor
    }

    static func recentSales(_ workspace: WorkspaceScope) -> FetchDescriptor<SaleRecord> {
        let predicate: Predicate<SaleRecord>?
        switch workspace {
        case .all: predicate = nil
        case .pro: predicate = #Predicate<SaleRecord> { $0.isPersonal == false }
        case .perso: predicate = #Predicate<SaleRecord> { $0.isPersonal == true }
        }
        var descriptor = FetchDescriptor(predicate: predicate, sortBy: [SortDescriptor(\SaleRecord.date, order: .reverse)])
        descriptor.fetchLimit = activityLimit
        return descriptor
    }
}

/// Everything Accueil derives from the held stock, computed once per data change instead of on every body pass.
struct NexusPortfolioSummary {
    struct Key: Hashable {
        let workspace: WorkspaceScope
        let holdings: Int
        let failedPhotos: Int
        /// Observed, so the key is rebuilt (and `lastGmailSync` re-read) when an import ends.
        let gmailSyncing: Bool
        let lastGmailSync: Date?
    }

    static let feedKinds: Set<NexusTask.Kind> = [.requote, .gmail, .devinRetry]

    let value: Double
    let cost: Double
    let movers: [NexusMover]
    let slices: [NexusSlice]
    let top: [StockItem]
    let tasks: [NexusTask]

    init(held: [StockItem], failedPhotos: Int, lastGmailSync: Date?, workspace: WorkspaceScope) {
        value = held.reduce(0) { $0 + $1.totalMarketValue }
        cost = held.reduce(0) { $0 + $1.totalPurchaseCost }
        movers = NexusPortfolioMath.movers(held)
        slices = NexusPortfolioMath.allocation(held)
        top = Array(held.sorted { $0.totalMarketValue > $1.totalMarketValue }.prefix(6))
        tasks = NexusFeedEngine.tasks(items: held, parcels: [], sales: [], failedPhotos: failedPhotos,
                                      lastGmailSync: lastGmailSync, workspace: workspace)
            .filter { Self.feedKinds.contains($0.kind) }
    }

    /// Cheap scalar signature of the fields the summary reads; a new quote always bumps `lastQuoteUpdate`.
    static func fingerprint(_ items: [StockItem]) -> Int {
        var hasher = Hasher()
        hasher.combine(items.count)
        for item in items {
            hasher.combine(item.id)
            hasher.combine(item.updatedAt)
            hasher.combine(item.quantity)
            hasher.combine(item.marketQuoteUnit)
            hasher.combine(item.targetSalePriceUnit)
            hasher.combine(item.purchasePriceUnit)
            hasher.combine(item.lastQuoteUpdate)
            hasher.combine(item.isManualPriceOverride)
            hasher.combine(item.isListedOnVinted)
            hasher.combine(item.isListedOnCardmarket)
            hasher.combine(item.itemTypeRaw)
            hasher.combine(item.languageRaw)
        }
        return hasher.finalize()
    }
}
