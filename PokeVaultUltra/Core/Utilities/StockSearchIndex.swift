import Foundation
import SwiftData

/// Cache des noms et sets de stock déjà normalisés, pour ne pas refaire le pliage Unicode à chaque recherche.
final class StockSearchIndex {
    private struct Entry {
        let name: String
        let setName: String
        let normalizedName: String
        let normalizedSetName: String
    }

    private var entries: [PersistentIdentifier: Entry] = [:]

    func matches(normalizedQuery q: String, in items: [StockItem], limit: Int) -> [StockItem] {
        guard !q.isEmpty, limit > 0 else { return [] }
        pruneIfNeeded(liveItems: items)
        var result: [StockItem] = []
        for item in items {
            let entry = entry(for: item)
            if entry.normalizedName.contains(q) || entry.normalizedSetName.contains(q) {
                result.append(item)
                if result.count == limit { break }
            }
        }
        return result
    }

    private func entry(for item: StockItem) -> Entry {
        let id = item.persistentModelID
        if let cached = entries[id], cached.name == item.name, cached.setName == item.setName {
            return cached
        }
        let fresh = Entry(
            name: item.name,
            setName: item.setName,
            normalizedName: item.name.normalizedForSearch,
            normalizedSetName: item.setName.normalizedForSearch
        )
        entries[id] = fresh
        return fresh
    }

    private func pruneIfNeeded(liveItems items: [StockItem]) {
        guard entries.count > items.count else { return }
        let live = Set(items.map(\.persistentModelID))
        entries = entries.filter { live.contains($0.key) }
    }
}
