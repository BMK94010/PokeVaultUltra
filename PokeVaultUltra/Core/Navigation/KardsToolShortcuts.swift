import Foundation

/// Favourite and recently used tools, stored as `KardsFeatureCatalog` identifiers.
enum KardsToolShortcuts {
    static let maxFavorites = 8
    static let maxRecents = 4
    static let defaultFavorites = [
        KardsPortalDestination.thermalCropper, .bluetoothPrinter, .photoStudio, .repricing
    ].map(\.rawValue)

    /// Adds the tool at the end of the favourites, or removes it. A full list drops its oldest entry.
    static func toggledFavorite(_ id: String, in favorites: [String]) -> [String] {
        if favorites.contains(id) { return favorites.filter { $0 != id } }
        return Array((favorites + [id]).suffix(maxFavorites))
    }

    static func recorded(_ id: String, in recents: [String]) -> [String] {
        Array(([id] + recents.filter { $0 != id }).prefix(maxRecents))
    }

    /// Known tools only, without duplicates: an identifier from an older version is skipped.
    static func tools(for ids: [String]) -> [KardsPortalToolItem] {
        var seen = Set<String>()
        return ids.compactMap { id in
            guard seen.insert(id).inserted else { return nil }
            return KardsFeatureCatalog.tool(id: id)
        }
    }
}
