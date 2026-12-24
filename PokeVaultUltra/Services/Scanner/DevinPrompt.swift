import Foundation

/// Single versioned source of the message sent to the Devin card sessions (search only, no advice).
enum DevinPrompt {
    static let version = 6
    static let cardPriceRule = "Identifie sans outil. Cote = vrai prix Cardmarket (tendance, état NM) lu via l'API TCGdex (api.tcgdex.net/v2/fr ou /ja, pricing.cardmarket), jamais estimé ; réutilise une cote déjà lue aujourd'hui dans cette session."
    static let sealedPriceRule = "Identifie sans outil. Cote = vrai prix Cardmarket du produit (tendance, ou à défaut prix « à partir de » vendeurs FR/JP) lu sur sa page Cardmarket, jamais estimé ; réutilise une cote déjà lue aujourd'hui dans cette session."
    static let priceSourceRule = "priceSource = site + date (ex. Cardmarket 24/12). Si aucune cote trouvée : estimatedMarketEUR 0."

    private static func priceRule(_ channel: String) -> String {
        "\(isSealed(channel) ? sealedPriceRule : cardPriceRule) \(priceSourceRule)"
    }
    static let sealedNote = "Produit scellé (display, ETB, coffret, booster, tin, lot) : cardName = nom exact du produit, setName = extension, cardNumber = \"\", rarity = type de produit."

    private static func isSealed(_ channel: String) -> Bool { channel.hasPrefix("Scellé") }
    static let fields = ["cardName", "setName", "cardNumber", "language", "rarity", "estimatedMarketEUR", "priceSource", "cardImageURL"]

    static func cardSearch(channel: String, queued: Bool, extraNote: String, attachmentURL: String) -> String {
        let json = fields.map { $0 == "estimatedMarketEUR" ? "\"\($0)\"(nombre)" : "\"\($0)\"" }.joined(separator: ",")
        return """
        \(queued ? "/queue " : "")[KARDS v\(version)] \(isSealed(channel) ? "Produit" : "Carte") \(channel) : identification + cote EUR, rien d'autre. \(priceRule(channel)) Pas de texte, pas de recommandation. language = FR ou JP. Réponds UNIQUEMENT ce JSON : {\(json)}. \(isSealed(channel) ? sealedNote + " " : "")Puis attends. \(extraNote)
        ATTACHMENT:"\(attachmentURL)"
        """
    }

    static func cardBatch(channel: String, attachmentURLs: [String]) -> String {
        let json = fields.map { $0 == "estimatedMarketEUR" ? "\"\($0)\"(nombre)" : "\"\($0)\"" }.joined(separator: ",")
        let attachments = attachmentURLs.map { "ATTACHMENT:\"\($0)\"" }.joined(separator: "\n")
        return """
        /queue [KARDS v\(version)] \(attachmentURLs.count) photos de \(isSealed(channel) ? "produits" : "cartes") \(channel), dans l'ordre des pièces jointes : identification + cote EUR, rien d'autre. \(priceRule(channel)) Pas de texte, pas de recommandation. language = FR ou JP. Réponds dans le chat UNIQUEMENT ce JSON : {"cards":[{\(json)}]} avec une entrée par photo dans le même ordre (null si illisible). \(isSealed(channel) ? sealedNote + " " : "")Puis attends.
        \(attachments)
        """
    }
}
