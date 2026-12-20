import Foundation

struct ParsedEmailSale: Sendable, Equatable {
    let channel: SaleChannel
    let itemName: String
    let amountEUR: Double
    let buyerName: String
    let orderRef: String?

    init(channel: SaleChannel, itemName: String, amountEUR: Double, buyerName: String, orderRef: String? = nil) {
        self.channel = channel
        self.itemName = itemName
        self.amountEUR = amountEUR
        self.buyerName = buyerName
        self.orderRef = orderRef
    }
}

enum EmailSaleParserService {
    /// Parses French Vinted / Cardmarket / Leboncoin sale confirmation emails.
    static func parse(emailText: String) -> ParsedEmailSale? {
        let lower = emailText.lowercased()
        let channel: SaleChannel
        if lower.contains("vinted") {
            channel = .vinted
        } else if lower.contains("cardmarket") {
            channel = .cardmarket
        } else if lower.contains("leboncoin") {
            channel = .leboncoin
        } else {
            channel = .autre
        }

        // Extract price like "24,50 €" or "24.50 EUR" or "€24.50"
        let priceRegex = #"(\d+(?:[.,]\d{1,2})?)\s*(?:€|eur)|€\s*(\d+(?:[.,]\d{1,2})?)"#
        guard let regex = try? NSRegularExpression(pattern: priceRegex, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: emailText, range: NSRange(emailText.startIndex..., in: emailText)) else {
            return nil
        }

        var priceString: String?
        for idx in 1...2 {
            let r = match.range(at: idx)
            if r.location != NSNotFound, let swiftRange = Range(r, in: emailText) {
                priceString = String(emailText[swiftRange]).replacingOccurrences(of: ",", with: ".")
                break
            }
        }
        guard let priceString, let amount = Double(priceString), amount > 0 else { return nil }

        // Extract item name after "Article :", "Vendu :", "Objet :" or quotes
        var itemName = "Vente \(channel.label)"
        let itemPatterns = [
            #"(?:article|objet|vendu|carte)\s*[:\-]\s*([^\n\r]{3,80})"#,
            #"«\s*([^»]{3,80})\s*»"#,
            #""([^"]{3,80})""#
        ]
        for pat in itemPatterns {
            if let r = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]),
               let m = r.firstMatch(in: emailText, range: NSRange(emailText.startIndex..., in: emailText)),
               m.range(at: 1).location != NSNotFound,
               let swiftRange = Range(m.range(at: 1), in: emailText) {
                itemName = String(emailText[swiftRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
        }

        // Extract buyer name after "Acheteur :" or "par "
        var buyerName = ""
        let buyerPattern = #"(?:acheteur|buyer|membre|par)\s*[:\-]?\s*([A-Za-z0-9_.\-]{3,30})"#
        if let r = try? NSRegularExpression(pattern: buyerPattern, options: [.caseInsensitive]),
           let m = r.firstMatch(in: emailText, range: NSRange(emailText.startIndex..., in: emailText)),
           m.range(at: 1).location != NSNotFound,
           let swiftRange = Range(m.range(at: 1), in: emailText) {
            buyerName = String(emailText[swiftRange])
        }

        var orderRef: String? = nil
        let refPattern = #"(?:commande|transaction|order|réf\.?|ref\.?)\s*[#:\-№]?\s*([A-Z0-9\-]{5,24})"#
        if let r = try? NSRegularExpression(pattern: refPattern, options: [.caseInsensitive]),
           let m = r.firstMatch(in: emailText, range: NSRange(emailText.startIndex..., in: emailText)),
           m.range(at: 1).location != NSNotFound,
           let swiftRange = Range(m.range(at: 1), in: emailText) {
            orderRef = String(emailText[swiftRange])
        }

        return ParsedEmailSale(
            channel: channel,
            itemName: itemName,
            amountEUR: amount,
            buyerName: buyerName,
            orderRef: orderRef
        )
    }
}
