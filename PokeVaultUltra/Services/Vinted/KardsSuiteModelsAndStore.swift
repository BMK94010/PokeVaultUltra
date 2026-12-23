import Foundation
import SwiftData
import Observation

// MARK: - Persistence helper (no silent failures)

@MainActor
enum KardsPersistence {
    @discardableResult
    static func save(_ context: ModelContext, onError: ((String) -> Void)? = nil) -> Bool {
        do {
            try context.save()
            return true
        } catch {
            onError?("Sauvegarde échouée : \(error.localizedDescription)")
            return false
        }
    }
}

// MARK: - Platforms (strictly Vinted + Cardmarket)

enum KardsResalePlatform: String, CaseIterable, Codable, Identifiable, Sendable {
    case vinted
    case cardmarket

    var id: String { rawValue }

    var label: String {
        switch self {
        case .vinted: return "Vinted"
        case .cardmarket: return "Cardmarket"
        }
    }

    var feePercent: Double {
        switch self {
        case .vinted: return 0.0
        case .cardmarket: return 5.0
        }
    }

    var baseURL: String {
        switch self {
        case .vinted: return "https://www.vinted.fr"
        case .cardmarket: return "https://www.cardmarket.com/fr/Pokemon"
        }
    }

    var newListingURL: String {
        switch self {
        case .vinted: return "https://www.vinted.fr/items/new"
        case .cardmarket: return "https://www.cardmarket.com/fr/Pokemon/Products/Singles"
        }
    }
}

// MARK: - Suite Data Models

struct VintedListingSnapshot: Codable, Identifiable, Equatable, Sendable {
    var id: UUID = UUID()
    var stockItemId: UUID
    var platform: KardsResalePlatform
    var title: String
    var description: String
    var priceEUR: Double
    var conditionLabel: String
    var listingURL: String?
    var photoFilenames: [String]
    var viewsCount: Int
    var favoritesCount: Int
    var capturedAt: Date = Date()
    var reason: String // "beforeRelist", "manualBackup", "sold"
}

struct VintedShopProfile: Codable, Identifiable, Equatable, Sendable {
    var id: UUID = UUID()
    var name: String
    var isPersonal: Bool
    var defaultPlatform: KardsResalePlatform = .vinted
    var invoicePrefix: String = "FAC"
    var sellerLegalName: String = ""
    var sellerSiret: String = ""
    var sellerAddress: String = ""
    var isVatExempt293B: Bool = true
    var dailyActionCap: Int = 15
}

struct VintedUserTemplate: Codable, Identifiable, Equatable, Sendable {
    enum MatchRule: String, CaseIterable, Codable, Identifiable, Sendable {
        case all = "Tous"
        case rawCard = "Carte brute"
        case graded = "Gradée"
        case japanese = "Japonaise JP"
        case sealed = "Scellé"
        case bundle = "Lot"
        var id: String { rawValue }

        static let retiredKorean = "Coréenne KR"

        init(from decoder: Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            self = raw == Self.retiredKorean ? .japanese : (MatchRule(rawValue: raw) ?? .all)
        }
    }

    var id: UUID = UUID()
    var name: String
    var platform: KardsResalePlatform = .vinted
    var matchRule: MatchRule = .all
    var titlePattern: String
    var bodyPattern: String
    var defaultHashtags: String = "#pokemon #tcg #cartepokemon"
    var isDefault: Bool = false
}

extension VintedUserTemplate {
    /// Templates saved for the retired Korean rule now target Japanese cards, so their text is switched too.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let wasKorean = (try? c.decode(String.self, forKey: .matchRule)) == MatchRule.retiredKorean
        let fix: (String) -> String = { text in
            guard wasKorean else { return text }
            return [("Coréenne", "Japonaise"), ("coréenne", "japonaise"), ("Coréen", "Japonais"), ("coréen", "japonais"),
                    ("Corée", "Japon"), ("coreen", "japonais"), ("pokemonkr", "pokemonjp"), ("🇰🇷", "🇯🇵")]
                .reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
                .replacingOccurrences(of: #"\bKR\b"#, with: "JP", options: .regularExpression)
        }
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = fix(try c.decode(String.self, forKey: .name))
        platform = try c.decodeIfPresent(KardsResalePlatform.self, forKey: .platform) ?? .vinted
        matchRule = try c.decodeIfPresent(MatchRule.self, forKey: .matchRule) ?? .all
        titlePattern = fix(try c.decode(String.self, forKey: .titlePattern))
        bodyPattern = fix(try c.decode(String.self, forKey: .bodyPattern))
        defaultHashtags = fix(try c.decodeIfPresent(String.self, forKey: .defaultHashtags) ?? "#pokemon #tcg #cartepokemon")
        isDefault = try c.decodeIfPresent(Bool.self, forKey: .isDefault) ?? false
    }
}

struct VintedRelistScheduleRule: Codable, Identifiable, Equatable, Sendable {
    var id: UUID = UUID()
    var name: String
    var isEnabled: Bool = true
    var minAgeDays: Int = 14
    var minPriceEUR: Double = 3.0
    var maxPriceEUR: Double = 500.0
    /// 1 = Sunday ... 7 = Saturday (Calendar.weekday)
    var weekdays: [Int] = [1, 4, 6] // Dim, Mer, Ven
    var hour: Int = 18
    var minute: Int = 30
    var maxItemsPerSlot: Int = 5
    var autoDiscountPercent: Double = 5.0
    var respectFloor: Bool = true
}

struct VintedNegotiationProfile: Codable, Identifiable, Equatable, Sendable {
    var id: UUID = UUID()
    var name: String
    var minPriceEUR: Double
    var maxPriceEUR: Double
    var autoAcceptRatio: Double = 0.90
    var tier1CounterRatio: Double = 0.95
    var tier2CounterRatio: Double = 0.88
    var minMarginEUR: Double = 2.0
    var minMarginPercent: Double = 15.0
    var supplyCostEUR: Double = 0.50
    var includeUrssaf: Bool = true
}

struct VintedFavoriteSequence: Codable, Identifiable, Equatable, Sendable {
    var id: UUID = UUID()
    var name: String
    var minItemPriceEUR: Double = 5.0
    var discountPercent: Double = 5.0
    var variantA: String
    var variantB: String
    var usesA: Int = 0
    var usesB: Int = 0
    var repliesA: Int = 0
    var repliesB: Int = 0
    var salesA: Int = 0
    var salesB: Int = 0

    var conversionRateA: Double { usesA > 0 ? (Double(salesA) / Double(usesA)) * 100 : 0 }
    var conversionRateB: Double { usesB > 0 ? (Double(salesB) / Double(usesB)) * 100 : 0 }
    var replyRateA: Double { usesA > 0 ? (Double(repliesA) / Double(usesA)) * 100 : 0 }
    var replyRateB: Double { usesB > 0 ? (Double(repliesB) / Double(usesB)) * 100 : 0 }
}

struct LegalPoliceLedgerEntry: Codable, Identifiable, Equatable, Sendable {
    var id: UUID = UUID()
    var orderNumber: Int
    var acquiredAt: Date
    var itemDescription: String
    var sku: String
    var provenanceName: String
    var provenanceIdentityRef: String
    var purchasePriceEUR: Double
    var soldAt: Date?
    var salePriceEUR: Double?
    var invoiceNumber: String?
}

struct KardsSuiteState: Codable, Equatable, Sendable {
    var schemaVersion: Int = 1
    var snapshots: [VintedListingSnapshot] = []
    var shopProfiles: [VintedShopProfile] = []
    var customTemplates: [VintedUserTemplate] = []
    var relistRules: [VintedRelistScheduleRule] = []
    var negotiationProfiles: [VintedNegotiationProfile] = []
    var favoriteSequences: [VintedFavoriteSequence] = []
    var policeLedger: [LegalPoliceLedgerEntry] = []
    var lastInvoiceSequenceByYear: [String: Int] = [:]
    var dailyActionDateKey: String = ""
    var dailyActionCount: Int = 0
}

// MARK: - Persistent Store

@MainActor
@Observable
final class KardsSuiteStore {
    static let shared = KardsSuiteStore()

    var state: KardsSuiteState

    private let fileURL: URL

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let dir = base.appendingPathComponent("KardsSuite", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            self.fileURL = dir.appendingPathComponent("kards_suite_v16.json")
        }

        if let data = try? Data(contentsOf: self.fileURL),
           let decoded = try? JSONDecoder().decode(KardsSuiteState.self, from: data) {
            self.state = decoded
        } else {
            self.state = Self.defaultState()
            save()
        }
        ensureDefaultsIfEmpty()
    }

    func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(state) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    func exportRawData() -> Data? {
        try? JSONEncoder().encode(state)
    }

    func importRawData(_ data: Data) -> Bool {
        guard let decoded = try? JSONDecoder().decode(KardsSuiteState.self, from: data) else { return false }
        state = decoded
        ensureDefaultsIfEmpty()
        save()
        return true
    }

    // MARK: - Daily human-cadence cap

    func recordDailyAction(count: Int = 1, now: Date = Date()) {
        let key = Self.dayKey(now)
        if state.dailyActionDateKey != key {
            state.dailyActionDateKey = key
            state.dailyActionCount = 0
        }
        state.dailyActionCount += max(0, count)
        save()
    }

    func todayActionCount(now: Date = Date()) -> Int {
        state.dailyActionDateKey == Self.dayKey(now) ? state.dailyActionCount : 0
    }

    var activeDailyCap: Int {
        state.shopProfiles.first?.dailyActionCap ?? 15
    }

    // MARK: - Snapshots (Coffre d'annonces)

    func saveSnapshot(_ snap: VintedListingSnapshot) {
        state.snapshots.insert(snap, at: 0)
        if state.snapshots.count > 500 {
            state.snapshots = Array(state.snapshots.prefix(500))
        }
        save()
    }

    // MARK: - Sequential Invoice Numbers (strict, no gap)

    func nextInvoiceNumber(prefix: String = "FAC", date: Date = Date()) -> String {
        let year = String(Calendar.current.component(.year, from: date))
        let next = (state.lastInvoiceSequenceByYear[year] ?? 0) + 1
        state.lastInvoiceSequenceByYear[year] = next
        save()
        return String(format: "%@-%@-%04d", prefix.isEmpty ? "FAC" : prefix, year, next)
    }

    // MARK: - Police Ledger (strict sequential orderNumber)

    func appendPoliceLedger(
        acquiredAt: Date,
        itemDescription: String,
        sku: String,
        provenanceName: String,
        provenanceIdentityRef: String,
        purchasePriceEUR: Double,
        soldAt: Date? = nil,
        salePriceEUR: Double? = nil,
        invoiceNumber: String? = nil
    ) -> LegalPoliceLedgerEntry {
        let nextOrder = (state.policeLedger.map(\.orderNumber).max() ?? 0) + 1
        let entry = LegalPoliceLedgerEntry(
            orderNumber: nextOrder,
            acquiredAt: acquiredAt,
            itemDescription: itemDescription,
            sku: sku,
            provenanceName: provenanceName.isEmpty ? "Non renseigné" : provenanceName,
            provenanceIdentityRef: provenanceIdentityRef,
            purchasePriceEUR: purchasePriceEUR,
            soldAt: soldAt,
            salePriceEUR: salePriceEUR,
            invoiceNumber: invoiceNumber
        )
        state.policeLedger.insert(entry, at: 0)
        save()
        return entry
    }

    // MARK: - Defaults

    private func ensureDefaultsIfEmpty() {
        let defaults = Self.defaultState()
        var dirty = false
        if state.shopProfiles.isEmpty { state.shopProfiles = defaults.shopProfiles; dirty = true }
        if state.customTemplates.isEmpty { state.customTemplates = defaults.customTemplates; dirty = true }
        if state.relistRules.isEmpty { state.relistRules = defaults.relistRules; dirty = true }
        if state.negotiationProfiles.isEmpty { state.negotiationProfiles = defaults.negotiationProfiles; dirty = true }
        if state.favoriteSequences.isEmpty { state.favoriteSequences = defaults.favoriteSequences; dirty = true }
        if dirty { save() }
    }

    private static func dayKey(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    static func defaultState() -> KardsSuiteState {
        KardsSuiteState(
            shopProfiles: [
                VintedShopProfile(name: "Boutique Perso", isPersonal: true, defaultPlatform: .vinted, invoicePrefix: "PERSO", dailyActionCap: 15),
                VintedShopProfile(name: "Boutique Pro Pokémon", isPersonal: false, defaultPlatform: .vinted, invoicePrefix: "FAC", dailyActionCap: 25)
            ],
            customTemplates: [
                VintedUserTemplate(
                    name: "Carte Vinted Collectionneur",
                    platform: .vinted,
                    matchRule: .rawCard,
                    titlePattern: "Pokémon {langue} {nom} {numero} {serie} ({etat})",
                    bodyPattern: "Carte Pokémon authentique {langue} : {nom} ({serie} {numero}).\nÉtat : {etat}.\n\nEnvoi rapide et soigné sous sleeve + toploader + carton rigide.\nRéduction activée sur les lots.\nRéf. {sku}\n\n{hashtags}",
                    defaultHashtags: "#pokemon #cartepokemon #tcg #collectionpokemon",
                    isDefault: true
                ),
                VintedUserTemplate(
                    name: "Carte Japonaise JP Vinted",
                    platform: .vinted,
                    matchRule: .japanese,
                    titlePattern: "Pokémon Japonais JP {nom} {numero} {serie} ({etat})",
                    bodyPattern: "Carte Pokémon officielle version japonaise (JP) : {nom} ({serie} {numero}).\nÉtat : {etat}.\n\nExpédiée depuis la France sous sleeve + toploader.\nRéf. {sku}\n\n{hashtags}",
                    defaultHashtags: "#pokemonjaponais #pokemonjp #cartepokemon #tcg",
                    isDefault: false
                ),
                VintedUserTemplate(
                    name: "Scellé Vinted",
                    platform: .vinted,
                    matchRule: .sealed,
                    titlePattern: "Pokémon {langue} {nom} — Produit scellé neuf",
                    bodyPattern: "Produit Pokémon officiel neuf et scellé d'usine : {nom} ({serie}).\nEmballage bulle + carton renforcé.\nRéf. {sku}\n\n{hashtags}",
                    defaultHashtags: "#pokemon #scellepokemon #displaypokemon #etb",
                    isDefault: false
                ),
                VintedUserTemplate(
                    name: "Commentaire Cardmarket",
                    platform: .cardmarket,
                    matchRule: .all,
                    titlePattern: "{nom} ({serie} {numero}) - {etat}",
                    bodyPattern: "{etat} | {langue} | Envoi soigné sleeve + toploader | Réf {sku}",
                    defaultHashtags: "",
                    isDefault: false
                )
            ],
            relistRules: [
                VintedRelistScheduleRule(name: "Cartes dormantes > 14 j (Dim/Mer/Ven 18h30)", minAgeDays: 14, minPriceEUR: 3, maxPriceEUR: 500, weekdays: [1, 4, 6], hour: 18, minute: 30, maxItemsPerSlot: 5, autoDiscountPercent: 5, respectFloor: true)
            ],
            negotiationProfiles: [
                VintedNegotiationProfile(name: "Petites cartes (< 15 €)", minPriceEUR: 0, maxPriceEUR: 15, autoAcceptRatio: 0.88, tier1CounterRatio: 0.94, tier2CounterRatio: 0.88, minMarginEUR: 1.5, minMarginPercent: 15),
                VintedNegotiationProfile(name: "Cartes & Scellés (15–150 €)", minPriceEUR: 15, maxPriceEUR: 150, autoAcceptRatio: 0.90, tier1CounterRatio: 0.95, tier2CounterRatio: 0.90, minMarginEUR: 4.0, minMarginPercent: 15),
                VintedNegotiationProfile(name: "Pièces rares / Gradées (> 150 €)", minPriceEUR: 150, maxPriceEUR: 10000, autoAcceptRatio: 0.93, tier1CounterRatio: 0.97, tier2CounterRatio: 0.93, minMarginEUR: 15.0, minMarginPercent: 12)
            ],
            favoriteSequences: [
                VintedFavoriteSequence(
                    name: "Relance douce −5 %",
                    minItemPriceEUR: 6.0,
                    discountPercent: 5.0,
                    variantA: "Bonjour {prenom} ! Merci pour le favori sur {article}. Je peux vous faire un petit geste à {prix_offre} avec envoi rapide sous sleeve + toploader si elle vous intéresse.",
                    variantB: "Hello {prenom}, {article} est toujours dispo ! Je prépare mes colis aujourd'hui, je peux vous la laisser à {prix_offre} si vous voulez qu'elle parte avec."
                ),
                VintedFavoriteSequence(
                    name: "Relance lot −10 %",
                    minItemPriceEUR: 15.0,
                    discountPercent: 10.0,
                    variantA: "Bonjour {prenom} ! Merci pour le favori sur {article}. Je fais −10 % dès aujourd'hui ({prix_offre}) et encore plus si vous créez un lot dans mon dressing.",
                    variantB: "Salut {prenom} ! Intéressé par {article} ? Je peux descendre à {prix_offre} ou vous préparer un lot personnalisé avec d'autres cartes de la série."
                )
            ]
        )
    }
}
