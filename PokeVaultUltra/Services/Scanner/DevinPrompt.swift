import Foundation

/// Single versioned source of the message sent to the Devin card sessions (search only, no advice).
enum DevinPrompt {
    static let version = 5
    static let sealedNote = "Produit scellé (display, ETB, coffret, booster, tin, lot) : cardName = nom exact du produit, setName = extension, cardNumber = \"\", rarity = type de produit."

    private static func isSealed(_ channel: String) -> Bool { channel.hasPrefix("Scellé") }
    static let fields = ["cardName", "setName", "cardNumber", "language", "rarity", "estimatedMarketEUR", "priceSource", "cardImageURL"]

    static func cardSearch(channel: String, queued: Bool, extraNote: String, attachmentURL: String) -> String {
        let json = fields.map { $0 == "estimatedMarketEUR" ? "\"\($0)\"(nombre)" : "\"\($0)\"" }.joined(separator: ",")
        return """
        \(queued ? "/queue " : "")[KARDS v\(version)] \(isSealed(channel) ? "Produit" : "Carte") \(channel) : identification + cote EUR, rien d'autre. Aucun outil ni recherche web si tu reconnais la carte, pas de texte, pas de recommandation. language = FR ou JP. Réponds UNIQUEMENT ce JSON : {\(json)}. \(isSealed(channel) ? sealedNote + " " : "")Puis attends. \(extraNote)
        ATTACHMENT:"\(attachmentURL)"
        """
    }

    static func cardBatch(channel: String, attachmentURLs: [String]) -> String {
        let json = fields.map { $0 == "estimatedMarketEUR" ? "\"\($0)\"(nombre)" : "\"\($0)\"" }.joined(separator: ",")
        let attachments = attachmentURLs.map { "ATTACHMENT:\"\($0)\"" }.joined(separator: "\n")
        return """
        /queue [KARDS v\(version)] \(attachmentURLs.count) photos de \(isSealed(channel) ? "produits" : "cartes") \(channel), dans l'ordre des pièces jointes : identification + cote EUR, rien d'autre. Aucun outil ni recherche web si tu reconnais la carte, pas de texte, pas de recommandation. language = FR ou JP. Réponds dans le chat UNIQUEMENT ce JSON : {"cards":[{\(json)}]} avec une entrée par photo dans le même ordre (null si illisible). \(isSealed(channel) ? sealedNote + " " : "")Puis attends.
        \(attachments)
        """
    }
}
