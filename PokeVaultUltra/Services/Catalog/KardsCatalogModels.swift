import Foundation

/// One card of the offline KARDS catalog with its consensus quote.
struct KardsCatalogCard: Identifiable, Sendable, Hashable {
    let cardId: String
    let language: CardLanguage
    let setId: String
    let setCode: String
    let setName: String
    let setTotal: Int
    let localId: String
    let name: String
    let nameFR: String
    let hasNativeName: Bool
    let category: String
    let rarity: String
    let variants: [String]
    let illustrator: String
    let dexId: Int?
    let imageURL: String
    let imageSource: String
    let quote: KardsQuote?

    var id: String { "\(language.rawValue):\(cardId)" }

    var imageNote: String? {
        if imageSource == "ja" { return "Image de la version japonaise (même illustration)." }
        if imageSource.hasPrefix("alt:") {
            let names = ["en": "anglaise", "es": "espagnole", "it": "italienne", "de": "allemande", "pt": "portugaise"]
            return "Image de la version \(names[String(imageSource.dropFirst(4))] ?? "étrangère") (même illustration)."
        }
        return nil
    }
    var numberLabel: String { setTotal > 0 ? "\(localId)/\(setTotal)" : localId }
}

enum KardsQuoteConfidence: String, Sendable {
    case a = "A", b = "B", c = "C"

    var explanation: String {
        switch self {
        case .a: return "3 indicateurs Cardmarket concordants, mis à jour il y a moins de 7 jours"
        case .b: return "Cote Cardmarket directe, indicateurs partiels ou divergents"
        case .c: return "Estimation calculée, pas un prix de marché constaté"
        }
    }
}

struct KardsQuote: Sendable, Hashable {
    let quickSaleEUR: Double
    let marketEUR: Double
    let mintEUR: Double
    let reverseMarketEUR: Double?
    let confidence: KardsQuoteConfidence
    let liquidity: Int
    let source: String
    let updatedAt: Date?

    var isEstimate: Bool { confidence == .c }
    var isManual: Bool { source.hasPrefix("manual") }

    var explanation: String {
        guard isManual else { return confidence.explanation }
        let count = Int(source.dropFirst("manual:".count)) ?? 1
        return count == 1 ? "1 prix relevé par toi" : "Médiane de tes \(count) prix relevés"
    }

    func adjusted(condition: CardCondition, variant: CardVariant) -> KardsQuote {
        let base = (variant == .reverse ? reverseMarketEUR : nil) ?? marketEUR
        let scale = marketEUR > 0 ? base / marketEUR : 1
        let m = condition.priceMultiplier * scale
        return KardsQuote(
            quickSaleEUR: (quickSaleEUR * m * 100).rounded() / 100,
            marketEUR: (marketEUR * m * 100).rounded() / 100,
            mintEUR: (mintEUR * scale * 100).rounded() / 100,
            reverseMarketEUR: reverseMarketEUR,
            confidence: confidence,
            liquidity: liquidity,
            source: source,
            updatedAt: updatedAt
        )
    }
}

struct KardsCatalogManifest: Codable, Sendable, Equatable {
    let schemaVersion: Int
    let generatedAt: String
    let sha256: String
    let bytes: Int
    let cardsFR: Int
    let cardsKR: Int
    let setsFR: Int
    let setsKR: Int
    let pricedFR: Int
    let pricedKREstimated: Int

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case generatedAt = "generated_at"
        case sha256, bytes
        case cardsFR = "cards_fr"
        case cardsKR = "cards_kr"
        case setsFR = "sets_fr"
        case setsKR = "sets_kr"
        case pricedFR = "priced_fr"
        case pricedKREstimated = "priced_kr_estimated"
    }
}

struct KardsCatalogSet: Identifiable, Sendable, Hashable {
    let setId: String
    let language: CardLanguage
    let name: String
    let cardCount: Int
    var id: String { "\(language.rawValue):\(setId)" }
}

struct KardsSealedProduct: Identifiable, Sendable, Hashable {
    let productId: Int
    let name: String
    let category: SealedCategory
    let expansionId: Int
    let expansionName: String
    let quote: KardsQuote?
    let dateAdded: String
    let imageURL: String
    let imageIsExact: Bool

    var id: Int { productId }
    var cardmarketURL: URL? { URL(string: "https://www.cardmarket.com/fr/Pokemon/Products?idProduct=\(productId)") }
}

enum KardsCatalogUpdateOutcome: Sendable, Equatable {
    case upToDate
    case updated(KardsCatalogManifest)
    case failed(String)
}

enum KardsQuoteConsensus {
    private struct Blend {
        let quick: Double
        let market: Double
        let mint: Double
        let sources: Int
        let spread: Double
    }

    private static func blend(avg7: Double?, trend: Double?, avg30: Double?, fallback: Double?, low: Double?) -> Blend? {
        var values: [(Double, Double)] = []
        if let avg7, avg7 > 0 { values.append((avg7, 0.45)) }
        if let trend, trend > 0 { values.append((trend, 0.35)) }
        if let avg30, avg30 > 0 { values.append((avg30, 0.20)) }
        if values.isEmpty {
            guard let fallback, fallback > 0 else { return nil }
            values = [(fallback, 1.0)]
        }
        let sorted = values.map(\.0).sorted()
        let median = sorted.count % 2 == 1
            ? sorted[sorted.count / 2]
            : (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2
        let agreeing = values.filter { abs($0.0 - median) <= 0.65 * median }
        let kept = agreeing.isEmpty ? values : agreeing
        let weight = kept.reduce(0.0) { $0 + $1.1 }
        let market = kept.reduce(0.0) { $0 + $1.0 * $1.1 } / weight
        let high = kept.map(\.0).max() ?? market
        let lowest = kept.map(\.0).min() ?? market
        let floor = (low ?? 0) > 0 ? (low ?? 0) : 0.8 * market
        let quick = min(max(floor, 0.6 * market), 0.9 * market)
        return Blend(quick: quick, market: market, mint: max(high, 1.15 * market),
                     sources: kept.count, spread: market > 0 ? (high - lowest) / market : 0)
    }

    static func quote(from cm: TCGdexCardmarketPricingDTO, now: Date = Date()) -> KardsQuote? {
        guard let main = blend(avg7: cm.avg7, trend: cm.trend, avg30: cm.avg30,
                               fallback: cm.avg ?? cm.avg1, low: cm.low) else { return nil }
        let reverse = blend(avg7: cm.avg7Reverse, trend: cm.trendReverse, avg30: cm.avg30Reverse,
                            fallback: nil, low: cm.lowReverse)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let updated = cm.updated.flatMap { formatter.date(from: $0) }
        let fresh = updated.map { now.timeIntervalSince($0) < 7 * 86_400 } ?? false
        var liquidity = 0
        if (cm.avg1 ?? 0) > 0 { liquidity += 40 }
        if (cm.avg7 ?? 0) > 0 { liquidity += 30 }
        if (cm.avg30 ?? 0) > 0 { liquidity += 15 }
        if main.spread <= 0.25 { liquidity += 15 }
        let isA = main.sources >= 3 && main.spread <= 0.25 && fresh
        return KardsQuote(
            quickSaleEUR: (main.quick * 100).rounded() / 100,
            marketEUR: (main.market * 100).rounded() / 100,
            mintEUR: (main.mint * 100).rounded() / 100,
            reverseMarketEUR: reverse.map { ($0.market * 100).rounded() / 100 },
            confidence: isA ? .a : .b,
            liquidity: liquidity,
            source: "cardmarket",
            updatedAt: updated
        )
    }
}
