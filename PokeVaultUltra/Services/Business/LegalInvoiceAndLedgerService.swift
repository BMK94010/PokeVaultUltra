import Foundation
import PDFKit
import UIKit

// MARK: - 1. Compliant Pro Invoice PDF + 3 Legal Ledgers (Recettes, Achats, Police)

enum LegalInvoiceAndLedgerService {
    @MainActor
    static func generateInvoicePDF(
        sale: SaleRecord,
        profile: VintedShopProfile,
        invoiceNumber: String
    ) -> URL? {
        let pageRect = CGRect(x: 0, y: 0, width: 595, height: 842) // A4
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        let dateStr = sale.date.formatted(date: .numeric, time: .omitted)

        let data = renderer.pdfData { ctx in
            ctx.beginPage()
            let titleAttr: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 20)]
            let headAttr: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 12)]
            let bodyAttr: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 11)]
            let mutedAttr: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 9), .foregroundColor: UIColor.darkGray]

            NSString(string: "FACTURE \(invoiceNumber)").draw(at: CGPoint(x: 42, y: 42), withAttributes: titleAttr)
            NSString(string: "Date d'émission : \(dateStr)").draw(at: CGPoint(x: 42, y: 70), withAttributes: bodyAttr)
            NSString(string: "Canal : \(sale.channel.rawValue)").draw(at: CGPoint(x: 42, y: 86), withAttributes: bodyAttr)

            let sellerLines = [
                profile.sellerLegalName.isEmpty ? profile.name : profile.sellerLegalName,
                profile.sellerAddress.isEmpty ? "Adresse non renseignée" : profile.sellerAddress,
                profile.sellerSiret.isEmpty ? "" : "SIRET : \(profile.sellerSiret)"
            ].filter { !$0.isEmpty }.joined(separator: "\n")
            NSString(string: "VENDEUR\n\(sellerLines)").draw(in: CGRect(x: 42, y: 120, width: 250, height: 80), withAttributes: bodyAttr)

            let buyerLines = [
                sale.buyerName.isEmpty ? "Client particulier" : sale.buyerName,
                sale.vintedOrderRef.map { "Réf. commande : \($0)" } ?? ""
            ].filter { !$0.isEmpty }.joined(separator: "\n")
            NSString(string: "ACHETEUR\n\(buyerLines)").draw(in: CGRect(x: 320, y: 120, width: 235, height: 80), withAttributes: bodyAttr)

            NSString(string: "DÉSIGNATION").draw(at: CGPoint(x: 42, y: 230), withAttributes: headAttr)
            NSString(string: "QTÉ").draw(at: CGPoint(x: 370, y: 230), withAttributes: headAttr)
            NSString(string: "TOTAL TTC").draw(at: CGPoint(x: 455, y: 230), withAttributes: headAttr)

            let desc = "\(sale.itemName)\(sale.setName.isEmpty ? "" : " (\(sale.setName))")"
            NSString(string: desc).draw(in: CGRect(x: 42, y: 254, width: 315, height: 50), withAttributes: bodyAttr)
            NSString(string: "\(sale.quantitySold)").draw(at: CGPoint(x: 370, y: 254), withAttributes: bodyAttr)
            NSString(string: String(format: "%.2f €", sale.grossAmountEUR)).draw(at: CGPoint(x: 455, y: 254), withAttributes: bodyAttr)

            NSString(string: String(format: "NET À PAYER (ACQUITTÉ) : %.2f €", sale.grossAmountEUR))
                .draw(at: CGPoint(x: 300, y: 340), withAttributes: headAttr)

            if profile.isVatExempt293B {
                NSString(string: "TVA non applicable, art. 293 B du CGI.")
                    .draw(at: CGPoint(x: 42, y: 380), withAttributes: bodyAttr)
            }
            NSString(string: "Document généré par KARDS — Aide à la gestion, ne remplace pas un expert-comptable.")
                .draw(at: CGPoint(x: 42, y: 790), withAttributes: mutedAttr)
        }

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(invoiceNumber).pdf")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    static func exportReceiptsBookCSV(sales: [SaleRecord]) -> URL? {
        let proSales = sales.filter { !$0.isPersonal }.sorted { $0.date < $1.date }
        var lines = ["Date;N° Facture;Client;Nature;Canal;Montant TTC (€);Frais plateforme (€);Statut virement"]
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        for s in proSales {
            let row = [
                f.string(from: s.date),
                s.invoiceNumber ?? s.receiptNumber,
                csvEscape(s.buyerName),
                csvEscape(s.itemName),
                s.channel.rawValue,
                String(format: "%.2f", s.grossAmountEUR),
                String(format: "%.2f", s.platformFeesEUR),
                s.payoutStatusRaw
            ].joined(separator: ";")
            lines.append(row)
        }
        return writeTempCSV(name: "KARDS_Livre_Recettes.csv", lines: lines)
    }

    static func exportPurchasesBookCSV(items: [StockItem]) -> URL? {
        let proItems = items.filter { !$0.isPersonal }.sorted { $0.purchaseDate < $1.purchaseDate }
        var lines = ["Date achat;SKU;Désignation;Série;Fournisseur / Provenance;Quantité;Prix unitaire (€);Total (€)"]
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        for i in proItems {
            let row = [
                f.string(from: i.purchaseDate),
                i.resolvedSKU,
                csvEscape(i.name),
                csvEscape(i.setName),
                csvEscape(i.purchaseSource),
                "\(i.quantity)",
                String(format: "%.2f", i.purchasePriceUnit),
                String(format: "%.2f", i.totalPurchaseCost)
            ].joined(separator: ";")
            lines.append(row)
        }
        return writeTempCSV(name: "KARDS_Registre_Achats.csv", lines: lines)
    }

    static func exportPoliceLedgerCSV(entries: [LegalPoliceLedgerEntry]) -> URL? {
        let sorted = entries.sorted { $0.orderNumber < $1.orderNumber }
        var lines = ["N° Ordre;Date achat;SKU;Désignation;Provenance;Pièce / Réf;Prix achat (€);Date vente;Prix vente (€);N° Facture"]
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        for e in sorted {
            let row = [
                "\(e.orderNumber)",
                f.string(from: e.acquiredAt),
                e.sku,
                csvEscape(e.itemDescription),
                csvEscape(e.provenanceName),
                csvEscape(e.provenanceIdentityRef),
                String(format: "%.2f", e.purchasePriceEUR),
                e.soldAt.map { f.string(from: $0) } ?? "",
                e.salePriceEUR.map { String(format: "%.2f", $0) } ?? "",
                e.invoiceNumber ?? ""
            ].joined(separator: ";")
            lines.append(row)
        }
        return writeTempCSV(name: "KARDS_Livre_Police.csv", lines: lines)
    }

    private static func csvEscape(_ raw: String) -> String {
        let clean = raw.replacingOccurrences(of: "\"", with: "\"\"").replacingOccurrences(of: "\n", with: " ")
        return "\"\(clean)\""
    }

    private static func writeTempCSV(name: String, lines: [String]) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}
