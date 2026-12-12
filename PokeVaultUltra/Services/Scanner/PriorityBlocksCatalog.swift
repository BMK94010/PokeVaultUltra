import Foundation

struct PriorityCatalogEntry: Codable, Sendable, Identifiable {
    let i: String      // card id (e.g. "me06-001", "sv03.5-199", "sm12-236")
    let n: String      // French name
    let l: String      // localId (e.g. "199", "025")
    let s: String      // setId (e.g. "me06", "sv03.5", "sm12")
    let sn: String     // setName (e.g. "Règne Delta", "151", "Éclipse Cosmique")
    let img: String?   // base image URL

    var id: String { i }
    var highImageURL: String? { img.map { "\($0)/high.webp" } }
    var lowImageURL: String? { img.map { "\($0)/low.webp" } }
}

final class PriorityBlocksCatalog: @unchecked Sendable {
    static let shared = PriorityBlocksCatalog()

    /// Strictly limited to Méga-Évolution (incl. me06 / 30 ans), Écarlate et Violet, Soleil et Lune, XY (g1, dc1), and Noir & Blanc (bw*, dv1).
    static let allowedSetPrefixes = ["me", "sv", "sm", "xy", "g1", "dc1", "bw", "dv1"]

    static func isAllowedSetId(_ setId: String?) -> Bool {
        guard let setId, !setId.isEmpty else { return false }
        let lower = setId.lowercased()
        return allowedSetPrefixes.contains { lower.hasPrefix($0) }
    }

    static func isAllowedCardId(_ cardId: String) -> Bool {
        let lower = cardId.lowercased()
        return allowedSetPrefixes.contains { lower.hasPrefix($0) }
    }

    private struct IndexedEntry {
        let entry: PriorityCatalogEntry
        let normalizedName: String
        let normalizedLocal: String
    }

    private let indexed: [IndexedEntry]
    private let byLocalId: [String: [IndexedEntry]]

    private init() {
        guard let url = Bundle.main.url(forResource: "PriorityBlocksCatalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let raw = try? JSONDecoder().decode([PriorityCatalogEntry].self, from: data) else {
            self.indexed = []
            self.byLocalId = [:]
            return
        }

        var list: [IndexedEntry] = []
        list.reserveCapacity(raw.count)
        var map: [String: [IndexedEntry]] = [:]

        for entry in raw where Self.isAllowedSetId(entry.s) {
            let normName = entry.n.normalizedForSearch
            let normLocal = Self.stripLeadingZeros(entry.l)
            let item = IndexedEntry(entry: entry, normalizedName: normName, normalizedLocal: normLocal)
            list.append(item)
            if !normLocal.isEmpty {
                map[normLocal, default: []].append(item)
            }
        }

        self.indexed = list
        self.byLocalId = map
    }

    var totalCardCount: Int { indexed.count }

    /// Ultra-fast (< 5 ms) single best match across all 7 799 cards of ME / SV / SM.
    func matchBestSingle(extraction: OCRCardExtraction) -> MatchedCardCandidate? {
        guard !indexed.isEmpty else { return nil }

        let targetName = (extraction.candidateName ?? "").normalizedForSearch
        let targetLocalRaw = extraction.cardNumber?.split(separator: "/").first.map(String.init) ?? ""
        let targetLocal = Self.stripLeadingZeros(targetLocalRaw)

        // Narrow search space immediately if card number was detected
        let pool: [IndexedEntry]
        if !targetLocal.isEmpty, let localHits = byLocalId[targetLocal], !localHits.isEmpty {
            pool = localHits
        } else if !targetName.isEmpty {
            let firstToken = targetName.split(separator: " ").first.map(String.init) ?? targetName
            let fastFiltered = indexed.filter { $0.normalizedName.contains(firstToken) }
            pool = fastFiltered.isEmpty ? indexed : fastFiltered
        } else {
            return nil
        }

        var bestItem: IndexedEntry?
        var bestScore: Double = 0

        for item in pool {
            var score = 0.0
            if !targetLocal.isEmpty && item.normalizedLocal == targetLocal {
                score += 0.45
            }
            if !targetName.isEmpty {
                if item.normalizedName == targetName {
                    score += 0.55
                } else if item.normalizedName.hasPrefix(targetName) || targetName.hasPrefix(item.normalizedName) {
                    score += 0.46
                } else {
                    score += item.normalizedName.similarityScore(to: targetName) * 0.55
                }
            }
            // Slight priority boost for newest blocks (ME > SV > SM) on exact tie
            let setLower = item.entry.s.lowercased()
            if setLower.hasPrefix("me") { score += 0.015 }
            else if setLower.hasPrefix("sv") { score += 0.008 }

            if score > bestScore {
                bestScore = score
                bestItem = item
            }
        }

        guard let winner = bestItem, bestScore >= 0.42 else { return nil }
        return MatchedCardCandidate(
            id: winner.entry.id,
            name: winner.entry.n,
            setName: winner.entry.sn,
            setId: winner.entry.s,
            cardNumber: winner.entry.l,
            rarity: nil,
            imageURL: winner.entry.highImageURL ?? winner.entry.lowImageURL,
            estimatedEUR: 0,
            confidenceScore: min(1.0, bestScore)
        )
    }

    func search(query: String, limit: Int = 15) -> [MatchedCardCandidate] {
        let q = query.normalizedForSearch
        guard !q.isEmpty else { return [] }
        let qNoZero = Self.stripLeadingZeros(q)

        let hits = indexed.compactMap { item -> (PriorityCatalogEntry, Double)? in
            var score = 0.0
            if item.normalizedName == q { score = 1.0 }
            else if item.normalizedName.hasPrefix(q) { score = 0.9 }
            else if item.normalizedName.contains(q) { score = 0.78 }
            else if item.entry.sn.normalizedForSearch.contains(q) { score = 0.65 }
            else if !qNoZero.isEmpty && item.normalizedLocal == qNoZero { score = 0.72 }
            else { return nil }
            return (item.entry, score)
        }
        .sorted { $0.1 > $1.1 }
        .prefix(limit)

        return hits.map { entry, score in
            MatchedCardCandidate(
                id: entry.id,
                name: entry.n,
                setName: entry.sn,
                setId: entry.s,
                cardNumber: entry.l,
                rarity: nil,
                imageURL: entry.highImageURL ?? entry.lowImageURL,
                estimatedEUR: 0,
                confidenceScore: score
            )
        }
    }

    private static func stripLeadingZeros(_ raw: String) -> String {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let stripped = clean.replacingOccurrences(of: "^0+(?=[1-9])", with: "", options: .regularExpression)
        return stripped
    }
}
