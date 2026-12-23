import Foundation
import Observation

// MARK: - Listing Templates v2 (Idea 4)

enum VintedTemplateKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case auto = "Automatique"
    case singleCard = "Carte"
    case gradedCard = "Gradée"
    case japaneseCard = "Japonaise JP"
    case sealed = "Scellé"
    case concise = "Concis"

    var id: String { rawValue }
}

struct VintedCustomTemplate: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var titlePattern: String
    var bodyPattern: String
}

enum VintedListingTemplates {
    static func effectiveKind(for item: StockItem, requested: VintedTemplateKind) -> VintedTemplateKind {
        guard requested == .auto else { return requested }
        if item.itemType == .sealedProduct { return .sealed }
        if item.itemType == .gradedCard || item.gradingCompany != nil { return .gradedCard }
        if item.language == .jp { return .japaneseCard }
        return .singleCard
    }

    static func render(item: StockItem, kind: VintedTemplateKind = .auto, priceEUR: Double? = nil) -> (title: String, description: String) {
        let resolved = effectiveKind(for: item, requested: kind)
        let setTag = normalizedTag(item.setName)
        let numStr = (item.cardNumber ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let multiQtyNote = item.quantity > 1 ? "\n• Plusieurs exemplaires disponibles sur demande" : ""

        switch resolved {
        case .sealed:
            let typeLabel = item.sealedCategory?.label ?? "Scellé"
            let parts = ["Pokémon \(typeLabel)", item.name, item.setName, item.language.shortCode, "Neuf scellé"]
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            let title = String(parts.joined(separator: " - ").prefix(100))
            let desc = """
            Produit Pokémon officiel neuf et scellé d'origine : \(item.name)
            • Type : \(typeLabel)\(item.setName.isEmpty ? "" : "\n• Série : \(item.setName)")
            • Langue : \(item.language.label)
            • État : Scellé d'usine, jamais ouvert\(multiQtyNote)

            Expédition :
            • Emballage renforcé (papier bulle + carton rigide calé)
            • Envoi rapide sous 24/48h

            \(hashtags(["pokemon", "pokemonscelle", "tcgpokemon", setTag]))
            """
            return (title, desc)

        case .gradedCard:
            let company = item.gradingCompany?.rawValue ?? "Gradée"
            let grade = (item.gradeValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let parts = [item.name, "\(company) \(grade)".trimmingCharacters(in: .whitespaces), item.setName, item.language.shortCode]
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            let title = String(parts.joined(separator: " - ").prefix(100))
            let certLine = (item.certNumber ?? "").isEmpty ? "" : "\n• N° certificat : \(item.certNumber ?? "")"
            let desc = """
            Carte Pokémon gradée officielle : \(item.name)
            • Société & note : \(company) \(grade)\(certLine)\(item.setName.isEmpty ? "" : "\n• Extension : \(item.setName)")
            • Langue : \(item.language.label)
            • Boîtier impeccable, conservé sous pochette de protection\(multiQtyNote)

            Expédition ultra-protégée (bulle + carton rigide) sous 24/48h.

            \(hashtags(["pokemon", "cartegradée", company.lowercased(), "tcgpokemon", setTag]))
            """
            return (title, desc)

        case .japaneseCard:
            let parts = ["Carte Pokémon", item.name, numStr, item.setName, "JP Japonaise", item.condition.code]
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            let title = String(parts.joined(separator: " - ").prefix(100))
            let desc = """
            Carte Pokémon officielle japonaise (JP) : \(item.name)
            • Extension : \(item.setName)\(numStr.isEmpty ? "" : " (#\(numStr))")
            • Langue : Japonais (JP)
            • État : \(item.condition.label) (\(item.condition.code))
            • Variante : \(item.variant.label)\(multiQtyNote)

            Protection & expédition :
            • Envoyée sous sleeve + toploader + carton rigide + enveloppe bulle
            • Expédition rapide sous 24/48h · Réductions actives sur les lots !

            \(hashtags(["pokemon", "pokemonjp", "pokemonjaponais", "cartepokemon", setTag]))
            """
            return (title, desc)

        case .concise:
            let title = VintedScriptProvider.listingTitle(for: item)
            let desc = VintedScriptProvider.listingDescription(for: item, style: .concise)
            return (title, desc)

        case .singleCard, .auto:
            let variantTag = (item.variant == .reverse || item.variant == .holo) ? item.variant.label : ""
            let parts = ["Carte Pokémon", item.name, numStr, variantTag, item.setName, item.language.shortCode, item.condition.code]
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            let title = String(parts.joined(separator: " - ").prefix(100))
            let desc = VintedScriptProvider.listingDescription(for: item, style: .proCollector) + multiQtyNote
            return (title, desc)
        }
    }

    static func fullClipboardBlock(item: StockItem, kind: VintedTemplateKind = .auto, priceEUR: Double) -> String {
        let rendered = render(item: item, kind: kind, priceEUR: priceEUR)
        return """
        Prix conseillé : \(priceEUR.formattedEUR())

        \(rendered.title)

        \(rendered.description)
        """
    }

    static func renderCustom(_ template: VintedCustomTemplate, item: StockItem, priceEUR: Double) -> (title: String, description: String) {
        let map: [String: String] = [
            "{nom}": item.name,
            "{numero}": item.cardNumber ?? "",
            "{serie}": item.setName,
            "{langue}": item.language.shortCode,
            "{etat}": item.condition.label,
            "{variante}": item.variant.label,
            "{prix}": priceEUR.formattedEUR(),
            "{societe}": item.gradingCompany?.rawValue ?? "",
            "{note}": item.gradeValue ?? "",
            "{certificat}": item.certNumber ?? "",
            "{quantite}": "\(item.quantity)",
            "{emplacement}": item.storageLocation
        ]
        func sub(_ raw: String) -> String {
            var out = raw
            for (k, v) in map { out = out.replacingOccurrences(of: k, with: v) }
            out = out.replacingOccurrences(of: " -  - ", with: " - ")
            out = out.replacingOccurrences(of: "  ", with: " ")
            return out.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return (String(sub(template.titlePattern).prefix(100)), sub(template.bodyPattern))
    }

    private static func normalizedTag(_ s: String) -> String {
        s.normalizedForSearch.replacingOccurrences(of: " ", with: "")
            .filter { $0.isLetter || $0.isNumber }
    }

    private static func hashtags(_ tags: [String]) -> String {
        var seen: Set<String> = []
        return tags
            .map { $0.normalizedForSearch.replacingOccurrences(of: " ", with: "").filter { $0.isLetter || $0.isNumber } }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
            .map { "#\($0)" }
            .joined(separator: " ")
    }
}

// MARK: - Quick Reply Library (Idea 8)

struct VintedReply: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var category: String
    var body: String
}

struct VintedReplyContext {
    var buyerName: String = ""
    var itemName: String = ""
    var priceEUR: Double? = nil
    var counterEUR: Double? = nil
    var trackingNumber: String = ""
    var carrier: String = ""
    var delayDays: Int = 2
}

@Observable
@MainActor
final class VintedReplyLibrary {
    static let shared = VintedReplyLibrary()

    var replies: [VintedReply] = []

    static let defaultReplies: [VintedReply] = [
        VintedReply(title: "Accepter une offre", category: "Négociation",
                    body: "Bonjour {prenom} ! C'est bon pour moi, j'accepte votre offre pour {nom}. La carte partira rapidement et bien protégée (sleeve + toploader + carton rigide)."),
        VintedReply(title: "Contre-offre ferme", category: "Négociation",
                    body: "Bonjour {prenom}, merci pour votre offre ! Compte tenu de l'état et de la cote actuelle, je peux faire un geste à {contre_offre} pour {nom}."),
        VintedReply(title: "Proposer un lot", category: "Lots",
                    body: "Bonjour ! Les réductions sur les lots sont activées dans mon dressing (-5 % dès 2, -10 % dès 3, -15 % dès 5) avec un seul frais de port."),
        VintedReply(title: "Photos supplémentaires", category: "Infos carte",
                    body: "Bonjour ! La carte {nom} est bien officielle et conservée sous sleeve. Je peux vous ajouter des photos recto/verso et des 4 coins sans sleeve si besoin."),
        VintedReply(title: "Colis déposé", category: "Expédition",
                    body: "Bonjour {prenom} ! Votre colis vient d'être déposé via {transporteur} (suivi {numero_suivi}), soigneusement protégé. Bonne réception !"),
        VintedReply(title: "Retard transporteur", category: "Expédition",
                    body: "Bonjour {prenom}, j'ai vérifié le suivi {transporteur} ({numero_suivi}) : le colis est toujours en cours d'acheminement. Je garde la preuve photo d'emballage si besoin."),
        VintedReply(title: "Demander une évaluation", category: "Après-vente",
                    body: "Bonjour {prenom} ! J'espère que {nom} est bien arrivé et vous plaît. N'hésitez pas à laisser une petite évaluation si tout est nickel, merci beaucoup !"),
        VintedReply(title: "Déjà vendu ailleurs", category: "Après-vente",
                    body: "Bonjour {prenom}, désolé cette carte vient tout juste de partir hors Vinted avant que je puisse retirer l'annonce. Dites-moi si vous cherchez d'autres cartes de la même série !")
    ]

    private init() {
        load()
    }

    static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("vinted_replies.json")
    }

    func load() {
        let url = Self.fileURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            replies = Self.defaultReplies
            return
        }
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode([VintedReply].self, from: data)
            replies = decoded.isEmpty ? Self.defaultReplies : decoded
        } catch {
            // Backup corrupted file and reset cleanly
            let bak = url.appendingPathExtension("bak")
            try? FileManager.default.removeItem(at: bak)
            try? FileManager.default.copyItem(at: url, to: bak)
            replies = Self.defaultReplies
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(replies) {
            try? data.write(to: Self.fileURL, options: .atomic)
        }
    }

    func add(_ reply: VintedReply) {
        replies.append(reply)
        save()
    }

    func update(_ reply: VintedReply) {
        if let idx = replies.firstIndex(where: { $0.id == reply.id }) {
            replies[idx] = reply
            save()
        }
    }

    func delete(id: UUID) {
        replies.removeAll { $0.id == id }
        save()
    }

    func resetDefaults() {
        replies = Self.defaultReplies
        save()
    }

    static func render(_ reply: VintedReply, context: VintedReplyContext) -> String {
        var out = reply.body
        let replacements: [String: String] = [
            "{prenom}": context.buyerName.trimmingCharacters(in: .whitespacesAndNewlines),
            "{nom}": context.itemName.trimmingCharacters(in: .whitespacesAndNewlines),
            "{prix}": context.priceEUR?.formattedEUR() ?? "",
            "{contre_offre}": context.counterEUR?.formattedEUR() ?? "",
            "{numero_suivi}": context.trackingNumber.trimmingCharacters(in: .whitespacesAndNewlines),
            "{transporteur}": context.carrier.trimmingCharacters(in: .whitespacesAndNewlines),
            "{delai}": "\(context.delayDays) jours"
        ]
        for (k, v) in replacements {
            out = out.replacingOccurrences(of: k, with: v)
        }
        // Clean double spaces or orphan punctuation from empty variables
        while out.contains("  ") { out = out.replacingOccurrences(of: "  ", with: " ") }
        out = out.replacingOccurrences(of: " !", with: " !")
            .replacingOccurrences(of: " ,", with: ",")
            .replacingOccurrences(of: "()", with: "")
            .replacingOccurrences(of: "(suivi )", with: "")
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
