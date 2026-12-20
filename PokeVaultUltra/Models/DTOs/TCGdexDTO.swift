import Foundation

struct TCGdexCardBriefDTO: Codable, Identifiable, Sendable, Hashable {
    let id: String
    let localId: String?
    let name: String
    let image: String?

    var lowImageURL: String? {
        guard let image, !image.isEmpty else { return nil }
        return "\(image)/low.webp"
    }

    var highImageURL: String? {
        guard let image, !image.isEmpty else { return nil }
        return "\(image)/high.webp"
    }
}

struct TCGdexCardDetailDTO: Codable, Identifiable, Sendable {
    let id: String
    let localId: String?
    let name: String
    let image: String?
    let rarity: String?
    let set: TCGdexSetBriefDTO?
    let pricing: TCGdexPricingDTO?

    var lowImageURL: String? {
        guard let image, !image.isEmpty else { return nil }
        return "\(image)/low.webp"
    }

    var highImageURL: String? {
        guard let image, !image.isEmpty else { return nil }
        return "\(image)/high.webp"
    }

    var bestCardmarketEUR: Double? {
        if let trend = pricing?.cardmarket?.trend, trend > 0 { return trend }
        if let avg7 = pricing?.cardmarket?.avg7, avg7 > 0 { return avg7 }
        if let avg = pricing?.cardmarket?.avg, avg > 0 { return avg }
        if let low = pricing?.cardmarket?.low, low > 0 { return low }
        return nil
    }
}

struct TCGdexSetBriefDTO: Codable, Identifiable, Sendable {
    let id: String
    let name: String
    let logo: String?
    let symbol: String?
    let cardCount: TCGdexCardCountDTO?
}

struct TCGdexSetDetailDTO: Codable, Identifiable, Sendable {
    let id: String
    let name: String
    let logo: String?
    let symbol: String?
    let cardCount: TCGdexCardCountDTO?
    let cards: [TCGdexCardBriefDTO]?
}

struct TCGdexCardCountDTO: Codable, Sendable {
    let total: Int?
    let official: Int?
}

struct TCGdexPricingDTO: Codable, Sendable {
    let cardmarket: TCGdexCardmarketPricingDTO?
    let tcgplayer: TCGdexTCGPlayerPricingDTO?
}

struct TCGdexCardmarketPricingDTO: Codable, Sendable {
    let avg: Double?
    let low: Double?
    let trend: Double?
    let avg1: Double?
    let avg7: Double?
    let avg30: Double?
    let updated: String?
    // Cardmarket "-holo" columns are the reverse-holo price guide.
    let lowReverse: Double?
    let trendReverse: Double?
    let avg7Reverse: Double?
    let avg30Reverse: Double?

    enum CodingKeys: String, CodingKey {
        case avg, low, trend, avg1, avg7, avg30, updated
        case lowReverse = "low-holo"
        case trendReverse = "trend-holo"
        case avg7Reverse = "avg7-holo"
        case avg30Reverse = "avg30-holo"
    }
}

struct TCGdexTCGPlayerPricingDTO: Codable, Sendable {
    let normal: TCGdexTCGPlayerPriceTierDTO?
    let holofoil: TCGdexTCGPlayerPriceTierDTO?
    let reverseHolofoil: TCGdexTCGPlayerPriceTierDTO?
}

struct TCGdexTCGPlayerPriceTierDTO: Codable, Sendable {
    let marketPrice: Double?
    let midPrice: Double?
    let lowPrice: Double?
}
