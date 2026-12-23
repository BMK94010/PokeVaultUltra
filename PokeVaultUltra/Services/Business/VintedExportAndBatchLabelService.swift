import Foundation
import PDFKit
import UIKit

// MARK: - Vinted / Cardmarket Export Analyzer (CSV / Statement text)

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
                continue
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

// MARK: - Batch Thermal Label 10x15 PDF Builder + Carrier Detection

struct DetectedLabelInfo: Identifiable, Equatable, Sendable {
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

    static func buildCombinedThermal10x15PDF(from urls: [URL]) -> URL? {
        let pageSize = CGRect(x: 0, y: 0, width: 283.46, height: 425.20)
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
