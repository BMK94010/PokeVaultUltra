import Foundation

/// Single versioned source of the message sent to the Devin card sessions (search only, no advice).
enum DevinPrompt {
    static let version = 3
    static let fields = ["cardName", "setName", "cardNumber", "language", "rarity", "estimatedMarketEUR", "priceSource", "cardImageURL"]

    static func cardSearch(channel: String, queued: Bool, extraNote: String, attachmentURL: String) -> String {
        let json = fields.map { $0 == "estimatedMarketEUR" ? "\"\($0)\"(nombre)" : "\"\($0)\"" }.joined(separator: ",")
        return """
        \(queued ? "/queue " : "")[KARDS v\(version)] Carte \(channel) : identification + cote EUR, rien d'autre. Pas de recherche web si tu reconnais la carte, pas de texte, pas de recommandation. language = FR ou JP. Réponds UNIQUEMENT ce JSON : {\(json)}. Puis attends. \(extraNote)
        ATTACHMENT:"\(attachmentURL)"
        """
    }
}
