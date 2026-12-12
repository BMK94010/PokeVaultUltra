import Foundation

enum CSVExportManager {
    private static let utf8BOM = "\u{FEFF}"

    static func exportStockCSV(items: [StockItem]) -> String {
        let header = [
            "Stock", "Type", "Nom", "Extension", "Numéro", "Rareté",
            "Langue", "État", "Variante", "Emplacement", "Quantité",
            "PRU (€)", "Cote CM (€)", "Prix Cible (€)", "Remise (%)",
            "Valeur Totale (€)", "Vinted", "Cardmarket", "Leboncoin", "Notes"
        ].joined(separator: ";")

        let rows = items.map { item in
            [
                item.stockBucket.label,
                item.itemType.label,
                item.name,
                item.setName,
                item.cardNumber ?? "",
                item.rarity ?? "",
                item.language.shortCode,
                item.condition.code,
                item.variant.label,
                item.storageLocation,
                String(item.quantity),
                formatDecimalFR(item.purchasePriceUnit),
                formatDecimalFR(item.marketQuoteUnit),
                formatDecimalFR(item.targetSalePriceUnit),
                formatDecimalFR(item.discountPercent),
                formatDecimalFR(item.totalMarketValue),
                item.isListedOnVinted ? "Oui" : "Non",
                item.isListedOnCardmarket ? "Oui" : "Non",
                item.isListedOnLeboncoin ? "Oui" : "Non",
                item.notes
            ]
            .map(\.csvEscaped)
            .joined(separator: ";")
        }

        return utf8BOM + ([header] + rows).joined(separator: "\r\n")
    }

    static func exportReceiptsBookCSV(sales: [SaleRecord], urssafRatePercent: Double = 12.3) -> String {
        let header = [
            "N° Recette", "Date", "Article", "Extension", "Qté",
            "Canal", "Acheteur", "Brut (€)", "Frais Plateforme (€)",
            "Port (€)", "Fournitures (€)", "PRU Total (€)",
            "URSSAF (€)", "Bénéfice Net (€)", "Notes"
        ].joined(separator: ";")

        let rows = sales.sorted { $0.date > $1.date }.map { sale in
            let urssaf = sale.grossAmountEUR * (urssafRatePercent / 100.0)
            let net = sale.netProfitAfterURSSAF(ratePercent: urssafRatePercent)
            return [
                sale.receiptNumber,
                sale.date.formattedShortFR(),
                sale.itemName,
                sale.setName,
                String(sale.quantitySold),
                sale.channel.label,
                sale.buyerName,
                formatDecimalFR(sale.grossAmountEUR),
                formatDecimalFR(sale.platformFeesEUR),
                formatDecimalFR(sale.shippingCostEUR),
                formatDecimalFR(sale.supplyCostEUR),
                formatDecimalFR(sale.totalPurchaseCostEUR),
                formatDecimalFR(urssaf),
                formatDecimalFR(net),
                sale.notes
            ]
            .map(\.csvEscaped)
            .joined(separator: ";")
        }

        return utf8BOM + ([header] + rows).joined(separator: "\r\n")
    }

    static func writeTemporaryFile(content: String, filename: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        guard let data = content.data(using: .utf8) else {
            throw AppError.exportFailed("Impossible d'encoder le CSV en UTF-8.")
        }
        try data.write(to: url, options: .atomic)
        return url
    }

    private static func formatDecimalFR(_ value: Double) -> String {
        String(format: "%.2f", value).replacingOccurrences(of: ".", with: ",")
    }
}
