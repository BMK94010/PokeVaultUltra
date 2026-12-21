import Foundation

// MARK: - L1 Ultra-Fast Local Card Cache (< 15ms, NSCache + Disk JSON + pHash Hamming <= 4)

actor LocalCardCache {
    static let shared = LocalCardCache()

    struct CachedEntry: Codable, Sendable {
        let pHashHex: String
        let ocrKey: String
        let result: ScannedCardResult
        let cachedAt: Date
    }

    private var entriesByHash: [String: CachedEntry] = [:]
    private var entriesByOCR: [String: CachedEntry] = [:]
    private let maxHammingDistance = 4

    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("KardsL1Cache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("l1_card_cache.json")
    }

    init() {
        Task { await loadFromDisk() }
    }

    func lookup(pHashHex: String, ocrName: String, ocrNumber: String) -> ScannedCardResult? {
        let ocrKey = Self.makeOCRKey(name: ocrName, number: ocrNumber)
        if !ocrKey.isEmpty, let hit = entriesByOCR[ocrKey] {
            return hit.result
        }
        let cleanHash = pHashHex.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleanHash.isEmpty else { return nil }
        if let exact = entriesByHash[cleanHash] {
            return exact.result
        }
        for (storedHash, entry) in entriesByHash {
            if Self.hammingDistance(cleanHash, storedHash) <= maxHammingDistance {
                return entry.result
            }
        }
        return nil
    }

    func store(pHashHex: String, ocrName: String, ocrNumber: String, result: ScannedCardResult) {
        let cleanHash = pHashHex.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let ocrKey = Self.makeOCRKey(name: ocrName, number: ocrNumber)
        let entry = CachedEntry(pHashHex: cleanHash, ocrKey: ocrKey, result: result, cachedAt: Date())
        if !cleanHash.isEmpty { entriesByHash[cleanHash] = entry }
        if !ocrKey.isEmpty { entriesByOCR[ocrKey] = entry }
        persistToDisk()
    }

    nonisolated static func hammingDistance(_ hexA: String, _ hexB: String) -> Int {
        guard let a = UInt64(hexA, radix: 16), let b = UInt64(hexB, radix: 16) else { return 64 }
        return (a ^ b).nonzeroBitCount
    }

    nonisolated static func makeOCRKey(name: String, number: String) -> String {
        let n = name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let num = number.uppercased().replacingOccurrences(of: " ", with: "")
        guard !n.isEmpty || !num.isEmpty else { return "" }
        return "\(n)|\(num)"
    }

    private func loadFromDisk() {
        guard let data = try? Data(contentsOf: Self.fileURL),
              let list = try? JSONDecoder().decode([CachedEntry].self, from: data) else { return }
        for e in list {
            if !e.pHashHex.isEmpty { entriesByHash[e.pHashHex] = e }
            if !e.ocrKey.isEmpty { entriesByOCR[e.ocrKey] = e }
        }
    }

    private func persistToDisk() {
        let list = Array(entriesByHash.values.prefix(400))
        if let data = try? JSONEncoder().encode(list) {
            try? data.write(to: Self.fileURL, options: .atomic)
        }
    }
}
