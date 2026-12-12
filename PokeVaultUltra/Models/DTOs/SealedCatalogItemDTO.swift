import Foundation

struct SealedCatalogItemDTO: Codable, Identifiable, Sendable, Hashable {
    let id: String
    let name: String
    let setName: String
    let setCode: String
    let category: SealedCategory
    let language: CardLanguage
    let ean13: String?
    let msrpEUR: Double
    let estimatedMarketEUR: Double
    let releaseYear: Int
}
