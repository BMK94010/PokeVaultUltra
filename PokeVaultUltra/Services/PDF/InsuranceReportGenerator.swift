import Foundation
import UIKit

enum InsuranceReportGenerator {
    static func generatePDF(items: [StockItem]) -> Data {
        let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)

        let activeItems = items.filter { $0.quantity > 0 }.sorted { $0.totalMarketValue > $1.totalMarketValue }
        let totalValue = activeItems.reduce(0.0) { $0 + $1.totalMarketValue }
        let timestamp = Date().formattedTimestampFR()

        return renderer.pdfData { ctx in
            ctx.beginPage()
            var y: CGFloat = 40

            let titleAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 20), .foregroundColor: UIColor.black]
            let subAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 11), .foregroundColor: UIColor.darkGray]
            let rowAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 9.5), .foregroundColor: UIColor.black]
            let headerAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 10), .foregroundColor: UIColor.black]

            ("DOSSIER D'INVENTAIRE ASSURANCE — POKÉVAULT ULTRA" as NSString).draw(at: CGPoint(x: 36, y: y), withAttributes: titleAttrs)
            y += 28
            ("Généré le \(timestamp) • \(activeItems.count) références • Valeur totale assurée : \(totalValue.formattedEUR())" as NSString)
                .draw(at: CGPoint(x: 36, y: y), withAttributes: subAttrs)
            y += 28

            ("Article / Extension" as NSString).draw(at: CGPoint(x: 36, y: y), withAttributes: headerAttrs)
            ("État / Certif." as NSString).draw(at: CGPoint(x: 310, y: y), withAttributes: headerAttrs)
            ("Qté" as NSString).draw(at: CGPoint(x: 425, y: y), withAttributes: headerAttrs)
            ("Valeur" as NSString).draw(at: CGPoint(x: 475, y: y), withAttributes: headerAttrs)
            y += 18

            for item in activeItems {
                if y > pageRect.height - 50 {
                    ctx.beginPage()
                    y = 40
                }
                let label = "\(item.name) — \(item.setName)"
                (label as NSString).draw(in: CGRect(x: 36, y: y, width: 265, height: 15), withAttributes: rowAttrs)

                let condText = item.certNumber.map { "\(item.gradingCompany?.label ?? "Grad") \(item.gradeValue ?? "") #\($0)" }
                    ?? "\(item.condition.code) (\(item.language.shortCode))"
                (condText as NSString).draw(in: CGRect(x: 310, y: y, width: 110, height: 15), withAttributes: rowAttrs)
                ("\(item.quantity)" as NSString).draw(at: CGPoint(x: 425, y: y), withAttributes: rowAttrs)
                (item.totalMarketValue.formattedEUR() as NSString).draw(at: CGPoint(x: 475, y: y), withAttributes: rowAttrs)
                y += 18
            }
        }
    }
}
