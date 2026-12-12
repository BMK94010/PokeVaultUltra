import Foundation

actor TCGdexService {
    private let client: APIClient
    private var cachedSetsByLang: [String: [TCGdexSetBriefDTO]] = [:]

    init(client: APIClient = .shared) {
        self.client = client
    }

    func fetchSets(language: CardLanguage = .fr) async throws -> [TCGdexSetBriefDTO] {
        let lang = language.tcgdexPathCode
        if let cached = cachedSetsByLang[lang] {
            return cached
        }
        let sets: [TCGdexSetBriefDTO] = try await client.fetch(
            urlString: "https://api.tcgdex.net/v2/\(lang)/sets"
        )
        cachedSetsByLang[lang] = sets
        return sets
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
        return try await client.fetch(
            urlString: "https://api.tcgdex.net/v2/\(lang)/cards?name=\(encoded)"
        )
    }

    func searchCardsByLocalId(_ localId: String, language: CardLanguage = .fr) async throws -> [TCGdexCardBriefDTO] {
        let clean = localId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return [] }
        let lang = language.tcgdexPathCode
        let encoded = clean.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? clean
        return try await client.fetch(
            urlString: "https://api.tcgdex.net/v2/\(lang)/cards?localId=\(encoded)"
        )
    }

    func fetchCardDetail(cardId: String, language: CardLanguage = .fr) async throws -> TCGdexCardDetailDTO {
        let lang = language.tcgdexPathCode
        let encoded = cardId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cardId
        return try await client.fetch(
            urlString: "https://api.tcgdex.net/v2/\(lang)/cards/\(encoded)"
        )
    }
}
