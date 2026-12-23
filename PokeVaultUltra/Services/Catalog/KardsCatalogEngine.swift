import Foundation
import SQLite3
import CryptoKit

/// Offline catalog (SQLite + FTS5) built by `tools/build_catalog.py`.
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
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        dbURL = docs.appendingPathComponent("kards_catalog.sqlite")
    }

    deinit {
        if let db { sqlite3_close(db) }
    }

    var installedManifest: KardsCatalogManifest? {
        guard let data = UserDefaults.standard.data(forKey: Self.manifestDefaultsKey) else { return nil }
        return try? JSONDecoder().decode(KardsCatalogManifest.self, from: data)
    }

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

    // MARK: - SQLite plumbing

    func select(_ tail: String, binds: [String]) -> [KardsCatalogCard] {
        guard ensureReady() else { return [] }
        var out: [KardsCatalogCard] = []
        query("SELECT \(Self.cardColumns) FROM cards c \(tail)", binds: binds) { stmt in
            out.append(Self.readCard(stmt))
        }
        return out
    }

    func query(_ sql: String, binds: [String], row: (OpaquePointer?) -> Void) {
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

    static func text(_ stmt: OpaquePointer?, _ index: Int32) -> String {
        sqlite3_column_text(stmt, index).map { String(cString: $0) } ?? ""
    }

    static func optionalDouble(_ stmt: OpaquePointer?, _ index: Int32) -> Double? {
        sqlite3_column_type(stmt, index) == SQLITE_NULL ? nil : sqlite3_column_double(stmt, index)
    }

    static let isoFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    static func readSealed(_ stmt: OpaquePointer?) -> KardsSealedProduct {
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

    static func readCard(_ stmt: OpaquePointer?) -> KardsCatalogCard {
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
