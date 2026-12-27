import Foundation
import Observation

/// Everything the Vinted hub derived lists depend on. A change rebuilds `VintedHubCache` once.
struct VintedHubCacheKey: Equatable {
    var workspace: WorkspaceScope
    var staleDays: Int
    var urssafRatePercent: Double
    var dailyCap: Int
    var itemCount: Int
    var saleCount: Int
    var parcelCount: Int
    var revision: Int
    var latestItemUpdate: Date? = nil
    /// Minutes since reference date: time-based lists (relances, mois/année en cours) refresh on the next render.
    var referenceMinute: Int = 0
}

/// Bumps `revision` when a model property read while building a cache changes
/// (SwiftData models are `Observable`), so edits to existing items also refresh the cache.
@MainActor
@Observable
final class VintedHubCacheInvalidator {
    private(set) var revision = 0
    @ObservationIgnored private var isStale = false

    func track<T>(_ build: () -> T) -> T {
        isStale = false
        return withObservationTracking(build) { [weak self] in
            Task { @MainActor in self?.invalidate() }
        }
    }

    private func invalidate() {
        guard !isStale else { return }
        isStale = true
        revision &+= 1
    }
}

/// Vinted hub lists computed once per data change instead of on every `body` evaluation.
struct VintedHubCache {
    private(set) var online: [StockItem] = []
    private(set) var toPublish: [StockItem] = []
    private(set) var stale: [StockItem] = []
    private(set) var doubleSale: [StockItem] = []
    private(set) var snapshot: VintedDressingSnapshot = .empty
    private(set) var lifecycleCount = 0

    private(set) var visibleOnline: [StockItem] = []
    private(set) var visibleToPublish: [StockItem] = []
    private(set) var visibleStale: [StockItem] = []
    private var searchKeys: [ObjectIdentifier: String] = [:]

    static func build(
        items: [StockItem],
        sales: [SaleRecord],
        parcels: [Parcel],
        key: VintedHubCacheKey,
        now: Date = Date()
    ) -> VintedHubCache {
        var cache = VintedHubCache()
        cache.online = VintedDressingStats.onlineItems(items: items, workspace: key.workspace)
        cache.toPublish = VintedDressingStats.toPublishItems(items: items, workspace: key.workspace)
        cache.stale = VintedDressingStats.staleItems(fromOnline: cache.online, thresholdDays: key.staleDays, now: now)
        cache.doubleSale = VintedDressingStats.doubleSaleItems(items: items, workspace: key.workspace)
        cache.snapshot = VintedDressingStats.snapshot(
            online: cache.online,
            toPublish: cache.toPublish,
            stale: cache.stale,
            doubleSale: cache.doubleSale,
            sales: sales,
            parcels: parcels,
            workspace: key.workspace,
            now: now
        )
        cache.lifecycleCount = VintedLifecycleEngine.evaluate(
            items: items,
            workspace: key.workspace,
            urssafRatePercent: key.urssafRatePercent,
            dailyCap: key.dailyCap,
            now: now
        ).count
        for item in cache.online + cache.toPublish {
            cache.searchKeys[ObjectIdentifier(item)] = Self.searchKey(for: item)
        }
        cache.applySearch("")
        return cache
    }

    static func searchKey(for item: StockItem) -> String {
        "\(item.name) \(item.setName) \(item.cardNumber ?? "") \(item.storageLocation)".normalizedForSearch
    }

    mutating func applySearch(_ rawQuery: String) {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines).normalizedForSearch
        visibleOnline = filter(online, query: query)
        visibleToPublish = filter(toPublish, query: query)
        visibleStale = filter(stale, query: query)
    }

    private func filter(_ list: [StockItem], query: String) -> [StockItem] {
        guard !query.isEmpty else { return list }
        return list.filter { searchKeys[ObjectIdentifier($0)]?.contains(query) == true }
    }
}

/// Stats tab data, only built while the tab is displayed.
struct VintedHubStatsCache {
    let analytics: VintedAnalyticsSummary
    let dressingCSV: String
}
