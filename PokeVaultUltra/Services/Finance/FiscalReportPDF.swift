import UIKit

/// Annual A4 PDF for the micro-entreprise « livre des recettes » + summary. Indicative, not tax advice.
enum FiscalReportPDF {
    static func render(summary: FiscalSummary, sales: [SaleRecord], workspace: WorkspaceScope) -> Data {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let margin: CGFloat = 40
        let calendar = Calendar.current
        let rows = sales
            .filter { calendar.component(.year, from: $0.date) == summary.year && workspace.matches(isPersonal: $0.isPersonal) }
            .sorted { $0.date < $1.date }
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "fr_FR")
        dateFormatter.dateFormat = "dd/MM/yyyy"
        func euro(_ value: Double) -> String { value.formatted(.currency(code: "EUR").locale(Locale(identifier: "fr_FR"))) }

        let title: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 18)]
        let body: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 10)]
        let bold: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 10)]

        return UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            var y: CGFloat = margin
            func newPage() {
                context.beginPage()
                y = margin
            }
            func draw(_ text: String, _ attributes: [NSAttributedString.Key: Any], x: CGFloat = margin, width: CGFloat = 515, advance: Bool = true) {
                NSString(string: text).draw(in: CGRect(x: x, y: y, width: width, height: 16), withAttributes: attributes)
                if advance { y += 16 }
            }
            newPage()
            draw("KARDS — Bilan \(summary.year) (\(workspace.fullLabel))", title)
            y += 10
            draw("Ventes : \(summary.salesCount)", body)
            draw("Chiffre d'affaires : \(euro(summary.grossEUR))", body)
            draw("Coût d'achat : \(euro(summary.purchaseCostEUR))", body)
            draw("Frais : \(euro(summary.feesEUR))", body)
            draw("Bénéfice avant cotisations : \(euro(summary.netBeforeContributionsEUR))", body)
            draw("Cotisations estimées : \(euro(summary.contributionsEUR))", body)
            draw("Bénéfice net : \(euro(summary.netAfterContributionsEUR))", bold)
            draw("DAC7 : \(summary.salesCount) / 30 ventes · \(euro(summary.grossEUR)) / 2 000 €\(summary.reachesDAC7 ? " — seuil atteint" : "")", body)
            y += 14
            draw("Livre des recettes", bold)
            let columns: [(String, CGFloat, CGFloat)] = [("Date", margin, 60), ("Nature", margin + 62, 230), ("Canal", margin + 294, 80), ("Brut", margin + 376, 68), ("Net", margin + 446, 69)]
            func header() {
                for (index, column) in columns.enumerated() {
                    draw(column.0, bold, x: column.1, width: column.2, advance: index == columns.count - 1)
                }
            }
            header()
            for sale in rows {
                if y > page.height - margin - 16 {
                    newPage()
                    header()
                }
                let values = [dateFormatter.string(from: sale.date), sale.itemName, sale.channel.label, euro(sale.grossAmountEUR), euro(sale.netProfitBeforeTaxEUR)]
                for (index, column) in columns.enumerated() {
                    draw(values[index], body, x: column.1, width: column.2, advance: index == columns.count - 1)
                }
            }
            y += 14
            if y > page.height - margin - 16 { newPage() }
            draw("Montants indicatifs calculés par KARDS. À vérifier avec l'URSSAF ou un comptable.", body)
        }
    }
}
