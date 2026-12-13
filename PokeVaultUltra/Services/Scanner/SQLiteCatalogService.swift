import Foundation
import SQLite3

/// Supported TCGdex catalog languages for offline SQLite sync
enum CatalogLanguage: String, CaseIterable, Identifiable, Sendable {
    case fr = "fr"
    case en = "en"
    case ja = "ja"
    case ko = "ko"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .fr: return "Français (FR)"
        case .en: return "English (EN)"
        case .ja: return "日本語 (JA)"
        case .ko: return "한국어 (KO)"
        }
    }

    var shortBadge: String { rawValue.uppercased() }

    var cardLanguage: CardLanguage {
        switch self {
        case .fr: return .fr
        case .en: return .en
        case .ja: return .jp
        case .ko: return .kr
        }
    }
}

/// Normalized representation of any Pokémon card number format
struct NormalizedCardNumber: Equatable, Sendable {
    let raw: String
    /// Canonical searchable local number (e.g. "4", "25", "215", "TG05", "GG01", "SV12", "SWSH260", "SVP085", "S-P", "SV-P")
    let localId: String
    /// Optional official set total denominator (e.g. "102", "198", "165", "TG30", "GG70", "SV122")
    let setTotal: String?
    /// True for promo formats (SWSH..., SVP..., S-P, SV-P)
    let isPromo: Bool
}

/// SQLite3-backed offline multi-language Pokémon catalog (`catalog_cards`) powered by TCGdex API (0 €)
actor SQLiteCatalogService {
    static let shared = SQLiteCatalogService()

    private var db: OpaquePointer?
    private let dbURL: URL

    init(databaseURL: URL? = nil) {
        if let databaseURL {
            self.dbURL = databaseURL
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            self.dbURL = docs.appendingPathComponent("pokevault_catalog_v6.sqlite")
        }
        Self.openAndMigrate(at: self.dbURL, handle: &self.db)
    }

    deinit {
        if let db {
            sqlite3_close(db)
        }
    }

    private static func openAndMigrate(at url: URL, handle: inout OpaquePointer?) {
        guard sqlite3_open(url.path, &handle) == SQLITE_OK, let db = handle else { return }
        let schemaSQL = """
        PRAGMA journal_mode = WAL;
        PRAGMA synchronous = NORMAL;
        CREATE TABLE IF NOT EXISTS catalog_cards (
            card_id TEXT NOT NULL,
            local_id TEXT NOT NULL,
            normalized_number TEXT NOT NULL,
            set_id TEXT NOT NULL,
            set_code TEXT NOT NULL,
            set_name TEXT NOT NULL,
            set_total INTEGER NOT NULL DEFAULT 0,
            name TEXT NOT NULL,
            hp INTEGER NOT NULL DEFAULT 0,
            rarity TEXT NOT NULL DEFAULT '',
            language TEXT NOT NULL,
            image_url TEXT NOT NULL DEFAULT '',
            PRIMARY KEY (card_id, language)
        );
        CREATE INDEX IF NOT EXISTS idx_catalog_local_id ON catalog_cards(local_id);
        CREATE INDEX IF NOT EXISTS idx_catalog_normalized ON catalog_cards(normalized_number);
        CREATE INDEX IF NOT EXISTS idx_catalog_set_code ON catalog_cards(set_code);
        CREATE INDEX IF NOT EXISTS idx_catalog_name ON catalog_cards(name);
        CREATE INDEX IF NOT EXISTS idx_catalog_lang ON catalog_cards(language);
        """
        sqlite3_exec(db, schemaSQL, nil, nil, nil)
    }

    // MARK: - Number Normalization & OCR Error Correction

    /// Normalizes all Pokémon card number formats:
    /// `4/102`, `025/198`, `215/165`, `TG05/TG30`, `GG01/GG70`, `SV12/SV122`, `SWSH260`, `SVP 085`, `S-P`, `SV-P`.
    nonisolated static func normalizeCardNumber(_ raw: String) -> NormalizedCardNumber {
        let trimmed = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
            .replacingOccurrences(of: "\\", with: "/")

        // Promo detection: SWSH..., SVP..., S-P, SV-P
        let compact = trimmed.replacingOccurrences(of: " ", with: "")
        if compact.hasPrefix("SWSH") || compact.hasPrefix("SVP") || compact.hasSuffix("S-P") || compact.hasSuffix("SV-P") || compact == "S-P" || compact == "SV-P" {
            return NormalizedCardNumber(raw: raw, localId: compact, setTotal: nil, isPromo: true)
        }

        let parts = compact.split(separator: "/", maxSplits: 1).map(String.init)
        let leftRaw = parts.first ?? compact
        let rightRaw = parts.count > 1 ? parts[1] : nil

        let normalizedLeft = normalizeSide(leftRaw)
        let normalizedRight = rightRaw.map { normalizeSide($0) }

        return NormalizedCardNumber(
            raw: raw,
            localId: normalizedLeft,
            setTotal: normalizedRight,
            isPromo: false
        )
    }

    private nonisolated static func normalizeSide(_ side: String) -> String {
        // Keep TG/GG/SV/RC/SM/XY prefixes intact, strip leading zeros only on pure numeric tokens
        let prefixes = ["TG", "GG", "SV", "RC", "SH", "SL"]
        for p in prefixes {
            if side.hasPrefix(p) {
                let rest = String(side.dropFirst(p.count))
                let fixedDigits = fixDigitsOnly(rest)
                return p + fixedDigits
            }
        }
        // Pure numeric or OCR-noisy numeric
        let fixed = fixDigitsOnly(side)
        if let intVal = Int(fixed) {
            return String(intVal)
        }
        return side
    }

    private nonisolated static func fixDigitsOnly(_ token: String) -> String {
        var out = ""
        for ch in token {
            switch ch {
            case "O", "Q", "D": out.append("0")
            case "I", "L", "|": out.append("1")
            case "S": out.append("5")
            case "B": out.append("8")
            case "Z": out.append("2")
            default: out.append(ch)
            }
        }
        return out
    }

    /// Generates OCR-tolerant lookup variants (`O↔0`, `I/l↔1`, `S↔5`, `B↔8`, leading zeros `004↔4`)
    nonisolated static func ocrNumberVariants(from raw: String) -> [String] {
        let norm = normalizeCardNumber(raw)
        var variants = Set<String>()
        variants.insert(norm.localId)
        variants.insert(raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())

        if let num = Int(norm.localId) {
            variants.insert(String(num))
            variants.insert(String(format: "%02d", num))
            variants.insert(String(format: "%03d", num))
        }

        // Prefix digit variants (e.g. TG5 vs TG05)
        for prefix in ["TG", "GG", "SV"] where norm.localId.hasPrefix(prefix) {
            let suffix = String(norm.localId.dropFirst(prefix.count))
            if let num = Int(suffix) {
                variants.insert("\(prefix)\(num)")
                variants.insert("\(prefix)\(String(format: "%02d", num))")
            }
        }
        return Array(variants)
    }

    // MARK: - Counts & Upsert

    func countCards(language: CatalogLanguage? = nil) -> Int {
        guard let db else { return 0 }
        let sql = language == nil
            ? "SELECT COUNT(*) FROM catalog_cards;"
            : "SELECT COUNT(*) FROM catalog_cards WHERE language = ?;"
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return 0 }
        if let language {
            sqlite3_bind_text(stmt, 1, (language.rawValue as NSString).utf8String, -1, nil)
        }
        if sqlite3_step(stmt) == SQLITE_ROW {
            return Int(sqlite3_column_int(stmt, 0))
        }
        return 0
    }

    func countsByLanguage() -> [CatalogLanguage: Int] {
        var result: [CatalogLanguage: Int] = [:]
        for lang in CatalogLanguage.allCases {
            result[lang] = countCards(language: lang)
        }
        return result
    }

    struct CatalogCardRow: Sendable {
        let cardId: String
        let localId: String
        let setId: String
        let setCode: String
        let setName: String
        let setTotal: Int
        let name: String
        let hp: Int
        let rarity: String
        let language: String
        let imageURL: String
    }

    func upsertBatch(_ rows: [CatalogCardRow]) {
        guard let db, !rows.isEmpty else { return }
        sqlite3_exec(db, "BEGIN TRANSACTION;", nil, nil, nil)
        let sql = """
        INSERT OR REPLACE INTO catalog_cards
        (card_id, local_id, normalized_number, set_id, set_code, set_name, set_total, name, hp, rarity, language, image_url)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        """
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            for row in rows {
                let norm = Self.normalizeCardNumber(row.localId).localId
                sqlite3_reset(stmt)
                sqlite3_bind_text(stmt, 1, (row.cardId as NSString).utf8String, -1, nil)
                sqlite3_bind_text(stmt, 2, (row.localId as NSString).utf8String, -1, nil)
                sqlite3_bind_text(stmt, 3, (norm as NSString).utf8String, -1, nil)
                sqlite3_bind_text(stmt, 4, (row.setId as NSString).utf8String, -1, nil)
                sqlite3_bind_text(stmt, 5, (row.setCode.uppercased() as NSString).utf8String, -1, nil)
                sqlite3_bind_text(stmt, 6, (row.setName as NSString).utf8String, -1, nil)
                sqlite3_bind_int(stmt, 7, Int32(row.setTotal))
                sqlite3_bind_text(stmt, 8, (row.name as NSString).utf8String, -1, nil)
                sqlite3_bind_int(stmt, 9, Int32(row.hp))
                sqlite3_bind_text(stmt, 10, (row.rarity as NSString).utf8String, -1, nil)
                sqlite3_bind_text(stmt, 11, (row.language as NSString).utf8String, -1, nil)
                sqlite3_bind_text(stmt, 12, (row.imageURL as NSString).utf8String, -1, nil)
                sqlite3_step(stmt)
            }
        }
        sqlite3_finalize(stmt)
        sqlite3_exec(db, "COMMIT;", nil, nil, nil)
    }

    // MARK: - TCGdex Multi-Language Sync (FR / EN / JA / KO)

    private struct TCGdexSetBrief: Decodable {
        let id: String
        let name: String
    }

    private struct TCGdexSetFull: Decodable {
        struct CardCount: Decodable {
            let official: Int?
            let total: Int?
        }
        struct CardBrief: Decodable {
            let id: String
            let localId: String
            let name: String
            let image: String?
        }
        let id: String
        let name: String
        let abbreviation: Abbreviation?
        let cardCount: CardCount?
        let cards: [CardBrief]?

        struct Abbreviation: Decodable {
            let official: String?
        }
    }

    /// Synchronizes an entire language catalog from TCGdex (`https://api.tcgdex.net/v2/{lang}/sets`) into SQLite3
    func syncLanguage(
        _ language: CatalogLanguage,
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async throws -> Int {
        let setsURL = URL(string: "https://api.tcgdex.net/v2/\(language.rawValue)/sets")!
        let (setsData, _) = try await URLSession.shared.data(from: setsURL)
        let sets = try JSONDecoder().decode([TCGdexSetBrief].self, from: setsData)
        guard !sets.isEmpty else { return 0 }

        var insertedTotal = 0
        for (idx, setBrief) in sets.enumerated() {
            let progress = Double(idx + 1) / Double(sets.count)
            onProgress(progress, "\(language.shortBadge) · \(setBrief.name) (\(idx + 1)/\(sets.count))")
            guard let detailURL = URL(string: "https://api.tcgdex.net/v2/\(language.rawValue)/sets/\(setBrief.id)") else { continue }
            guard let (detailData, _) = try? await URLSession.shared.data(from: detailURL),
                  let fullSet = try? JSONDecoder().decode(TCGdexSetFull.self, from: detailData),
                  let cards = fullSet.cards else { continue }

            let setTotal = fullSet.cardCount?.official ?? fullSet.cardCount?.total ?? cards.count
            let setCode = fullSet.abbreviation?.official ?? fullSet.id.uppercased()

            let rows = cards.map { c in
                let img = c.image.map { $0.hasSuffix(".webp") || $0.hasSuffix(".png") ? $0 : "\($0)/high.webp" } ?? ""
                return CatalogCardRow(
                    cardId: c.id,
                    localId: c.localId,
                    setId: fullSet.id,
                    setCode: setCode,
                    setName: fullSet.name,
                    setTotal: setTotal,
                    name: c.name,
                    hp: 0,
                    rarity: "",
                    language: language.rawValue,
                    imageURL: img
                )
            }
            upsertBatch(rows)
            insertedTotal += rows.count
        }
        return insertedTotal
    }

    // MARK: - Smart Disambiguating Search (Number + SetTotal/SetCode + Name + HP)

    func matchCandidates(
        rawNumber: String?,
        candidateName: String?,
        hp: Int?,
        setCode: String?,
        language: CatalogLanguage?,
        limit: Int = 5
    ) -> [MatchedCardCandidate] {
        guard let db else { return [] }
        var rows: [CatalogCardRow] = []

        if let rawNumber, !rawNumber.isEmpty {
            let norm = Self.normalizeCardNumber(rawNumber)
            let variants = Self.ocrNumberVariants(from: rawNumber)
            let placeholders = variants.map { _ in "?" }.joined(separator: ",")
            var sql = """
            SELECT card_id, local_id, set_id, set_code, set_name, set_total, name, hp, rarity, language, image_url
            FROM catalog_cards
            WHERE (normalized_number IN (\(placeholders)) OR local_id IN (\(placeholders)))
            """
            if language != nil {
                sql += " AND language = ?"
            }
            sql += " LIMIT 80;"

            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                var bindIdx: Int32 = 1
                for v in variants {
                    sqlite3_bind_text(stmt, bindIdx, (v as NSString).utf8String, -1, nil)
                    bindIdx += 1
                }
                for v in variants {
                    sqlite3_bind_text(stmt, bindIdx, (v as NSString).utf8String, -1, nil)
                    bindIdx += 1
                }
                if let language {
                    sqlite3_bind_text(stmt, bindIdx, (language.rawValue as NSString).utf8String, -1, nil)
                }
                while sqlite3_step(stmt) == SQLITE_ROW {
                    rows.append(Self.readRow(stmt))
                }
            }
            sqlite3_finalize(stmt)

            // Score and disambiguate using set_total, set_code, name and HP
            let targetTotal = norm.setTotal.flatMap(Int.init)
            let queryName = (candidateName ?? "").lowercased().folding(options: .diacriticInsensitive, locale: .current)
            let queryCode = (setCode ?? "").uppercased()

            let scored = rows.map { row -> MatchedCardCandidate in
                var score = 0.55
                if row.localId.uppercased() == norm.localId || Self.normalizeCardNumber(row.localId).localId == norm.localId {
                    score += 0.15
                }
                if let targetTotal, row.setTotal == targetTotal {
                    score += 0.18
                }
                if !queryCode.isEmpty && (row.setCode.uppercased() == queryCode || row.setId.uppercased() == queryCode) {
                    score += 0.15
                }
                if !queryName.isEmpty {
                    let rowName = row.name.lowercased().folding(options: .diacriticInsensitive, locale: .current)
                    if rowName == queryName {
                        score += 0.22
                    } else if rowName.contains(queryName) || queryName.contains(rowName) {
                        score += 0.14
                    }
                }
                if let hp, hp > 0, row.hp > 0, row.hp == hp {
                    score += 0.08
                }
                return MatchedCardCandidate(
                    id: row.cardId,
                    name: row.name,
                    setName: row.setName,
                    setId: row.setId,
                    cardNumber: row.setTotal > 0 ? "\(row.localId)/\(row.setTotal)" : row.localId,
                    rarity: row.rarity.isEmpty ? nil : row.rarity,
                    imageURL: row.imageURL.isEmpty ? nil : row.imageURL,
                    estimatedEUR: 0,
                    confidenceScore: min(0.99, score)
                )
            }
            .sorted { $0.confidenceScore > $1.confidenceScore }

            if !scored.isEmpty {
                return Array(scored.prefix(limit))
            }
        }

        // Fallback: name-only SQLite indexed lookup
        if let candidateName, candidateName.count >= 3 {
            var sql = """
            SELECT card_id, local_id, set_id, set_code, set_name, set_total, name, hp, rarity, language, image_url
            FROM catalog_cards
            WHERE name LIKE ?
            """
            if language != nil { sql += " AND language = ?" }
            sql += " LIMIT ?;"
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_text(stmt, 1, ("%\(candidateName)%" as NSString).utf8String, -1, nil)
                if let language {
                    sqlite3_bind_text(stmt, 2, (language.rawValue as NSString).utf8String, -1, nil)
                    sqlite3_bind_int(stmt, 3, Int32(limit))
                } else {
                    sqlite3_bind_int(stmt, 2, Int32(limit))
                }
                while sqlite3_step(stmt) == SQLITE_ROW {
                    rows.append(Self.readRow(stmt))
                }
            }
            sqlite3_finalize(stmt)

            return rows.prefix(limit).map { row in
                MatchedCardCandidate(
                    id: row.cardId,
                    name: row.name,
                    setName: row.setName,
                    setId: row.setId,
                    cardNumber: row.setTotal > 0 ? "\(row.localId)/\(row.setTotal)" : row.localId,
                    rarity: row.rarity.isEmpty ? nil : row.rarity,
                    imageURL: row.imageURL.isEmpty ? nil : row.imageURL,
                    estimatedEUR: 0,
                    confidenceScore: 0.68
                )
            }
        }

        return []
    }

    private static func readRow(_ stmt: OpaquePointer?) -> CatalogCardRow {
        func colStr(_ i: Int32) -> String {
            guard let ptr = sqlite3_column_text(stmt, i) else { return "" }
            return String(cString: ptr)
        }
        return CatalogCardRow(
            cardId: colStr(0),
            localId: colStr(1),
            setId: colStr(2),
            setCode: colStr(3),
            setName: colStr(4),
            setTotal: Int(sqlite3_column_int(stmt, 5)),
            name: colStr(6),
            hp: Int(sqlite3_column_int(stmt, 7)),
            rarity: colStr(8),
            language: colStr(9),
            imageURL: colStr(10)
        )
    }
}
