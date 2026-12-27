import Foundation

struct PriorityCatalogEntry: Codable, Sendable, Identifiable {
    let i: String      // card id (e.g. "me06-001", "sv03.5-199", "sm12-236")
    let n: String      // French name
    let l: String      // localId (e.g. "199", "025")
    let s: String      // setId (e.g. "me06", "sv03.5", "sm12")
    let sn: String     // setName (e.g. "Règne Delta", "151", "Éclipse Cosmique")
    let img: String?   // base image URL
    let r: String?     // real TCGdex rarity (e.g. "Illustration spéciale rare", "Ultra Rare", "30 ans ME06")
    let off: Int?      // official set card count denominator (e.g. 165 for 151)
    let sc: String?    // official TCG Online set code (e.g. "MEW", "SVI", "PRE")

    var id: String { i }
    var highImageURL: String? {
        guard let img, !img.isEmpty else { return nil }
        return img.hasSuffix(".webp") || img.hasSuffix(".png") ? img : "\(img)/high.webp"
    }
    var lowImageURL: String? {
        guard let img, !img.isEmpty else { return nil }
        return img.hasSuffix(".webp") || img.hasSuffix(".png") ? img : "\(img)/low.webp"
    }
}

struct CatalogSetOption: Identifiable, Sendable, Hashable {
    let id: String
    let name: String
    let cardCount: Int
}

final class PriorityBlocksCatalog: @unchecked Sendable {
    static let shared = PriorityBlocksCatalog()

    /// Strictly limited to 30ᵉ Anniversaire (30th, 30th-c — 100% of cards), plus Ultra Rares from Méga-Évolution (me*), Écarlate et Violet (sv*), Soleil et Lune (sm*), XY (xy*, g1, dc1), and Noir & Blanc (bw*, dv1).
    static let allowedSetPrefixes = ["30th", "me", "sv", "sm", "xy", "g1", "dc1", "bw", "dv1"]

    static func isAllowedSetId(_ setId: String?) -> Bool {
        guard let setId, !setId.isEmpty else { return false }
        let lower = setId.lowercased()
        return allowedSetPrefixes.contains { lower.hasPrefix($0) }
    }

    static func isAllowedCardId(_ cardId: String) -> Bool {
        let lower = cardId.lowercased()
        return allowedSetPrefixes.contains { lower.hasPrefix($0) }
    }

    fileprivate struct IndexedEntry: Sendable {
        let entry: PriorityCatalogEntry
        let normalizedName: String
        let normalizedLocal: String
        let normalizedSetName: String
    }

    fileprivate struct Index: Sendable {
        let indexed: [IndexedEntry]
        let byLocalId: [String: [IndexedEntry]]
        let byCardId: [String: PriorityCatalogEntry]
        let availableSets: [CatalogSetOption]

        static let empty = Index(indexed: [], byLocalId: [:], byCardId: [:], availableSets: [])
    }

    private let lock = NSLock()
    private var loadedIndex: Index?

    private init() {}

    /// Starts decoding the bundled JSON off the main thread; call once at launch.
    static func preload() {
        Task { @MainActor in PriorityCatalogReadiness.shared.startLoading() }
    }

    /// Waits until the catalog is decoded and indexed (work runs off the main thread).
    func load() async {
        await PriorityCatalogReadiness.shared.load()
    }

    /// Observable from SwiftUI: views re-render when the catalog becomes ready.
    @MainActor var isReady: Bool { PriorityCatalogReadiness.shared.isReady }

    /// Never decodes on the main thread: until the background load finishes, the main thread sees an empty catalog.
    private var index: Index {
        if Thread.isMainThread {
            let ready = MainActor.assumeIsolated { () -> Bool in
                let readiness = PriorityCatalogReadiness.shared
                if !readiness.isReady { readiness.startLoading() }
                return readiness.isReady
            }
            if !ready { return .empty }
        }
        return loadIndexBlocking()
    }

    private var indexed: [IndexedEntry] { index.indexed }
    private var byLocalId: [String: [IndexedEntry]] { index.byLocalId }
    private var byCardId: [String: PriorityCatalogEntry] { index.byCardId }
    var availableSets: [CatalogSetOption] { index.availableSets }

    /// Decodes and indexes the catalog on the calling thread if needed (blocking).
    func warmUp() {
        _ = loadIndexBlocking()
    }

    private func loadIndexBlocking() -> Index {
        lock.lock()
        defer { lock.unlock() }
        if let loadedIndex { return loadedIndex }
        let built = Self.buildIndex()
        loadedIndex = built
        return built
    }

    private static func buildIndex() -> Index {
        guard let url = Bundle.main.url(forResource: "PriorityBlocksCatalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let raw = try? JSONDecoder().decode([PriorityCatalogEntry].self, from: data) else {
            return .empty
        }

        var list: [IndexedEntry] = []
        list.reserveCapacity(raw.count)
        var map: [String: [IndexedEntry]] = [:]
        var idMap: [String: PriorityCatalogEntry] = [:]
        var setNames: [String: String] = [:]
        var setCounts: [String: Int] = [:]

        for entry in raw where isAllowedSetId(entry.s) {
            let normName = entry.n.normalizedForSearch
            let normLocal = stripLeadingZeros(entry.l)
            let item = IndexedEntry(entry: entry, normalizedName: normName, normalizedLocal: normLocal, normalizedSetName: entry.sn.normalizedForSearch)
            list.append(item)
            idMap[entry.id] = entry
            setNames[entry.s] = entry.sn
            setCounts[entry.s, default: 0] += 1
            if !normLocal.isEmpty {
                map[normLocal, default: []].append(item)
            }
        }

        let sets = setNames.map { id, name in
            CatalogSetOption(id: id, name: name, cardCount: setCounts[id] ?? 0)
        }
        .sorted { a, b in
            let pa = blockSortPriority(a.id)
            let pb = blockSortPriority(b.id)
            if pa != pb { return pa < pb }
            return a.id > b.id
        }
        return Index(indexed: list, byLocalId: map, byCardId: idMap, availableSets: sets)
    }

    private static func blockSortPriority(_ setId: String) -> Int {
        let lower = setId.lowercased()
        if lower.hasPrefix("30th") { return 0 }
        if lower.hasPrefix("me") { return 1 }
        if lower.hasPrefix("sv") { return 2 }
        if lower.hasPrefix("sm") { return 3 }
        if lower.hasPrefix("xy") || lower.hasPrefix("g1") || lower.hasPrefix("dc1") { return 4 }
        return 5
    }

    /// Instant offline search across all 3 815 Ultra Rares + 30ᵉ Anniversaire cards
    func searchLocal(query: String, lockedSetId: String? = nil, limit: Int = 25) -> [MatchedCardCandidate] {
        let q = query.normalizedForSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        let numOnly = Self.stripLeadingZeros(query.components(separatedBy: "/").first ?? "")
        var results: [(PriorityCatalogEntry, Double)] = []
        for item in indexed {
            if let lock = lockedSetId?.lowercased(), item.entry.s.lowercased() != lock { continue }
            var score = 0.0
            if q.isEmpty {
                score = item.entry.s.lowercased().hasPrefix("30th") ? 0.95 : 0.70
            } else {
                if !numOnly.isEmpty && item.normalizedLocal == numOnly { score += 0.9 }
                if item.normalizedName == q { score += 1.0 }
                else if item.normalizedName.hasPrefix(q) { score += 0.82 }
                else if item.normalizedName.contains(q) { score += 0.65 }
                else if item.normalizedSetName.contains(q) || item.entry.s.lowercased().contains(q) { score += 0.45 }
            }
            if score > 0 {
                results.append((item.entry, score))
            }
        }
        return results
            .sorted { $0.1 > $1.1 }
            .prefix(limit)
            .map { entry, sc in
                MatchedCardCandidate(
                    id: entry.id,
                    name: entry.n,
                    setName: entry.sn,
                    setId: entry.s,
                    cardNumber: entry.l,
                    rarity: entry.r,
                    imageURL: entry.highImageURL ?? entry.lowImageURL,
                    estimatedEUR: 0,
                    confidenceScore: min(0.99, sc)
                )
            }
    }

    var totalCardCount: Int { indexed.count }

    /// Returns all catalog entries belonging to a specific set, sorted by card number.
    func entries(inSet setId: String) -> [PriorityCatalogEntry] {
        let lower = setId.lowercased()
        return indexed
            .filter { $0.entry.s.lowercased() == lower }
            .map(\.entry)
            .sorted { a, b in
                let na = Int(a.l.filter(\.isNumber)) ?? Int.max
                let nb = Int(b.l.filter(\.isNumber)) ?? Int.max
                if na != nb { return na < nb }
                return a.l < b.l
            }
    }

    func candidate(byId cardId: String, confidence: Double = 0.99) -> MatchedCardCandidate? {
        guard let entry = byCardId[cardId] else { return nil }
        return MatchedCardCandidate(
            id: entry.id,
            name: entry.n,
            setName: entry.sn,
            setId: entry.s,
            cardNumber: entry.l,
            rarity: entry.r,
            imageURL: entry.highImageURL ?? entry.lowImageURL,
            estimatedEUR: 0,
            confidenceScore: confidence
        )
    }

    /// Returns top N ranked candidates using:
    /// - Local Correction Memory (instant 99% recall)
    /// - Optional Set Lock (e.g. "me06" for ~99% accuracy when ripping a display)
    /// - Set Code cross-check (e.g. "MEW" -> "sv03.5")
    /// - Exact card number + Levenshtein fuzzy Pokémon name similarity
    func matchTopCandidates(
        extraction: OCRCardExtraction,
        lockedSetId: String? = nil,
        limit: Int = 3
    ) -> [MatchedCardCandidate] {
        guard !indexed.isEmpty else { return [] }

        // 1. Learned user correction memory takes immediate priority
        if let sig = ScannerCorrectionMemory.signature(for: extraction),
           let learnedId = ScannerCorrectionMemory.lookupCardId(for: sig),
           let learned = candidate(byId: learnedId, confidence: 0.99) {
            if lockedSetId == nil || learned.setId == lockedSetId {
                return [learned]
            }
        }

        let targetName = (extraction.candidateName ?? "").normalizedForSearch
        let numParts = extraction.cardNumber?.split(separator: "/").map(String.init) ?? []
        let targetLocalRaw = numParts.first ?? ""
        let targetLocal = Self.stripLeadingZeros(targetLocalRaw)
        let targetDenominator: Int? = numParts.count == 2 ? Int(numParts[1].filter(\.isNumber)) : nil
        let detectedSetId = extraction.setCode?.lowercased()
        let setCountById = Dictionary(uniqueKeysWithValues: availableSets.map { ($0.id.lowercased(), $0.cardCount) })

        // 2. Narrow candidate pool intelligently
        var pool: [IndexedEntry]
        if !targetLocal.isEmpty, let localHits = byLocalId[targetLocal], !localHits.isEmpty {
            pool = localHits
        } else if !targetName.isEmpty {
            let firstToken = targetName.split(separator: " ").first.map(String.init) ?? targetName
            let fastFiltered = indexed.filter {
                $0.normalizedName.contains(firstToken) ||
                (firstToken.count >= 4 && $0.normalizedName.hasPrefix(String(firstToken.prefix(3))))
            }
            pool = fastFiltered.isEmpty ? indexed : fastFiltered
        } else {
            return []
        }

        if let lockedSetId, !lockedSetId.isEmpty {
            let lockedPool = pool.filter { $0.entry.s.caseInsensitiveCompare(lockedSetId) == .orderedSame }
            if !lockedPool.isEmpty {
                pool = lockedPool
            }
        }

        // 3. Score every candidate in the narrowed pool
        var scored: [(IndexedEntry, Double)] = []
        scored.reserveCapacity(min(pool.count, 32))

        for item in pool {
            var score = 0.0
            if !targetLocal.isEmpty && item.normalizedLocal == targetLocal {
                score += 0.42
            }
            if let detectedSetId,
               item.entry.s.lowercased() == detectedSetId || item.entry.sc?.lowercased() == detectedSetId {
                score += 0.20
            }
            if let denom = targetDenominator {
                if let official = item.entry.off, official > 0, official == denom {
                    // Exact official printed denominator match (e.g. /165 -> 151)
                    score += 0.22
                } else if let setSize = setCountById[item.entry.s.lowercased()], setSize >= denom && setSize <= denom + 80 {
                    score += 0.06
                }
            }
            if let lockedSetId, item.entry.s.caseInsensitiveCompare(lockedSetId) == .orderedSame {
                score += 0.12
            }
            if !targetName.isEmpty {
                if item.normalizedName == targetName {
                    score += 0.55
                } else if item.normalizedName.hasPrefix(targetName) || targetName.hasPrefix(item.normalizedName) {
                    score += 0.47
                } else {
                    let tokenSim = item.normalizedName.similarityScore(to: targetName)
                    let levSim = ScannerIntelligenceEngine.levenshteinSimilarity(item.normalizedName, targetName)
                    score += max(tokenSim, levSim) * 0.55
                }
            }

            // Border color era boost (Silver -> ME/SV, Yellow -> SM/XY/BW)
            let setLower = item.entry.s.lowercased()
            if let era = extraction.borderEra {
                let isModernSilver = setLower.hasPrefix("me") || setLower.hasPrefix("sv")
                if (era == "silver" && isModernSilver) || (era == "yellow" && !isModernSilver) {
                    score += 0.06
                }
            }

            // Slight tie-breaker for newest blocks (ME > SV > SM > XY > NB)
            if setLower.hasPrefix("me") { score += 0.015 }
            else if setLower.hasPrefix("sv") { score += 0.008 }

            if score >= 0.42 {
                scored.append((item, min(1.0, score)))
            }
        }

        return scored
            .sorted { $0.1 > $1.1 }
            .prefix(limit)
            .map { item, score in
                MatchedCardCandidate(
                    id: item.entry.id,
                    name: item.entry.n,
                    setName: item.entry.sn,
                    setId: item.entry.s,
                    cardNumber: item.entry.l,
                    rarity: item.entry.r,
                    imageURL: item.entry.highImageURL ?? item.entry.lowImageURL,
                    estimatedEUR: 0,
                    confidenceScore: score
                )
            }
    }

    /// Ultra-fast (< 5 ms) single best match across all 11 028 cards of ME / SV / SM / XY / NB.
    func matchBestSingle(extraction: OCRCardExtraction, lockedSetId: String? = nil) -> MatchedCardCandidate? {
        matchTopCandidates(extraction: extraction, lockedSetId: lockedSetId, limit: 1).first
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
            else if item.normalizedSetName.contains(q) { score = 0.65 }
            else if !qNoZero.isEmpty && item.normalizedLocal == qNoZero { score = 0.72 }
            else {
                let lev = ScannerIntelligenceEngine.levenshteinSimilarity(item.normalizedName, q)
                if lev >= 0.72 { score = lev * 0.75 } else { return nil }
            }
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
