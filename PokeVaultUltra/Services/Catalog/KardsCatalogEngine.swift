import Foundation
import SQLite3
import CryptoKit

/// One card of the offline KARDS catalog (FR or KR print) with its consensus quote.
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
    /// False when the Korean name is unknown and the Japanese name is shown instead.
    let hasNativeName: Bool
    let category: String
    let rarity: String
    let variants: [String]
    let illustrator: String
    let dexId: Int?
    let imageURL: String
    /// Where the picture comes from: "" (this exact print), "kr-official" (official Korean scan),
    /// "ja" (Japanese print of the same card), "alt:en" / "alt:es"… (same card in another language).
    let imageSource: String
    let quote: KardsQuote?

    var id: String { "\(language.rawValue):\(cardId)" }

    /// Shown under the picture when it is not a scan of this exact print.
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
    /// 0–100 proxy built from how recent the Cardmarket averages are. Not a sales volume.
    let liquidity: Int
    let source: String
    let updatedAt: Date?

    var isEstimate: Bool { confidence == .c }
    /// True when the quote comes from prices the user recorded himself.
    var isManual: Bool { source.hasPrefix("manual") }

    var explanation: String {
        guard isManual else { return confidence.explanation }
        let count = Int(source.dropFirst("manual:".count)) ?? 1
        return count == 1 ? "1 prix relevé par toi" : "Médiane de tes \(count) prix relevés"
    }

    /// Near Mint reference adjusted to the card condition and variant.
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

/// Real sealed product from Cardmarket's public catalog. The quote pools every language of the product.
struct KardsSealedProduct: Identifiable, Sendable, Hashable {
    let productId: Int
    let name: String
    let category: SealedCategory
    let expansionId: Int
    let expansionName: String
    let quote: KardsQuote?
    let dateAdded: String
    /// Product photo hosted by TCGplayer. Empty when no close enough product exists.
    let imageURL: String
    /// False when the photo is the closest product found rather than an exact name match.
    let imageIsExact: Bool

    var id: Int { productId }
    var cardmarketURL: URL? { URL(string: "https://www.cardmarket.com/fr/Pokemon/Products?idProduct=\(productId)") }
}

enum KardsCatalogUpdateOutcome: Sendable, Equatable {
    case upToDate
    case updated(KardsCatalogManifest)
    case failed(String)
}

/// Offline FR/KR catalog (SQLite + FTS5) built by `tools/build_catalog.py`.
/// A snapshot ships in the app bundle; newer builds are pulled from the `catalog-latest` GitHub release.
actor KardsCatalogEngine {
    static let shared = KardsCatalogEngine()

    static let supportedSchemaVersion = 3
    private static let releaseBase = "https://github.com/BMK94010/PokeVaultUltra/releases/download/catalog-latest"
    private static let manifestDefaultsKey = "kards.catalog.manifest.v3"
    private static let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private var db: OpaquePointer?
    private let dbURL: URL

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        dbURL = docs.appendingPathComponent("kards_catalog.sqlite")
    }

    deinit {
        if let db { sqlite3_close(db) }
    }

    // MARK: - Install / update

    var installedManifest: KardsCatalogManifest? {
        guard let data = UserDefaults.standard.data(forKey: Self.manifestDefaultsKey) else { return nil }
        return try? JSONDecoder().decode(KardsCatalogManifest.self, from: data)
    }

    /// Opens the catalog, installing the bundled snapshot on first launch.
    @discardableResult
    func ensureReady() -> Bool {
        if db != nil { return true }
        if !FileManager.default.fileExists(atPath: dbURL.path) || installedManifest?.schemaVersion != Self.supportedSchemaVersion {
            guard let packedURL = Bundle.main.url(forResource: "kards_catalog.sqlite", withExtension: "zz"),
                  let packed = try? Data(contentsOf: packedURL),
                  (try? install(packed: packed)) != nil else { return false }
            if let manifestURL = Bundle.main.url(forResource: "kards_catalog_manifest", withExtension: "json"),
               let data = try? Data(contentsOf: manifestURL) {
                UserDefaults.standard.set(data, forKey: Self.manifestDefaultsKey)
            }
        }
        return open()
    }

    /// Downloads the latest published catalog when it differs from the installed one.
    func updateIfNeeded() async -> KardsCatalogUpdateOutcome {
        guard let manifestURL = URL(string: "\(Self.releaseBase)/manifest.json"),
              let packedURL = URL(string: "\(Self.releaseBase)/kards_catalog.sqlite.zz") else {
            return .failed("URL invalide")
        }
        do {
            var request = URLRequest(url: manifestURL)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let (manifestData, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                return .failed("Catalogue distant indisponible")
            }
            let remote = try JSONDecoder().decode(KardsCatalogManifest.self, from: manifestData)
            guard remote.schemaVersion == Self.supportedSchemaVersion else {
                return .failed("Mets à jour KARDS pour recevoir ce catalogue")
            }
            if remote.sha256 == installedManifest?.sha256, ensureReady() { return .upToDate }

            let (packed, _) = try await URLSession.shared.data(from: packedURL)
            let digest = SHA256.hash(data: packed).map { String(format: "%02x", $0) }.joined()
            guard digest == remote.sha256 else { return .failed("Téléchargement corrompu, réessaie") }
            try install(packed: packed)
            UserDefaults.standard.set(manifestData, forKey: Self.manifestDefaultsKey)
            guard open() else { return .failed("Catalogue illisible") }
            return .updated(remote)
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    private func install(packed: Data) throws {
        let raw = try (packed as NSData).decompressed(using: .zlib) as Data
        if let db { sqlite3_close(db) }
        db = nil
        let tmp = dbURL.appendingPathExtension("tmp")
        try raw.write(to: tmp, options: .atomic)
        if FileManager.default.fileExists(atPath: dbURL.path) {
            _ = try FileManager.default.replaceItemAt(dbURL, withItemAt: tmp)
        } else {
            try FileManager.default.moveItem(at: tmp, to: dbURL)
        }
    }

    private func open() -> Bool {
        if db != nil { return true }
        var handle: OpaquePointer?
        guard sqlite3_open_v2(dbURL.path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            if let handle { sqlite3_close(handle) }
            return false
        }
        db = handle
        return true
    }

    // MARK: - Queries

    private static let columns = """
        c.card_id, c.language, c.set_id, c.set_code, c.set_name, c.set_total, c.local_id, c.name, c.name_fr,
        c.name_native, c.category, c.rarity, c.variants, c.illustrator, c.dex_id, c.image_url,
        c.price_low, c.price_market, c.price_mint, c.price_reverse, c.confidence, c.liquidity,
        c.price_source, c.price_updated, c.image_source
        """

    func counts() -> (fr: Int, kr: Int) {
        guard ensureReady() else { return (0, 0) }
        var fr = 0, kr = 0
        query("SELECT language, COUNT(*) FROM cards GROUP BY language", binds: []) { stmt in
            let lang = Self.text(stmt, 0)
            let n = Int(sqlite3_column_int(stmt, 1))
            if lang == "fr" { fr = n } else if lang == "kr" { kr = n }
        }
        return (fr, kr)
    }

    func sets(language: CardLanguage) -> [KardsCatalogSet] {
        guard ensureReady() else { return [] }
        var out: [KardsCatalogSet] = []
        query("""
            SELECT set_id, MAX(set_name), COUNT(*) FROM cards WHERE language = ?
            GROUP BY set_id ORDER BY MIN(rowid) DESC
            """, binds: [language.rawValue]) { stmt in
            out.append(KardsCatalogSet(
                setId: Self.text(stmt, 0), language: language,
                name: Self.text(stmt, 1), cardCount: Int(sqlite3_column_int(stmt, 2))
            ))
        }
        return out
    }

    func cards(inSet setId: String, language: CardLanguage) -> [KardsCatalogCard] {
        select("WHERE c.set_id = ? AND c.language = ? ORDER BY c.rowid", binds: [setId, language.rawValue])
    }

    func card(id: String, language: CardLanguage) -> KardsCatalogCard? {
        select("WHERE c.card_id = ? COLLATE NOCASE AND c.language = ? LIMIT 1", binds: [id, language.rawValue]).first
    }

    /// Full-text search on names (native + French), set and number. `199/165` style queries hit the number index.
    func search(_ rawQuery: String, language: CardLanguage? = nil, limit: Int = 60) -> [KardsCatalogCard] {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        let langClause = language == nil ? "" : " AND c.language = ?"
        let langBind: [String] = language.map { [$0.rawValue] } ?? []

        if query.first?.isNumber == true {
            let number = SQLiteCatalogService.normalizeCardNumber(query)
            let local = number.localId.drop { $0 == "0" }
            var binds = [local.isEmpty ? "0" : String(local)]
            var sql = "WHERE c.normalized_number = ?"
            if let total = number.setTotal, let totalInt = Int(total) {
                sql += " AND c.set_total = ?"
                binds.append(String(totalInt))
            }
            let hits = select(sql + langClause + " ORDER BY c.price_market DESC LIMIT \(limit)", binds: binds + langBind)
            if !hits.isEmpty { return hits }
        }

        let tokens = query
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .map { "\"\($0)\"*" }
        guard !tokens.isEmpty else { return [] }
        return select("""
            JOIN cards_fts ON cards_fts.rowid = c.rowid
            WHERE cards_fts MATCH ?\(langClause)
            ORDER BY bm25(cards_fts), c.price_market DESC LIMIT \(limit)
            """, binds: [tokens.joined(separator: " ")] + langBind)
    }

    func candidates(number: String, language: CardLanguage) -> [KardsCatalogCard] {
        search(number, language: language, limit: 20)
    }

    /// Same Pokémon drawn by the same illustrator in the other language (same artwork candidates).
    func twins(of card: KardsCatalogCard, limit: Int = 12) -> [KardsCatalogCard] {
        guard let dex = card.dexId, !card.illustrator.isEmpty else { return [] }
        return select("""
            WHERE c.dex_id = ? AND c.illustrator = ? AND c.language != ?
            ORDER BY c.price_market DESC LIMIT \(limit)
            """, binds: [String(dex), card.illustrator, card.language.rawValue])
    }

    func topMovers(language: CardLanguage, limit: Int = 30) -> [KardsCatalogCard] {
        select("WHERE c.language = ? AND c.price_market > 0 ORDER BY c.price_market DESC LIMIT \(limit)",
               binds: [language.rawValue])
    }

    /// Catalog quote for a stock item, matched by API id first, then by number and name.
    func quote(apiCardId: String?, name: String, cardNumber: String?, language: CardLanguage) -> KardsQuote? {
        if let apiCardId, !apiCardId.isEmpty, let hit = card(id: apiCardId, language: language) {
            return hit.quote
        }
        guard let cardNumber, !cardNumber.isEmpty else { return nil }
        let pool = candidates(number: cardNumber, language: language)
        // Not `normalizedForSearch`: it strips Hangul, which would make every Korean name compare equal.
        func key(_ value: String) -> String {
            value.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let wanted = key(name)
        let match = pool.first {
            key($0.name) == wanted || key($0.nameFR) == wanted
        } ?? (pool.count == 1 ? pool.first : nil)
        return match?.quote
    }

    // MARK: - Sealed

    private static let sealedColumns = """
        s.product_id, s.name, s.category, s.expansion_id, s.expansion_name,
        s.price_low, s.price_market, s.price_mint, s.confidence, s.liquidity, s.price_updated, s.date_added, s.image_url, s.image_exact
        """

    func sealedCount() -> Int {
        guard ensureReady() else { return 0 }
        var n = 0
        query("SELECT COUNT(*) FROM sealed", binds: []) { n = Int(sqlite3_column_int($0, 0)) }
        return n
    }

    /// Sealed products, newest first. An empty query lists everything in the category.
    func sealed(query rawQuery: String = "", category: SealedCategory? = nil, limit: Int = 120) -> [KardsSealedProduct] {
        guard ensureReady() else { return [] }
        let tokens = rawQuery
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .map { "\"\($0)\"*" }
        var sql = "SELECT \(Self.sealedColumns) FROM sealed s"
        var binds: [String] = []
        var filters: [String] = []
        if !tokens.isEmpty {
            sql += " JOIN sealed_fts ON sealed_fts.rowid = s.product_id"
            filters.append("sealed_fts MATCH ?")
            binds.append(tokens.joined(separator: " "))
        }
        if let category {
            filters.append("s.category = ?")
            binds.append(category.rawValue)
        }
        if !filters.isEmpty { sql += " WHERE " + filters.joined(separator: " AND ") }
        sql += " ORDER BY s.date_added DESC, s.price_market DESC LIMIT \(limit)"
        var out: [KardsSealedProduct] = []
        query(sql, binds: binds) { out.append(Self.readSealed($0)) }
        return out
    }

    func sealed(inExpansion expansionId: Int) -> [KardsSealedProduct] {
        guard ensureReady() else { return [] }
        var out: [KardsSealedProduct] = []
        query("SELECT \(Self.sealedColumns) FROM sealed s WHERE s.expansion_id = ? ORDER BY s.price_market DESC",
              binds: [String(expansionId)]) { out.append(Self.readSealed($0)) }
        return out
    }

    private static func readSealed(_ stmt: OpaquePointer?) -> KardsSealedProduct {
        var quote: KardsQuote?
        if let market = optionalDouble(stmt, 6), market > 0 {
            quote = KardsQuote(
                quickSaleEUR: optionalDouble(stmt, 5) ?? market * 0.8,
                marketEUR: market,
                mintEUR: optionalDouble(stmt, 7) ?? market * 1.15,
                reverseMarketEUR: nil,
                confidence: KardsQuoteConfidence(rawValue: text(stmt, 8)) ?? .b,
                liquidity: Int(sqlite3_column_int(stmt, 9)),
                source: "cardmarket",
                updatedAt: isoFormatter.date(from: text(stmt, 10))
            )
        }
        return KardsSealedProduct(
            productId: Int(sqlite3_column_int(stmt, 0)),
            name: text(stmt, 1),
            category: SealedCategory(rawValue: text(stmt, 2)) ?? .other,
            expansionId: Int(sqlite3_column_int(stmt, 3)),
            expansionName: text(stmt, 4),
            quote: quote,
            dateAdded: text(stmt, 11),
            imageURL: text(stmt, 12),
            imageIsExact: sqlite3_column_int(stmt, 13) == 1
        )
    }

    // MARK: - SQLite plumbing

    private func select(_ tail: String, binds: [String]) -> [KardsCatalogCard] {
        guard ensureReady() else { return [] }
        var out: [KardsCatalogCard] = []
        query("SELECT \(Self.columns) FROM cards c \(tail)", binds: binds) { stmt in
            out.append(Self.readCard(stmt))
        }
        return out
    }

    private func query(_ sql: String, binds: [String], row: (OpaquePointer?) -> Void) {
        guard let db else { return }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }
        for (index, value) in binds.enumerated() {
            sqlite3_bind_text(stmt, Int32(index + 1), value, -1, Self.sqliteTransient)
        }
        while sqlite3_step(stmt) == SQLITE_ROW {
            row(stmt)
        }
    }

    private static func text(_ stmt: OpaquePointer?, _ index: Int32) -> String {
        sqlite3_column_text(stmt, index).map { String(cString: $0) } ?? ""
    }

    private static func optionalDouble(_ stmt: OpaquePointer?, _ index: Int32) -> Double? {
        sqlite3_column_type(stmt, index) == SQLITE_NULL ? nil : sqlite3_column_double(stmt, index)
    }

    private static let isoFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static func readCard(_ stmt: OpaquePointer?) -> KardsCatalogCard {
        var quote: KardsQuote?
        if let market = optionalDouble(stmt, 17), market > 0,
           let confidence = KardsQuoteConfidence(rawValue: text(stmt, 20)) {
            quote = KardsQuote(
                quickSaleEUR: optionalDouble(stmt, 16) ?? market * 0.8,
                marketEUR: market,
                mintEUR: optionalDouble(stmt, 18) ?? market * 1.15,
                reverseMarketEUR: optionalDouble(stmt, 19),
                confidence: confidence,
                liquidity: Int(sqlite3_column_int(stmt, 21)),
                source: text(stmt, 22),
                updatedAt: isoFormatter.date(from: text(stmt, 23))
            )
        }
        let dexIsNull = sqlite3_column_type(stmt, 14) == SQLITE_NULL
        return KardsCatalogCard(
            cardId: text(stmt, 0),
            language: CardLanguage(rawValue: text(stmt, 1)) ?? .fr,
            setId: text(stmt, 2),
            setCode: text(stmt, 3),
            setName: text(stmt, 4),
            setTotal: Int(sqlite3_column_int(stmt, 5)),
            localId: text(stmt, 6),
            name: text(stmt, 7),
            nameFR: text(stmt, 8),
            hasNativeName: sqlite3_column_int(stmt, 9) == 1,
            category: text(stmt, 10),
            rarity: text(stmt, 11),
            variants: text(stmt, 12).split(separator: ",").map(String.init),
            illustrator: text(stmt, 13),
            dexId: dexIsNull ? nil : Int(sqlite3_column_int(stmt, 14)),
            imageURL: text(stmt, 15),
            imageSource: text(stmt, 24),
            quote: quote
        )
    }
}

// MARK: - Live consensus (same rules as tools/build_catalog.py)

enum KardsQuoteConsensus {
    private struct Blend {
        let quick: Double
        let market: Double
        let mint: Double
        let sources: Int
        let spread: Double
    }

    /// Weighted blend of avg7 (45 %), trend (35 %) and avg30 (20 %), dropping any value more than 65 % away from the median.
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

extension KardsCatalogEngine {
    /// Photo of the sealed product whose name matches exactly (used for sealed items already in stock).
    func sealedImageURL(named name: String) -> String? {
        guard ensureReady() else { return nil }
        return sealed(query: name, limit: 5).first { $0.name.caseInsensitiveCompare(name) == .orderedSame && !$0.imageURL.isEmpty }?.imageURL
    }
}
