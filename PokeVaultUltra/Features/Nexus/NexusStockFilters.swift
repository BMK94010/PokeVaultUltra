import Foundation

enum NexusStockLayout: String, CaseIterable, Identifiable {
    case grid, list, pages

    static let pageSize = 60
    var id: String { rawValue }

    var label: String {
        switch self {
        case .grid: return "Grille"
        case .list: return "Liste"
        case .pages: return "Pages de 9"
        }
    }
}

enum NexusBinderFilter: String, CaseIterable, Identifiable {
    case all, withPhoto, noPhoto, toList, listed, dormant, fr, jp, sealed, graded
    static let dormantDays = 21
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return "Tout"
        case .fr: return "FR"
        case .jp: return "JP"
        case .sealed: return "Scellé"
        case .graded: return "Gradé"
        case .listed: return "En vente"
        case .toList: return "À mettre en vente"
        case .withPhoto: return "Avec photos"
        case .noPhoto: return "Sans photo"
        case .dormant: return "En vente depuis \(Self.dormantDays) j"
        }
    }
    /// True when the result depends on the user's own photos.
    var usesPhotos: Bool { self == .withPhoto || self == .noPhoto || self == .toList }
    var isQuickFilter: Bool { self == .all || self == .withPhoto || self == .noPhoto }

    func includes(_ item: StockItem) -> Bool { includes(item, gallery: .shared) }

    func includes(_ item: StockItem, gallery: VaultPhotoGalleryStore) -> Bool {
        switch self {
        case .all: return true
        case .fr: return item.itemType == .singleCard && item.language != .jp
        case .jp: return item.itemType == .singleCard && item.language == .jp
        case .sealed: return item.itemType == .sealedProduct
        case .graded: return item.itemType == .gradedCard
        case .listed: return item.isListedForSale
        case .toList: return item.isPhotographedForListing(in: gallery)
        case .withPhoto: return gallery.primaryPhoto(for: item) != nil
        case .noPhoto: return gallery.primaryPhoto(for: item) == nil
        case .dormant:
            guard item.isListedOnVinted, let listed = item.vintedListedAt else { return false }
            return listed.daysSince() >= Self.dormantDays
        }
    }
}

enum NexusBinderSort: String, CaseIterable, Identifiable {
    case value, recent, name, gain
    var id: String { rawValue }
    var label: String {
        switch self {
        case .value: return "Valeur"
        case .recent: return "Récent"
        case .name: return "Nom"
        case .gain: return "Plus-value"
        }
    }
    func order(_ a: StockItem, _ b: StockItem) -> Bool {
        switch self {
        case .value: return a.totalMarketValue > b.totalMarketValue
        case .recent: return a.createdAt > b.createdAt
        case .name: return a.name.localizedCompare(b.name) == .orderedAscending
        case .gain: return a.unrealizedProfitTotal > b.unrealizedProfitTotal
        }
    }
}
