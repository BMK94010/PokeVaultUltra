import Foundation

struct MatchedCardCandidate: Identifiable, Sendable {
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

    init(tcgdex: TCGdexService) {
        self.tcgdex = tcgdex
    }

    func match(extraction: OCRCardExtraction, language: CardLanguage = .fr) async -> [MatchedCardCandidate] {
        var briefCandidates: [TCGdexCardBriefDTO] = []

        if let name = extraction.candidateName, !name.isEmpty {
            let firstWord = name.split(separator: " ").first.map(String.init) ?? name
            if let results = try? await tcgdex.searchCards(query: firstWord, language: language) {
                briefCandidates.append(contentsOf: results)
            }
        }

        if let cardNum = extraction.cardNumber {
            let localPart = cardNum.split(separator: "/").first.map(String.init) ?? cardNum
            let trimmedZeros = localPart.replacingOccurrences(of: "^0+(?=[1-9])", with: "", options: .regularExpression)
            if let results = try? await tcgdex.searchCardsByLocalId(trimmedZeros, language: language) {
                briefCandidates.append(contentsOf: results)
            }
        }

        // Deduplicate by id
        var uniqueById: [String: TCGdexCardBriefDTO] = [:]
        for card in briefCandidates {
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
        .prefix(3)

        var detailed: [MatchedCardCandidate] = []
        for (brief, score) in scored {
            if let detail = try? await tcgdex.fetchCardDetail(cardId: brief.id, language: language) {
                detailed.append(MatchedCardCandidate(
                    id: detail.id,
                    name: detail.name,
                    setName: detail.set?.name ?? "Extension Pokémon",
                    setId: detail.set?.id,
                    cardNumber: detail.localId,
                    rarity: detail.rarity,
                    imageURL: detail.highImageURL ?? detail.lowImageURL,
                    estimatedEUR: detail.bestCardmarketEUR ?? 0,
                    confidenceScore: score
                ))
            } else {
                detailed.append(MatchedCardCandidate(
                    id: brief.id,
                    name: brief.name,
                    setName: "Pokémon TCG",
                    setId: nil,
                    cardNumber: brief.localId,
                    rarity: nil,
                    imageURL: brief.lowImageURL,
                    estimatedEUR: 0,
                    confidenceScore: score
                ))
            }
        }

        return detailed
    }
}
