import Foundation

struct PokemonTCGSearchResponseDTO: Codable, Sendable {
    let data: [PokemonTCGCardDTO]
}

struct PokemonTCGCardDTO: Codable, Identifiable, Sendable {
    let id: String
    let name: String
    let number: String?
    let rarity: String?
    let set: PokemonTCGSetDTO?
    let images: PokemonTCGImagesDTO?
    let cardmarket: PokemonTCGCardmarketDTO?
    let tcgplayer: PokemonTCGPlayerDTO?

    var bestCardmarketEUR: Double? {
        if let trend = cardmarket?.prices?.trendPrice, trend > 0 { return trend }
        if let avg7 = cardmarket?.prices?.avg7, avg7 > 0 { return avg7 }
        if let avg = cardmarket?.prices?.averageSellPrice, avg > 0 { return avg }
        if let low = cardmarket?.prices?.lowPrice, low > 0 { return low }
        return nil
    }

    var bestTCGPlayerUSD: Double? {
        if let holo = tcgplayer?.prices?.holofoil?.market, holo > 0 { return holo }
        if let normal = tcgplayer?.prices?.normal?.market, normal > 0 { return normal }
        if let rev = tcgplayer?.prices?.reverseHolofoil?.market, rev > 0 { return rev }
        return nil
    }
}

struct PokemonTCGSetDTO: Codable, Sendable {
    let id: String
    let name: String
    let printedTotal: Int?
    let total: Int?
}

struct PokemonTCGImagesDTO: Codable, Sendable {
    let small: String?
    let large: String?
}

struct PokemonTCGCardmarketDTO: Codable, Sendable {
    let prices: PokemonTCGCardmarketPricesDTO?
}

struct PokemonTCGCardmarketPricesDTO: Codable, Sendable {
    let averageSellPrice: Double?
    let lowPrice: Double?
    let trendPrice: Double?
    let avg7: Double?
}

struct PokemonTCGPlayerDTO: Codable, Sendable {
    let prices: PokemonTCGPlayerPricesDTO?
}

struct PokemonTCGPlayerPricesDTO: Codable, Sendable {
    let normal: PokemonTCGPlayerTierDTO?
    let holofoil: PokemonTCGPlayerTierDTO?
    let reverseHolofoil: PokemonTCGPlayerTierDTO?
}

struct PokemonTCGPlayerTierDTO: Codable, Sendable {
    let market: Double?
    let mid: Double?
    let low: Double?
}
