import Foundation

/// Single registry of every tool, quick action and settings section of KARDS.
/// The search, the tools hub and the "Tous les outils" menu all read it.
enum KardsFeatureCatalog {
    static let baseTools: [KardsPortalToolItem] = [
        // IA & Scan
        .init(destination: .devinAI, title: "Analyse par Devin", subtitle: "Identifier une carte ou un scellé", icon: "sparkles", universe: .iaScan),
        .init(destination: .scannerTab, title: "Scanner", subtitle: "Ajouter une carte au stock", icon: "camera.viewfinder", universe: .iaScan),
        .init(destination: .authenticity, title: "Authenticité", subtitle: "Repérer une contrefaçon ou un re-scellage", icon: "checkmark.shield.fill", universe: .iaScan),
        .init(destination: .preGrading, title: "Pré-grading", subtitle: "Centrage et note estimée", icon: "ruler.fill", universe: .iaScan),
        .init(destination: .binderPageScan, title: "Scan de page de classeur", subtitle: "9 cartes en une photo", icon: "square.grid.3x3.fill", universe: .iaScan),
        .init(destination: .lotScan, title: "Scan de lot", subtitle: "Estimer plusieurs cartes d'un coup", icon: "rectangle.stack.badge.plus", universe: .iaScan),
        .init(destination: .misprint, title: "Erreurs d'impression", subtitle: "Repérer misprints et swirls", icon: "wand.and.stars", universe: .iaScan),

        // Vault & Classeur 3D
        .init(destination: .binder3D, title: "Classeur", subtitle: "Feuilleter le stock par pages de 9", icon: "book.pages.fill", universe: .vault3D),
        .init(destination: .swipeTinder, title: "Tri rapide", subtitle: "Classer les cartes d'un geste", icon: "hand.draw.fill", universe: .vault3D),
        .init(destination: .terminalWall, title: "Mur de cotes", subtitle: "Toutes les cotes en un tableau", icon: "tablecells.fill", universe: .vault3D),
        .init(destination: .collectorHub, title: "Collection", subtitle: "Pokédex et audit des pièces de valeur", icon: "crown.fill", universe: .vault3D),
        .init(destination: .masterSet, title: "Master set", subtitle: "Progression et coût pour finir un set", icon: "checklist", universe: .vault3D),
        .init(destination: .bindersClassic, title: "Classeurs physiques", subtitle: "Où chaque carte est rangée", icon: "books.vertical.fill", universe: .vault3D),
        .init(destination: .wishlistRadar, title: "Radar wishlist", subtitle: "Alerte quand un prix cible est atteint", icon: "bell.badge.fill", universe: .vault3D),
        .init(destination: .gradingManager, title: "Envois en grading", subtitle: "Suivi des cartes parties", icon: "shippingbox.and.arrow.backward.fill", universe: .vault3D),

        // Business Pro
        .init(destination: .businessProHub, title: "Arbitrage", subtitle: "Marge par plateforme et liste de préparation", icon: "building.columns.fill", universe: .business),
        .init(destination: .salesTab, title: "Ventes", subtitle: "Chiffre d'affaires, colis, clients", icon: "eurosign.circle.fill", universe: .business),
        .init(destination: .intelligenceSuite, title: "Analyses", subtitle: "Liquidité, prix plancher, rentabilité", icon: "brain.head.profile", universe: .business),
        .init(destination: .productListings, title: "Fiches produit", subtitle: "Textes d'annonce prêts à coller", icon: "doc.text.fill", universe: .business),
        .init(destination: .urssafInvoice, title: "URSSAF et factures", subtitle: "Livre des recettes", icon: "doc.richtext.fill", universe: .business),
        .init(destination: .parcels, title: "Colis", subtitle: "Préparer et suivre les envois", icon: "shippingbox.fill", universe: .business),
        .init(destination: .clients, title: "Clients", subtitle: "Historique des acheteurs", icon: "person.2.fill", universe: .business),
        .init(destination: .repricing, title: "Révision des prix", subtitle: "Réaligner les prix sur les cotes", icon: "arrow.triangle.2.circlepath", universe: .business),
        .init(destination: .marketTreemap, title: "Carte du marché", subtitle: "Où se concentre la valeur du stock", icon: "square.grid.2x2.fill", universe: .business),
        .init(destination: .sealedEV, title: "Ouvrir ou garder", subtitle: "Rentabilité d'un scellé", icon: "chart.bar.fill", universe: .business),
        .init(destination: .lotBuyout, title: "Rachat de lot", subtitle: "Calculer une offre", icon: "banknote.fill", universe: .business),
        .init(destination: .tradeCalc, title: "Échange", subtitle: "Comparer deux côtés d'un échange", icon: "arrow.left.arrow.right", universe: .business),
        .init(destination: .consignment, title: "Dépôt-vente", subtitle: "Commissions et reversements", icon: "person.badge.key.fill", universe: .business),
        .init(destination: .pdfBackup, title: "Bilan et sauvegarde", subtitle: "PDF comptable et fichier .kards", icon: "doc.badge.arrow.up.fill", universe: .business),
        .init(destination: .catalogDatabase, title: "Base de cartes et scellés", subtitle: "Cartes FR et JP, scellés, cotes", icon: "cylinder.split.1x2.fill", universe: .business),
        .init(destination: .carouselMystery, title: "Carrousel et mystery", subtitle: "Images 9:16 et lots mystère", icon: "rectangle.on.rectangle.angled", universe: .studio),

        // Studio 9:16 & Réseaux
        .init(destination: .socialHub, title: "Studio", subtitle: "Préparer TikTok et YouTube Shorts", icon: "play.rectangle.fill", universe: .studio),
        .init(destination: .videoEditor, title: "Montage vidéo", subtitle: "Jauge de valeur et découpe", icon: "film.stack.fill", universe: .studio),
        .init(destination: .liveRecorderOBS, title: "Caméra et OBS", subtitle: "Filmer en 9:16 avec incrustations", icon: "video.fill", universe: .studio),
        .init(destination: .socialConnections, title: "Comptes YouTube et TikTok", subtitle: "Publier directement", icon: "antenna.radiowaves.left.and.right", universe: .studio),
        .init(destination: .liveBuyerCart, title: "Panier de live", subtitle: "Suivre les achats pendant un live", icon: "cart.fill", universe: .studio),
        .init(destination: .photoStudio, title: "Studio photo", subtitle: "Devant, dos, puis association à la fiche", icon: "camera.aperture", universe: .studio),
        .init(destination: .thermalCropper, title: "Bordereaux 100×150", subtitle: "Découpe et impression des PDF Vinted", icon: "printer.dotmatrix.filled.and.paper", universe: .printing),

        // Brocante & Ouvertures
        .init(destination: .brocanteStealth, title: "Comptoir brocante", subtitle: "Calculer une marge discrètement", icon: "eye.slash.fill", universe: .sourcing),
        .init(destination: .brocanteHunter, title: "Chasse en brocante", subtitle: "Scan rapide sur le terrain", icon: "binoculars.fill", universe: .sourcing),
        .init(destination: .openings, title: "Journal d'ouvertures", subtitle: "Tirages et coût par carte", icon: "gift.fill", universe: .sourcing),

        // Système & Apparence
        .init(destination: .systemControl, title: "Apparence", subtitle: "Surfaces, mode gaucher, sons", icon: "paintpalette.fill", universe: .system),
        .init(destination: .howTo, title: "Comment faire", subtitle: "Vendre, expédier, filmer : les étapes", icon: "questionmark.circle.fill", universe: .system),
        .init(destination: .settings, title: "Réglages", subtitle: "Sauvegarde, sécurité, synchronisation", icon: "gearshape.fill", universe: .system),
        .init(destination: .analytics, title: "Pilotage", subtitle: "Indicateurs du stock et des ventes", icon: "chart.pie.fill", universe: .system),
        .init(destination: .digitalTwin, title: "Export et migration", subtitle: "Sauvegarde locale complète", icon: "externaldrive.fill", universe: .system),

        // Hub Plus
        .init(destination: .bluetoothPrinter, title: "Imprimante Bluetooth", subtitle: "Connecter ton imprimante d'étiquettes", icon: "printer.fill", universe: .printing),
        .init(destination: .qrLabels, title: "Étiquettes QR", subtitle: "Nom, extension, prix et QR code", icon: "qrcode", universe: .printing),
        .init(destination: .labelScanner, title: "Scanner une étiquette", subtitle: "Retrouver la carte par QR ou code-barres", icon: "qrcode.viewfinder", universe: .iaScan),
        .init(destination: .insuranceReport, title: "Dossier d'assurance", subtitle: "Inventaire valorisé en PDF", icon: "doc.richtext.fill", universe: .printing),
        .init(destination: .parcelProof, title: "Preuve de colis", subtitle: "Photo ou vidéo horodatée en cas de litige", icon: "lock.doc.fill", universe: .business),
        .init(destination: .fiscal, title: "Fiscalité", subtitle: "DAC7 et micro-entreprise", icon: "building.columns.fill", universe: .business),
        .init(destination: .offerSimulator, title: "Simulateur d'offres", subtitle: "Lots de cartes et marge nette", icon: "function", universe: .business),
        .init(destination: .lotSplit, title: "Dégroupage de lot", subtitle: "Prix de revient au prorata", icon: "square.split.2x2", universe: .business),
        .init(destination: .liveSelling, title: "Vente en live", subtitle: "Whatnot et TikTok, colis regroupés", icon: "video.fill", universe: .studio),
        .init(destination: .liveOverlay, title: "Habillage de live", subtitle: "Compteur de hits et synchro iPhone ↔ iPad", icon: "dot.radiowaves.left.and.right", universe: .studio),
        .init(destination: .vintedPhotos, title: "Photos Vinted", subtitle: "Recadrage 1:1 et 4:5", icon: "photo.artframe", universe: .studio),
        .init(destination: .arbitrageCycles, title: "Risque de réimpression", subtitle: "Réimpressions et plus-values par bloc", icon: "waveform.path.ecg", universe: .business),
        .init(destination: .wishlist, title: "Liste d'envies", subtitle: "Seuils d'achat surveillés", icon: "star.fill", universe: .vault3D),
        .init(destination: .whatsNewHub, title: "Nouveautés", subtitle: "Ouvertures, révision des prix, photo IA", icon: "sparkles", universe: .system),
    ]

    /// Everyday words a seller may type for each tool (at least three each).
    static let keywords: [KardsPortalDestination: [String]] = [
        .devinAI: ["ia", "identifier", "reconnaître", "intelligence"],
        .scannerTab: ["scan", "caméra", "ajouter", "photo"],
        .authenticity: ["fake", "faux", "contrefaçon", "vrai"],
        .preGrading: ["psa", "centrage", "note", "grade"],
        .binderPageScan: ["page", "classeur", "9 cartes", "planche"],
        .lotScan: ["lot", "plusieurs", "rafale", "vrac"],
        .misprint: ["misprint", "erreur", "défaut", "swirl"],
        .binder3D: ["classeur", "pages", "feuilleter", "album"],
        .swipeTinder: ["tri", "trier", "swipe", "classer"],
        .terminalWall: ["cotes", "tableau", "prix", "mur"],
        .collectorHub: ["pokédex", "collection", "audit", "pièces"],
        .masterSet: ["set", "série", "progression", "compléter"],
        .bindersClassic: ["rangement", "emplacement", "classeur", "boîte"],
        .wishlistRadar: ["wishlist", "envies", "alerte", "prix cible"],
        .gradingManager: ["psa", "grading", "gradation", "envoi"],
        .businessProHub: ["arbitrage", "marge", "plateforme", "préparation"],
        .salesTab: ["ventes", "chiffre d'affaires", "ca", "recettes"],
        .intelligenceSuite: ["analyse", "liquidité", "plancher", "rentabilité"],
        .productListings: ["annonce", "texte", "description", "fiche"],
        .urssafInvoice: ["urssaf", "facture", "recettes", "déclaration", "compta"],
        .parcels: ["colis", "envoi", "expédition", "bordereau", "suivi"],
        .clients: ["acheteur", "client", "contact", "historique"],
        .repricing: ["prix", "révision", "repricing", "cote", "ajuster"],
        .marketTreemap: ["marché", "valeur", "répartition", "carte"],
        .sealedEV: ["scellé", "display", "booster", "ouvrir", "ev"],
        .lotBuyout: ["rachat", "lot", "offre", "acheter"],
        .tradeCalc: ["échange", "troc", "trade", "comparer"],
        .consignment: ["dépôt", "commission", "reversement", "consignation"],
        .pdfBackup: ["bilan", "pdf", "sauvegarde", "backup", "compta"],
        .catalogDatabase: ["base", "catalogue", "japonais", "cotes", "scellés"],
        .carouselMystery: ["carrousel", "mystery", "lot mystère", "images"],
        .socialHub: ["tiktok", "youtube", "shorts", "vidéo", "photo", "studio"],
        .videoEditor: ["montage", "vidéo", "découpe", "monteur"],
        .liveRecorderOBS: ["filmer", "obs", "caméra", "enregistrer"],
        .socialConnections: ["youtube", "tiktok", "compte", "publier"],
        .liveBuyerCart: ["live", "panier", "achats", "direct"],
        .photoStudio: ["photo", "studio", "vinted", "annonce", "devant", "dos", "recto", "verso", "associer", "galerie"],
        .thermalCropper: ["bordereau", "bordereaux", "étiquette", "vinted", "pdf", "10x15", "colis", "découpe"],
        .brocanteStealth: ["brocante", "marge", "discret", "vide-grenier"],
        .brocanteHunter: ["brocante", "chasse", "terrain", "vide-grenier"],
        .openings: ["ouverture", "booster", "display", "tirage"],
        .systemControl: ["thème", "couleurs", "apparence", "gaucher", "sons"],
        .settings: ["réglages", "paramètres", "préférences", "options"],
        .analytics: ["statistiques", "stats", "marges", "performances", "pilotage"],
        .howTo: ["aide", "comment", "mode d'emploi", "tutoriel", "guide", "help"],
        .digitalTwin: ["export", "migration", "sauvegarde", "transfert"],
        .bluetoothPrinter: ["imprimante", "bluetooth", "y41bt", "imprimer", "connecter"],
        .qrLabels: ["qr", "étiquette", "étiquettes", "imprimer"],
        .labelScanner: ["qr", "code-barres", "étiquette", "retrouver"],
        .insuranceReport: ["assurance", "inventaire", "pdf", "dossier"],
        .parcelProof: ["preuve", "litige", "colis", "vidéo"],
        .fiscal: ["impôts", "dac7", "tva", "seuils", "fiscalité"],
        .offerSimulator: ["offre", "simulateur", "marge", "lot"],
        .lotSplit: ["dégroupage", "lot", "prix de revient", "prorata"],
        .liveSelling: ["live", "whatnot", "tiktok", "direct"],
        .liveOverlay: ["live", "habillage", "overlay", "compteur"],
        .vintedPhotos: ["photo", "recadrage", "vinted", "carré"],
        .arbitrageCycles: ["réimpression", "risque", "cycle", "plus-value"],
        .wishlist: ["wishlist", "envies", "souhaits", "seuil"],
        .whatsNewHub: ["nouveautés", "nouveau", "ouvertures", "photo ia"]
    ]

    /// Everyday words mapped to the wording used in tool titles.
    static let synonyms: [String: [String]] = [
        "compta": ["bilan", "urssaf", "facture", "tva"],
        "comptabilite": ["bilan", "urssaf", "facture", "tva"],
        "impots": ["urssaf", "tva", "bilan"],
        "sauvegarde": ["backup", "export"],
        "prix": ["cote", "marge"],
        "cotes": ["cote"],
        "base": ["cartes", "scelles"],
        "catalogue": ["base"],
        "japonais": ["jp", "cartes", "scelles"],
        "japon": ["jp", "cartes", "scelles"],
        "vinted": ["vente", "fiche", "colis"],
        "cardmarket": ["vente", "cote"],
        "video": ["monteur", "studio", "camera"],
        "colis": ["expedition", "bordereau"],
        "envoi": ["expedition", "bordereau"],
        "photo": ["studio photo", "photo"],
        "boite": ["scelles"],
        "etiquette": ["etiquettes", "bordereau"]
    ]

    /// Tools taken out of the app when it was refocused on Vinted sales and TikTok videos.
    /// Their screens and data stay in the project; re-listing one is a one-line change here.
    static let retired: Set<KardsPortalDestination> = [
        .marketTreemap, .terminalWall, .arbitrageCycles, .intelligenceSuite, .analytics, .businessProHub,
        .masterSet, .collectorHub, .bindersClassic, .swipeTinder, .openings, .gradingManager, .preGrading, .misprint,
        .consignment, .tradeCalc, .brocanteStealth, .brocanteHunter, .insuranceReport,
        .liveSelling, .liveBuyerCart, .liveOverlay,
        // Reached from the parcel itself.
        .parcelProof,
        // Duplicate hub: its tools (révision des prix, fiscalité, studio photo) are listed on their own.
        .whatsNewHub
    ]

    /// New name of the tools that absorbed others.
    private static let renamed: [KardsPortalDestination: (title: String, subtitle: String)] = [
        .wishlist: ("Liste d'envies", "Seuils d'achat et alertes de prix"),
        .photoStudio: ("Studio photo", "Devant, dos, recadrage, association à la fiche"),
        .lotBuyout: ("Lots et scellés", "Scanner, racheter, dégrouper, offre, ouvrir ou garder"),
        .fiscal: ("Fiscalité", "Seuils DAC7, URSSAF et factures"),
        .repricing: ("Révision des prix", "Réaligner sur les cotes, baisses sûres"),
        .thermalCropper: ("Bordereaux et impression", "Bordereaux, étiquettes QR, imprimante et scanner"),
        .pdfBackup: ("Sauvegarde", "Bilan PDF, fichier .kards, export complet"),
        .settings: ("Réglages", "Apparence, sauvegarde, sécurité, synchronisation"),
        .socialHub: ("Studio", "Photos Vinted, vidéos TikTok et YouTube Shorts"),
        .salesTab: ("Vendre", "Annonces Vinted, ventes, colis, clients"),
        .liveRecorderOBS: ("Caméra 9:16", "Filmer à la verticale pour TikTok et Shorts")
    ]

    static let tools: [KardsPortalToolItem] = baseTools
        .filter { !retired.contains($0.destination) && !KardsToolGroup.absorbed.contains($0.destination) }
        .map { tool in
            let name = renamed[tool.destination]
            var copy = KardsPortalToolItem(destination: tool.destination, title: name?.title ?? tool.title,
                                           subtitle: name?.subtitle ?? tool.subtitle, icon: tool.icon, universe: tool.universe)
            let merged = KardsToolGroup.group(containing: tool.destination)?.members.map(\.destination) ?? [tool.destination]
            copy.keywords = Array(Set(merged.flatMap { keywords[$0] ?? [] })).sorted()
            return copy
        }

    static func tool(_ destination: KardsPortalDestination) -> KardsPortalToolItem? {
        tools.first { $0.destination == destination }
    }

    static func tool(id: String) -> KardsPortalToolItem? {
        tools.first { $0.id == id }
    }

    private static let toolIndex = tools.map {
        ($0, KardsSearchText(title: $0.title, subtitle: $0.subtitle, keywords: $0.keywords))
    }
    private static let actionIndex = KardsQuickAction.allCases.map {
        ($0, KardsSearchText(title: $0.title, subtitle: $0.subtitle, keywords: $0.keywords))
    }
    private static let settingsIndex = KardsSettingsSection.allCases.map {
        ($0, KardsSearchText(title: $0.title, subtitle: $0.subtitle, keywords: $0.keywords))
    }

    /// Tools matching every word of the query, best match first.
    static func search(_ query: String) -> [KardsPortalToolItem] {
        ranked(toolIndex, query: query)
    }

    static func searchActions(_ query: String) -> [KardsQuickAction] {
        ranked(actionIndex, query: query)
    }

    static func searchSettings(_ query: String) -> [KardsSettingsSection] {
        ranked(settingsIndex, query: query)
    }

    private static func ranked<T>(_ entries: [(T, KardsSearchText)], query: String) -> [T] {
        let words = query.normalizedForSearch.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        return entries.enumerated()
            .compactMap { index, entry -> (Int, Int, T)? in
                guard let score = entry.1.score(for: words) else { return nil }
                return (score, index, entry.0)
            }
            .sorted { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1 < $1.1 }
            .map(\.2)
    }
}

/// Normalised words of one catalog entry, with the scoring rules of the search.
struct KardsSearchText {
    private let title: [String]
    private let keywords: [String]
    private let subtitle: [String]
    private let all: [String]

    init(title: String, subtitle: String, keywords: [String]) {
        self.title = Self.words(title)
        self.keywords = keywords.flatMap(Self.words)
        self.subtitle = Self.words(subtitle)
        self.all = self.title + self.keywords + self.subtitle
    }

    private static func words(_ text: String) -> [String] {
        text.normalizedForSearch.split(whereSeparator: { $0 == " " || $0 == "-" || $0 == "/" }).map(String.init)
    }

    /// nil when one word of the query matches nothing.
    func score(for queryWords: [String]) -> Int? {
        var total = 0
        for word in queryWords {
            guard let best = score(word) else { return nil }
            total += best
        }
        return total
    }

    private func score(_ word: String) -> Int? {
        if let first = title.first, first.hasPrefix(word) { return 120 }
        if title.contains(where: { $0.hasPrefix(word) }) { return 100 }
        if keywords.contains(where: { $0.hasPrefix(word) }) { return 60 }
        if subtitle.contains(where: { $0.hasPrefix(word) }) { return 40 }
        if let synonyms = KardsFeatureCatalog.synonyms[word],
           synonyms.contains(where: { synonym in all.contains { $0.hasPrefix(synonym) } }) { return 30 }
        if word.count >= 4, all.contains(where: { Self.isOneTypoAway(word, from: $0) }) { return 20 }
        return nil
    }

    /// Both inputs are normalized ASCII. Only the first mismatch can consume an edit.
    static func isOneTypoAway(_ word: String, from candidate: String) -> Bool {
        var query = word.utf8[...]
        var prefix = candidate.utf8[...]
        guard prefix.count >= query.count - 1 else { return false }
        while let letter = query.first, prefix.first == letter {
            query.removeFirst()
            prefix.removeFirst()
        }
        if query.count <= 1 { return true }
        let tail = query.dropFirst()
        let rest = prefix.dropFirst()
        return prefix.starts(with: tail) || rest.starts(with: tail) || rest.starts(with: query)
    }
}

/// Matching of user data (cards, parcels, sales, clients) on pre-normalised text.
enum KardsDataSearch {
    struct Entry: Identifiable, Sendable {
        let id: UUID
        let haystack: String
    }

    static func entry(_ id: UUID, _ fields: [String?]) -> Entry {
        Entry(id: id, haystack: fields.compactMap { $0 }.joined(separator: " ").normalizedForSearch)
    }

    /// Ids whose text contains every word of the query, in index order.
    static func ids(in index: [Entry], query: String, limit: Int) -> [UUID] {
        let words = query.normalizedForSearch.split(separator: " ").map(String.init)
        guard !words.isEmpty, limit > 0 else { return [] }
        var hits: [UUID] = []
        for entry in index where words.allSatisfy({ entry.haystack.contains($0) }) {
            hits.append(entry.id)
            if hits.count == limit { break }
        }
        return hits
    }
}
