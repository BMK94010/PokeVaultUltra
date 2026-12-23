import Foundation
import SwiftData

/// Stock ⇄ CSV (separator « ; », Excel / Numbers FR). Import also accepts « , » and Cardmarket-style English headers.
enum StockCSVService {
    static let header = ["Nom", "Série", "Numéro", "Langue", "État", "Quantité", "PRU", "Cote", "Prix vente", "Marge %", "Emplacement"]

    struct Row: Equatable {
        var name: String
        var setName: String
        var number: String
        var language: String
        var quantity: Int
        var purchase: Double
        var quote: Double
        var location: String
    }

    static func export(_ items: [StockItem]) -> String {
        var lines = [header.joined(separator: ";")]
        for item in items {
            let sale = item.effectiveSalePriceUnit
            let margin = item.purchasePriceUnit > 0 ? (sale - item.purchasePriceUnit) / item.purchasePriceUnit * 100 : 0
            let fields: [String] = [
                item.name, item.setName, item.cardNumber ?? "", item.language.shortCode, item.condition.label,
                String(item.quantity), number(item.purchasePriceUnit), number(item.marketQuoteUnit),
                number(sale), number(margin), item.storageLocation
            ]
            lines.append(fields.map(escape).joined(separator: ";"))
        }
        return lines.joined(separator: "\n")
    }

    static func writeFile(_ items: [StockItem]) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("KARDS-stock-\(Date().formatted(.iso8601.year().month().day())).csv")
        try Data(("\u{FEFF}" + export(items)).utf8).write(to: url, options: .atomic)
        return url
    }

    static func parse(_ text: String) -> [Row] {
        let lines = text.replacingOccurrences(of: "\u{FEFF}", with: "")
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard let first = lines.first else { return [] }
        let separator: Character = first.filter { $0 == ";" }.count >= first.filter { $0 == "," }.count ? ";" : ","
        let columns = split(first, separator).map { $0.lowercased() }
        func index(_ names: [String]) -> Int? { columns.firstIndex { names.contains($0) } }
        guard let nameIdx = index(["nom", "name", "product name", "productname", "carte"]) else { return [] }
        let setIdx = index(["série", "serie", "set", "expansion", "extension"])
        let numIdx = index(["numéro", "numero", "number", "collector number", "n°"])
        let langIdx = index(["langue", "language", "lang"])
        let qtyIdx = index(["quantité", "quantite", "quantity", "qty", "amount"])
        let pruIdx = index(["pru", "prix achat", "purchase price", "achat"])
        let quoteIdx = index(["cote", "price", "prix", "market price"])
        let locIdx = index(["emplacement", "location", "classeur"])
        return lines.dropFirst().compactMap { line in
            let f = split(line, separator)
            func value(_ i: Int?) -> String { i.flatMap { $0 < f.count ? f[$0] : nil } ?? "" }
            let name = value(nameIdx)
            guard !name.isEmpty else { return nil }
            return Row(
                name: name, setName: value(setIdx), number: value(numIdx), language: value(langIdx),
                quantity: max(1, Int(value(qtyIdx)) ?? 1),
                purchase: double(value(pruIdx)), quote: double(value(quoteIdx)), location: value(locIdx)
            )
        }
    }

    /// Inserts rows as new stock items (KR or unknown languages fall back to FR). Returns the number added.
    @MainActor
    static func importRows(_ rows: [Row], into context: ModelContext) -> Int {
        for row in rows {
            let lang = row.language.uppercased()
            let item = StockItem(
                name: row.name,
                setName: row.setName,
                cardNumber: row.number.isEmpty ? nil : row.number,
                language: lang.hasPrefix("J") ? .jp : .fr,
                storageLocation: row.location,
                quantity: row.quantity
            )
            item.purchasePriceUnit = row.purchase
            item.marketQuoteUnit = row.quote
            context.insert(item)
        }
        KardsPersistence.save(context)
        return rows.count
    }

    private static func number(_ value: Double) -> String {
        String(format: "%.2f", value).replacingOccurrences(of: ".", with: ",")
    }

    private static func double(_ raw: String) -> Double {
        Double(raw.replacingOccurrences(of: "€", with: "").replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    private static func escape(_ field: String) -> String {
        guard field.contains(";") || field.contains("\"") || field.contains("\n") else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func split(_ line: String, _ separator: Character) -> [String] {
        var fields: [String] = []
        var current = ""
        var inQuotes = false
        var iterator = Array(line).makeIterator()
        while let ch = iterator.next() {
            if ch == "\"" {
                if inQuotes, let next = iterator.next() {
                    if next == "\"" { current.append("\"") } else {
                        inQuotes = false
                        if next == separator { fields.append(current); current = "" } else { current.append(next) }
                    }
                } else {
                    inQuotes.toggle()
                }
            } else if ch == separator && !inQuotes {
                fields.append(current)
                current = ""
            } else {
                current.append(ch)
            }
        }
        fields.append(current)
        return fields.map { $0.trimmingCharacters(in: .whitespaces) }
    }
}
