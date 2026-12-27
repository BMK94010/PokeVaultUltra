import Foundation
import SwiftData

/// Imports sales from a CSV (e.g. built by Devin from Vinted / Cardmarket sale e-mails).
/// Columns: date;article;montant;acheteur;commande;plateforme — a sale whose order reference already exists is skipped.
enum SalesCSVService {
    struct Row: Equatable {
        var date: Date
        var itemName: String
        var amountEUR: Double
        var buyer: String
        var orderRef: String
        var channel: SaleChannel
        var isPersonal = false
    }

    static func parse(_ text: String) -> [Row] {
        let lines = text.replacingOccurrences(of: "\u{FEFF}", with: "")
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard let first = lines.first else { return [] }
        let separator: Character = first.filter { $0 == ";" }.count >= first.filter { $0 == "," }.count ? ";" : ","
        let columns = StockCSVService.split(first, separator).map { $0.lowercased() }
        func index(_ names: [String]) -> Int? { columns.firstIndex { names.contains($0) } }
        guard let itemIdx = index(["article", "item", "nom", "name"]),
              let amountIdx = index(["montant", "amount", "prix", "price", "total"]) else { return [] }
        let dateIdx = index(["date"])
        let buyerIdx = index(["acheteur", "buyer", "client"])
        let refIdx = index(["commande", "order", "référence", "reference", "ref"])
        let channelIdx = index(["plateforme", "platform", "canal", "channel"])
        return lines.dropFirst().compactMap { line in
            let f = StockCSVService.split(line, separator)
            func value(_ i: Int?) -> String { i.flatMap { $0 < f.count ? f[$0] : nil } ?? "" }
            let item = value(itemIdx)
            let amount = StockCSVService.double(value(amountIdx))
            guard !item.isEmpty, amount > 0 else { return nil }
            return Row(date: date(value(dateIdx)) ?? Date(), itemName: item, amountEUR: amount,
                       buyer: value(buyerIdx), orderRef: value(refIdx), channel: channel(value(channelIdx)))
        }
    }

    static func date(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        for formatter in formatters {
            if let date = formatter.date(from: trimmed) { return date }
        }
        return nil
    }

    private static let formatters: [DateFormatter] =
        ["yyyy-MM-dd", "dd/MM/yyyy", "yyyy-MM-dd HH:mm", "dd/MM/yyyy HH:mm"].map { format in
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "fr_FR")
            formatter.timeZone = TimeZone(identifier: "Europe/Paris")
            formatter.dateFormat = format
            return formatter
        }

    static func channel(_ raw: String) -> SaleChannel {
        let s = raw.lowercased()
        if s.contains("cardmarket") { return .cardmarket }
        if s.contains("leboncoin") { return .leboncoin }
        if s.isEmpty || s.contains("vinted") { return .vinted }
        return .autre
    }

    /// Inserts new sales; returns (added, skippedAsDuplicate).
    @MainActor
    static func importRows(_ rows: [Row], existing: [SaleRecord], context: ModelContext) -> (added: Int, skipped: Int) {
        var knownRefs = Set(existing.compactMap { $0.vintedOrderRef }.filter { !$0.isEmpty })
        var knownKeys = Set(existing.map { key($0.itemName, $0.grossAmountEUR, $0.date) })
        let year = Calendar.current.component(.year, from: Date())
        var added = 0
        var skipped = 0
        for row in rows {
            let rowKey = key(row.itemName, row.amountEUR, row.date)
            if (!row.orderRef.isEmpty && knownRefs.contains(row.orderRef)) || knownKeys.contains(rowKey) {
                skipped += 1
                continue
            }
            let sale = SaleRecord(
                receiptNumber: String(format: "REC-%d-%04d", year, existing.count + added + 1),
                date: row.date,
                itemName: row.itemName,
                grossAmountEUR: row.amountEUR,
                channel: row.channel,
                buyerName: row.buyer,
                notes: "Importé depuis les e-mails de vente"
            )
            sale.vintedOrderRef = row.orderRef.isEmpty ? nil : row.orderRef
            sale.buyerHandle = row.buyer.isEmpty ? nil : row.buyer
            sale.isPersonal = row.isPersonal
            context.insert(sale)
            knownRefs.insert(row.orderRef)
            knownKeys.insert(rowKey)
            added += 1
        }
        if added > 0 { KardsPersistence.save(context) }
        return (added, skipped)
    }

    private static func key(_ name: String, _ amount: Double, _ date: Date) -> String {
        "\(name.lowercased())|\(Int((amount * 100).rounded()))|\(Calendar.current.startOfDay(for: date).timeIntervalSince1970)"
    }
}
