import Foundation
import SQLite3

extension KardsCatalogEngine {
    static let cardColumns = """
        c.card_id, c.language, c.set_id, c.set_code, c.set_name, c.set_total, c.local_id, c.name, c.name_fr,
        c.name_native, c.category, c.rarity, c.variants, c.illustrator, c.dex_id, c.image_url,
        c.price_low, c.price_market, c.price_mint, c.price_reverse, c.confidence, c.liquidity,
        c.price_source, c.price_updated, c.image_source
        """

    static let sealedColumns = """
        s.product_id, s.name, s.category, s.expansion_id, s.expansion_name,
        s.price_low, s.price_market, s.price_mint, s.confidence, s.liquidity, s.price_updated, s.date_added, s.image_url, s.image_exact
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

    func quote(apiCardId: String?, name: String, cardNumber: String?, language: CardLanguage) -> KardsQuote? {
        if let apiCardId, !apiCardId.isEmpty, let hit = card(id: apiCardId, language: language) {
            return hit.quote
        }
        guard let cardNumber, !cardNumber.isEmpty else { return nil }
        let pool = candidates(number: cardNumber, language: language)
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

    func sealedCount() -> Int {
        guard ensureReady() else { return 0 }
        var n = 0
        query("SELECT COUNT(*) FROM sealed", binds: []) { n = Int(sqlite3_column_int($0, 0)) }
        return n
    }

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

    func sealedImageURL(named name: String) -> String? {
        guard ensureReady() else { return nil }
        return sealed(query: name, limit: 5).first { $0.name.caseInsensitiveCompare(name) == .orderedSame && !$0.imageURL.isEmpty }?.imageURL
    }
}
