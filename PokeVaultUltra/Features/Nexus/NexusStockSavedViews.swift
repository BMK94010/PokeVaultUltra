import Foundation

/// A named combination of filter, sort, layout and search text for the Stock tab.
struct NexusStockSavedView: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var filterRaw: String
    var sortRaw: String
    var layoutRaw: String
    var query: String
}

enum NexusStockSavedViews {
    static let storageKey = "kards.stock.savedViews"
    static let limit = 8

    static func decode(_ raw: String) -> [NexusStockSavedView] {
        guard let data = raw.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([NexusStockSavedView].self, from: data)) ?? []
    }

    static func encode(_ views: [NexusStockSavedView]) -> String {
        guard let data = try? JSONEncoder().encode(views) else { return "[]" }
        return String(data: data, encoding: .utf8) ?? "[]"
    }

    /// Saving under an existing name replaces that view; the oldest view is dropped past `limit`.
    static func adding(_ view: NexusStockSavedView, to views: [NexusStockSavedView]) -> [NexusStockSavedView] {
        let name = view.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return views }
        var saved = view
        saved.name = name
        var result = views.filter { $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) != .orderedSame }
        result.append(saved)
        return Array(result.suffix(limit))
    }
}
