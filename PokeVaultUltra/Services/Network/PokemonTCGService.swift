import Foundation

actor PokemonTCGService {
    private let client: APIClient

    init(client: APIClient = .shared) {
        self.client = client
    }

    func searchCards(name: String, number: String? = nil) async throws -> [PokemonTCGCardDTO] {
        var terms: [String] = []
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanName.isEmpty {
            terms.append("name:\"\(cleanName)*\"")
        }
        if let number, !number.isEmpty {
            let numOnly = number.split(separator: "/").first.map(String.init) ?? number
            terms.append("number:\(numOnly)")
        }
        guard !terms.isEmpty else { return [] }

        let q = terms.joined(separator: " ")
        let encoded = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? q
        let response: PokemonTCGSearchResponseDTO = try await client.fetch(
            urlString: "https://api.pokemontcg.io/v2/cards?q=\(encoded)&pageSize=20"
        )
        return response.data
    }
}
