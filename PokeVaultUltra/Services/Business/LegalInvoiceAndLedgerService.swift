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

// MARK: - 2. Vinted / Cardmarket Export Analyzer (CSV / Statement text)

struct AnalyzedExportRow: Identifiable, Equatable, Sendable {
    let id = UUID()
    let dateText: String
    let title: String
    let amountEUR: Double
    let orderRef: String?
    let platform: KardsResalePlatform
    let isDuplicate: Bool
}

struct ExportAnalysisSummary: Equatable, Sendable {
    let rows: [AnalyzedExportRow]
    let totalGrossEUR: Double
    let newSalesCount: Int
    let duplicateCount: Int
}

enum VintedExportAnalyzer {
    static func parse(
        rawText: String,
        existingOrderRefs: Set<String>,
        defaultPlatform: KardsResalePlatform = .vinted
    ) -> ExportAnalysisSummary {
        let lines = rawText.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var rows: [AnalyzedExportRow] = []
        let priceRegex = try? NSRegularExpression(pattern: #"(\d+[.,]\d{1,2})\s*€?"#)
        let refRegex = try? NSRegularExpression(pattern: #"(?:#|REF[:\s-]?|CMD[:\s-]?)([A-Z0-9\-]{5,20})"#, options: [.caseInsensitive])

        for (idx, line) in lines.enumerated() {
            if idx == 0 && (line.lowercased().contains("date") && (line.contains(";") || line.contains(","))) {
                continue // header row
            }
            let sep: Character = line.contains(";") ? ";" : (line.contains("\t") ? "\t" : ",")
            let cols = line.split(separator: sep, omittingEmptySubsequences: false).map {
                String($0).trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
            }

            var amount: Double = 0
            var title = line
            var dateText = ""
            if cols.count >= 3 {
                dateText = cols[0]
                title = cols[1]
                for c in cols.dropFirst(2) {
                    let norm = c.replacingOccurrences(of: "€", with: "").replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
                    if let val = Double(norm), val > 0 { amount = val; break }
                }
            } else if let m = priceRegex?.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                      let r = Range(m.range(at: 1), in: line) {
                amount = Double(line[r].replacingOccurrences(of: ",", with: ".")) ?? 0
            }
            guard amount > 0 else { continue }

            var ref: String? = nil
            if let m = refRegex?.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
               let r = Range(m.range(at: 1), in: line) {
                ref = String(line[r]).uppercased()
            }
            let platform: KardsResalePlatform = line.lowercased().contains("cardmarket") ? .cardmarket : defaultPlatform
            let isDup = ref.map { existingOrderRefs.contains($0) } ?? false
            rows.append(AnalyzedExportRow(dateText: dateText, title: title, amountEUR: amount, orderRef: ref, platform: platform, isDuplicate: isDup))
        }

        let newRows = rows.filter { !$0.isDuplicate }
        let total = newRows.reduce(0) { $0 + $1.amountEUR }
        return ExportAnalysisSummary(
            rows: rows,
            totalGrossEUR: (total * 100).rounded() / 100,
            newSalesCount: newRows.count,
            duplicateCount: rows.count - newRows.count
        )
    }
}

// MARK: - 3. Batch Thermal Label 10x15 PDF Builder + Carrier Detection

struct DetectedLabelInfo: Identifiable, Equatable {
    let id = UUID()
    let sourceURL: URL
    let carrier: String
    let trackingCandidate: String?
    let pageCount: Int
}

enum BatchLabelService {
    static func detectCarrier(from text: String) -> String {
        let lower = text.lowercased()
        if lower.contains("mondial relay") { return "Mondial Relay" }
        if lower.contains("vinted go") { return "Vinted Go" }
        if lower.contains("chronopost") || lower.contains("shop2shop") { return "Chronopost" }
        if lower.contains("colissimo") || lower.contains("la poste") { return "Colissimo" }
        if lower.contains("relais colis") { return "Relais Colis" }
        if lower.contains("ups") { return "UPS" }
        return "Transporteur"
    }

    static func inspect(url: URL) -> DetectedLabelInfo? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let doc = PDFDocument(url: url), doc.pageCount > 0 else { return nil }
        let fullText = (0..<min(doc.pageCount, 2)).compactMap { doc.page(at: $0)?.string }.joined(separator: "\n")
        let carrier = detectCarrier(from: fullText)
        let trackRegex = try? NSRegularExpression(pattern: #"\b([A-Z0-9]{10,20})\b"#)
        var track: String? = nil
        if let m = trackRegex?.firstMatch(in: fullText, range: NSRange(fullText.startIndex..., in: fullText)),
           let r = Range(m.range(at: 1), in: fullText) {
            track = String(fullText[r])
        }
        return DetectedLabelInfo(sourceURL: url, carrier: carrier, trackingCandidate: track, pageCount: doc.pageCount)
    }

    /// Combines multiple label PDFs into a single 10x15 cm (283 x 425 pt) thermal PDF ready for AirPrint.
    static func buildCombinedThermal10x15PDF(from urls: [URL]) -> URL? {
        let pageSize = CGRect(x: 0, y: 0, width: 283.46, height: 425.20) // 100mm x 150mm
        let renderer = UIGraphicsPDFRenderer(bounds: pageSize)
        var renderedPages = 0

        let data = renderer.pdfData { ctx in
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                guard let doc = PDFDocument(url: url) else { continue }
                for idx in 0..<doc.pageCount {
                    guard let page = doc.page(at: idx) else { continue }
                    let srcBounds = page.bounds(for: .mediaBox)
                    guard srcBounds.width > 0, srcBounds.height > 0 else { continue }
                    ctx.beginPage()
                    renderedPages += 1
                    let cg = ctx.cgContext
                    cg.saveGState()
                    cg.setFillColor(UIColor.white.cgColor)
                    cg.fill(pageSize)
                    // Flip coordinates for PDF drawing
                    cg.translateBy(x: 0, y: pageSize.height)
                    cg.scaleBy(x: 1, y: -1)
                    let scale = min(pageSize.width / srcBounds.width, pageSize.height / srcBounds.height)
                    let dx = (pageSize.width - srcBounds.width * scale) / 2
                    let dy = (pageSize.height - srcBounds.height * scale) / 2
                    cg.translateBy(x: dx, y: dy)
                    cg.scaleBy(x: scale, y: scale)
                    page.draw(with: .mediaBox, to: cg)
                    cg.restoreGState()
                }
            }
        }
        guard renderedPages > 0 else { return nil }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("KARDS_Bordereaux_10x15.pdf")
        do {
            try data.write(to: out, options: .atomic)
            return out
        } catch {
            return nil
        }
    }
}
