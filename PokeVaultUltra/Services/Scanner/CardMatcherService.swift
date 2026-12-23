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

    /// Ultra-fast Top 5 matcher across the Ultra-Rare + ME06 30 ans catalog (3 717 cards) with:
    /// - Learned correction memory
    /// - Optional Set Lock
    /// - Neural Engine FeaturePrint visual re-ranking when top local candidates are close
    func matchTop5(
        extraction: OCRCardExtraction,
        lockedSetId: String? = nil,
        rectifiedCard: CGImage? = nil,
        language: CardLanguage = .fr,
        explicitCatalogLanguage: CatalogLanguage? = nil
    ) async -> [MatchedCardCandidate] {
        if extraction.detectedLanguage == .jp || language == .jp {
            let japanese = await japaneseCandidates(for: extraction)
            if !japanese.isEmpty { return japanese }
        }

        var localTop = PriorityBlocksCatalog.shared.matchTopCandidates(
            extraction: extraction,
            lockedSetId: lockedSetId,
            limit: 5
        )

        // Merge with offline SQLite3 multi-language catalog (FR / EN / JA) when populated
        let sqliteHits = await SQLiteCatalogService.shared.matchCandidates(
            rawNumber: extraction.cardNumber,
            candidateName: extraction.candidateName,
            hp: extraction.hp,
            setCode: extraction.setCode,
            language: explicitCatalogLanguage,
            limit: 5
        )
        if !sqliteHits.isEmpty {
            let existingIds = Set(localTop.map(\.id))
            for hit in sqliteHits where !existingIds.contains(hit.id) {
                localTop.append(hit)
            }
            localTop.sort { $0.confidenceScore > $1.confidenceScore }
            localTop = Array(localTop.prefix(5))
        }
        if !localTop.isEmpty {
            // Visually re-rank top 3 with Apple Neural Engine FeaturePrint if close
            if localTop.count > 1,
               let rectifiedCard,
               (localTop[0].confidenceScore - localTop[1].confidenceScore) < 0.14,
               let visualWinner = await NeuralArtworkReranker.shared.rerank(
                   candidates: Array(localTop.prefix(3)),
                   againstRectifiedCard: rectifiedCard
               ) {
                localTop.removeAll { $0.id == visualWinner.id }
                localTop.insert(visualWinner, at: 0)
            }
            return localTop.map { cand in
                if let cached = detailCache[cand.id] {
                    return MatchedCardCandidate(
                        id: cached.id,
                        name: cached.name,
                        setName: cached.setName,
                        setId: cached.setId,
                        cardNumber: cached.cardNumber,
                        rarity: cached.rarity ?? cand.rarity,
                        imageURL: cached.imageURL ?? cand.imageURL,
                        estimatedEUR: cached.estimatedEUR,
                        confidenceScore: max(cached.confidenceScore, cand.confidenceScore)
                    )
                }
                return cand
            }
        }

        // Fallback parallel TCGdex query
        let fallback = await match(extraction: extraction, language: language)
        return Array(fallback.prefix(5))
    }

    /// Offline match against the Japanese (Mega Evolution) catalog: collection number first, name to break ties.
    /// Japanese numbers differ from the French ones, so only the JP catalog is searched here.
    private func japaneseCandidates(for extraction: OCRCardExtraction) async -> [MatchedCardCandidate] {
        let engine = KardsCatalogEngine.shared
        let ocrName = (extraction.candidateName ?? "").replacingOccurrences(of: " ", with: "")
        var pool: [KardsCatalogCard] = []
        if let number = extraction.cardNumber, !number.isEmpty {
            pool = await engine.candidates(number: number, language: .jp)
        }
        let matchedByNumber = !pool.isEmpty
        if pool.isEmpty, !ocrName.isEmpty {
            pool = await engine.search(ocrName, language: .jp, limit: 10)
        }
        let hasTotal = extraction.cardNumber?.contains("/") == true
        let scored = pool.map { card -> MatchedCardCandidate in
            let cardName = card.name.replacingOccurrences(of: " ", with: "")
            var score = matchedByNumber ? (hasTotal ? 0.70 : 0.50) : 0.45
            if !ocrName.isEmpty, cardName.contains(ocrName) || ocrName.contains(cardName) {
                score += 0.25
            }
            return MatchedCardCandidate(
                id: card.cardId,
                name: card.name,
                setName: card.setName,
                setId: card.setId,
                cardNumber: card.numberLabel,
                rarity: card.rarity.isEmpty ? nil : card.rarity,
                imageURL: card.imageURL.isEmpty ? nil : card.imageURL,
                estimatedEUR: card.quote?.marketEUR ?? 0,
                confidenceScore: min(score, 0.99)
            )
        }
        return Array(scored.sorted { $0.confidenceScore > $1.confidenceScore }.prefix(5))
    }

    /// Backwards-compatible single-best helper.
    func matchBestSingle(
        extraction: OCRCardExtraction,
        lockedSetId: String? = nil,
        rectifiedCard: CGImage? = nil,
        language: CardLanguage = .fr
    ) async -> MatchedCardCandidate? {
        await matchTop5(
            extraction: extraction,
            lockedSetId: lockedSetId,
            rectifiedCard: rectifiedCard,
            language: language
        ).first
    }

    /// Enriches a matched candidate with live Cardmarket EUR price & rarity from TCGdex.
    func enrichWithLivePrice(_ candidate: MatchedCardCandidate, language: CardLanguage = .fr) async -> MatchedCardCandidate {
        if let cached = detailCache[candidate.id] {
            return cached
        }
        // Japanese cards keep the catalog quote (TCGplayer converted to EUR, else Cardmarket JP).
        guard language != .jp else { return candidate }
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
            estimatedEUR: detail.pricing?.cardmarket.flatMap { KardsQuoteConsensus.quote(from: $0)?.marketEUR }
                ?? detail.bestCardmarketEUR ?? candidate.estimatedEUR,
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
