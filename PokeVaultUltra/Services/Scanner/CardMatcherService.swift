import Foundation
import CoreGraphics

struct MatchedCardCandidate: Identifiable, Sendable, Equatable {
    let id: String
    let name: String
    let setName: String
    let setId: String?
    let cardNumber: String?
    let rarity: String?
    let imageURL: String?
    let estimatedEUR: Double
    let confidenceScore: Double
}

actor CardMatcherService {
    private let tcgdex: TCGdexService
    private var detailCache: [String: MatchedCardCandidate] = [:]

    init(tcgdex: TCGdexService) {
        self.tcgdex = tcgdex
    }

    /// Ultra-fast single-suggestion matcher across all 11 028 cards (ME/SV/SM/XY/NB) with:
    /// - Learned correction memory
    /// - Optional Set Lock
    /// - Neural Engine FeaturePrint visual re-ranking when top local candidates are close
    func matchBestSingle(
        extraction: OCRCardExtraction,
        lockedSetId: String? = nil,
        rectifiedCard: CGImage? = nil,
        language: CardLanguage = .fr
    ) async -> MatchedCardCandidate? {
        // 1. Instant local offline lookup (< 5 ms across all 11 028 cards)
        let localTop = PriorityBlocksCatalog.shared.matchTopCandidates(
            extraction: extraction,
            lockedSetId: lockedSetId,
            limit: 3
        )
        if let first = localTop.first {
            var winner = first
            // If 2+ local candidates are close in score and we have a rectified card image,
            // use Apple Neural Engine FeaturePrint to visually compare the artwork!
            if localTop.count > 1,
               let rectifiedCard,
               (localTop[0].confidenceScore - localTop[1].confidenceScore) < 0.14,
               let visualWinner = await NeuralArtworkReranker.shared.rerank(
                   candidates: localTop,
                   againstRectifiedCard: rectifiedCard
               ) {
                winner = visualWinner
            }
            if let cached = detailCache[winner.id] {
                return MatchedCardCandidate(
                    id: cached.id,
                    name: cached.name,
                    setName: cached.setName,
                    setId: cached.setId,
                    cardNumber: cached.cardNumber,
                    rarity: cached.rarity,
                    imageURL: cached.imageURL,
                    estimatedEUR: cached.estimatedEUR,
                    confidenceScore: max(cached.confidenceScore, winner.confidenceScore)
                )
            }
            return winner
        }

        // 2. Fallback parallel TCGdex query (strictly filtered to ME / SV / SM / XY / NB)
        let candidates = await match(extraction: extraction, language: language)
        return candidates.first
    }

    /// Enriches a matched candidate with live Cardmarket EUR price & rarity from TCGdex.
    func enrichWithLivePrice(_ candidate: MatchedCardCandidate, language: CardLanguage = .fr) async -> MatchedCardCandidate {
        if let cached = detailCache[candidate.id] {
            return cached
        }
        guard let detail = try? await tcgdex.fetchCardDetail(cardId: candidate.id, language: language) else {
            return candidate
        }
        let enriched = MatchedCardCandidate(
            id: detail.id,
            name: detail.name,
            setName: detail.set?.name ?? candidate.setName,
            setId: detail.set?.id ?? candidate.setId,
            cardNumber: detail.localId ?? candidate.cardNumber,
            rarity: detail.rarity ?? candidate.rarity,
            imageURL: detail.highImageURL ?? detail.lowImageURL ?? candidate.imageURL,
            estimatedEUR: detail.bestCardmarketEUR ?? candidate.estimatedEUR,
            confidenceScore: candidate.confidenceScore
        )
        detailCache[candidate.id] = enriched
        return enriched
    }

    func match(extraction: OCRCardExtraction, language: CardLanguage = .fr) async -> [MatchedCardCandidate] {
        // First check local 3-block catalog for instant assisted search
        if let q = extraction.candidateName, !q.isEmpty, extraction.cardNumber == nil {
            let localHits = PriorityBlocksCatalog.shared.search(query: q, limit: 8)
            if !localHits.isEmpty {
                return localHits
            }
        }

        async let nameResults: [TCGdexCardBriefDTO] = {
            guard let name = extraction.candidateName, !name.isEmpty else { return [] }
            let firstWord = name.split(separator: " ").first.map(String.init) ?? name
            return (try? await tcgdex.searchCards(query: firstWord, language: language)) ?? []
        }()

        async let numberResults: [TCGdexCardBriefDTO] = {
            guard let cardNum = extraction.cardNumber else { return [] }
            let localPart = cardNum.split(separator: "/").first.map(String.init) ?? cardNum
            let trimmedZeros = localPart.replacingOccurrences(of: "^0+(?=[1-9])", with: "", options: .regularExpression)
            return (try? await tcgdex.searchCardsByLocalId(trimmedZeros, language: language)) ?? []
        }()

        let combined = await nameResults + numberResults

        // Strictly keep ONLY Méga-Évolution, Écarlate et Violet, Soleil et Lune
        var uniqueById: [String: TCGdexCardBriefDTO] = [:]
        for card in combined where PriorityBlocksCatalog.isAllowedCardId(card.id) {
            uniqueById[card.id] = card
        }

        let targetName = extraction.candidateName ?? ""
        let targetLocal = extraction.cardNumber?.split(separator: "/").first.map(String.init) ?? ""

        let scored = uniqueById.values.map { card -> (TCGdexCardBriefDTO, Double) in
            var score = 0.0
            if !targetName.isEmpty {
                score += card.name.similarityScore(to: targetName) * 0.65
            }
            if !targetLocal.isEmpty, let localId = card.localId {
                let normTarget = targetLocal.replacingOccurrences(of: "^0+", with: "", options: .regularExpression)
                let normCard = localId.replacingOccurrences(of: "^0+", with: "", options: .regularExpression)
                if normCard.caseInsensitiveCompare(normTarget) == .orderedSame {
                    score += 0.35
                }
            }
            return (card, min(1.0, score))
        }
        .sorted { $0.1 > $1.1 }
        .prefix(1)

        guard let (topBrief, topScore) = scored.first else { return [] }
        let base = MatchedCardCandidate(
            id: topBrief.id,
            name: topBrief.name,
            setName: "Pokémon TCG",
            setId: nil,
            cardNumber: topBrief.localId,
            rarity: nil,
            imageURL: topBrief.lowImageURL,
            estimatedEUR: 0,
            confidenceScore: topScore
        )
        let enriched = await enrichWithLivePrice(base, language: language)
        return [enriched]
    }
}
