import Foundation

actor TCGdexService {
    private let client: APIClient
    private var cachedSetsByLang: [String: [TCGdexSetBriefDTO]] = [:]

    init(client: APIClient = .shared) {
        self.client = client
    }

    /// Returns only sets from Méga-Évolution (incl. me06 / 30 ans), Écarlate et Violet, and Soleil et Lune.
    func fetchSets(language: CardLanguage = .fr) async throws -> [TCGdexSetBriefDTO] {
        let lang = language.tcgdexPathCode
        if let cached = cachedSetsByLang[lang] {
            return cached
        }
        let allSets: [TCGdexSetBriefDTO] = try await client.fetch(
            urlString: "https://api.tcgdex.net/v2/\(lang)/sets"
        )
        let filtered = allSets.filter { PriorityBlocksCatalog.isAllowedSetId($0.id) }
        cachedSetsByLang[lang] = filtered
        return filtered
    }

    func fetchSetDetail(setId: String, language: CardLanguage = .fr) async throws -> TCGdexSetDetailDTO {
        let lang = language.tcgdexPathCode
        return try await client.fetch(
            urlString: "https://api.tcgdex.net/v2/\(lang)/sets/\(setId)"
        )
    }

    func searchCards(query: String, language: CardLanguage = .fr) async throws -> [TCGdexCardBriefDTO] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let lang = language.tcgdexPathCode
        let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
        let results: [TCGdexCardBriefDTO] = try await client.fetch(
            urlString: "https://api.tcgdex.net/v2/\(lang)/cards?name=\(encoded)"
        )
        return results.filter { PriorityBlocksCatalog.isAllowedCardId($0.id) }
    }

    func searchCardsByLocalId(_ localId: String, language: CardLanguage = .fr) async throws -> [TCGdexCardBriefDTO] {
        let clean = localId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return [] }
        let lang = language.tcgdexPathCode
        let encoded = clean.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? clean
        let results: [TCGdexCardBriefDTO] = try await client.fetch(
            urlString: "https://api.tcgdex.net/v2/\(lang)/cards?localId=\(encoded)"
        )
        return results.filter { PriorityBlocksCatalog.isAllowedCardId($0.id) }
    }

    func fetchCardDetail(cardId: String, language: CardLanguage = .fr) async throws -> TCGdexCardDetailDTO {
        let lang = language.tcgdexPathCode
        let encoded = cardId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cardId
        return try await client.fetch(
            urlString: "https://api.tcgdex.net/v2/\(lang)/cards/\(encoded)"
        )
    }
}
