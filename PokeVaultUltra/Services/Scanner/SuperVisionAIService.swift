import Foundation

// MARK: - Card analysis returned by the KARDS Devin sessions (the only AI used by the app)

struct SuperAICardAnalysis: Codable, Equatable, Sendable {
    var cardName: String
    var setName: String
    var cardNumber: String
    var language: String
    var rarity: String
    var conditionGrade: String
    var centeringNote: String
    var defectsNote: String
    var estimatedMarketEUR: Double
    var authenticityNote: String
    var viralTikTokHook: String
    var listingTitleSEO: String
    var cardImageURL: String? = nil
    /// Where Devin took the price (Cardmarket, eBay vendu…).
    var priceSource: String? = nil
}
