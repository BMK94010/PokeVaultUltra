import Foundation

enum VintedWebPage: String, CaseIterable {
    case create, edit, listing, messages, orders, dressing, search, home, other

    static func platform(_ url: URL?) -> KardsResalePlatform? {
        guard let url, url.scheme?.lowercased() == "https", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443 else { return nil }
        switch url.host?.lowercased() {
        case "vinted.fr", "www.vinted.fr": return .vinted
        case "cardmarket.com", "www.cardmarket.com": return .cardmarket
        default: return nil
        }
    }

    static func identify(_ url: URL?) -> Self {
        guard let url, platform(url) == .vinted else { return .other }
        let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        switch path.components(separatedBy: "/").first {
        case "": return .home
        case "items":
            if path == "items/new" { return .create }
            if path.range(of: #"^items/([0-9]+(-[^/]+)?/edit|edit/[0-9]+)$"#, options: .regularExpression) != nil {
                return .edit
            }
            return listingID(url) == nil ? .other : .listing
        case "inbox", "messages", "conversation": return .messages
        case "orders", "my_orders", "transaction", "transactions", "order": return .orders
        case "member", "wardrobe", "my_items", "profile": return .dressing
        case "catalog", "search", "favourites", "favorites": return .search
        default: return .other
        }
    }

    static func listingID(_ url: URL?) -> String? {
        guard let url, platform(url) == .vinted,
              url.path.range(of: #"^/items/[1-9][0-9]*(-[^/]+)?/?$"#, options: .regularExpression) != nil else { return nil }
        return String(url.lastPathComponent.prefix(while: \.isNumber))
    }

    static func canonicalListing(_ url: URL?) -> URL? {
        guard let id = listingID(url) else { return nil }
        return URL(string: "https://www.vinted.fr/items/\(id)")
    }

    static func alreadyLinked(_ url: URL, excluding id: UUID, items: [StockItem]) -> Bool {
        guard let target = canonicalListing(url) else { return false }
        return items.contains { other in
            other.id != id && other.vintedListingURL.flatMap { canonicalListing(URL(string: $0)) } == target
        }
    }

    func allows(_ action: String) -> Bool {
        guard self != .other else { return false }
        switch action {
        case "pick", "new", "resume", "series": return true
        case "skip", "draft", "blank": return self == .create
        case "all", "title", "description", "price", "photos", "options", "photoCheck", "readDefaults",
             "category", "brand", "status", "package_size": return self == .create || self == .edit
        case "link", "metrics", "copyLink": return self == .listing
        case "inbox", "orders": return self == .home
        case "searchItem": return [.home, .listing, .dressing].contains(self)
        case "reply", "offer": return self == .messages
        case "sales": return self == .orders
        case "compare": return self == .search || self == .dressing
        default: return false
        }
    }
}

struct VintedWebDraft: Equatable {
    let title: String
    let description: String
    let price: Double
}
