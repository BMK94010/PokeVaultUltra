import Foundation

actor SealedCatalogService {
    private var catalog: [SealedCatalogItemDTO] = []
    private var learnedEANs: [String: SealedCatalogItemDTO] = [:]
    private let learnedKey = "pv.learnedEANMap"
    private var isLoaded = false

    init() {}

    private func ensureLoaded() {
        guard !isLoaded else { return }
        isLoaded = true

        if let url = Bundle.main.url(forResource: "sealed_catalog", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([SealedCatalogItemDTO].self, from: data) {
            catalog = decoded
        } else {
            catalog = Self.builtInBaselineCatalog
        }

        if let data = UserDefaults.standard.data(forKey: learnedKey),
           let decoded = try? JSONDecoder().decode([String: SealedCatalogItemDTO].self, from: data) {
            learnedEANs = decoded
        }
    }

    func allItems() -> [SealedCatalogItemDTO] {
        ensureLoaded()
        return catalog
    }

    func search(query: String, category: SealedCategory? = nil) -> [SealedCatalogItemDTO] {
        ensureLoaded()
        let normalized = query.normalizedForSearch
        return catalog.filter { item in
            if let category, item.category != category { return false }
            if normalized.isEmpty { return true }
            return item.name.normalizedForSearch.contains(normalized)
                || item.setName.normalizedForSearch.contains(normalized)
                || item.setCode.normalizedForSearch.contains(normalized)
                || (item.ean13?.contains(normalized) ?? false)
        }
    }

    func lookup(ean13: String) -> SealedCatalogItemDTO? {
        ensureLoaded()
        let clean = ean13.trimmingCharacters(in: .whitespacesAndNewlines)
        if let learned = learnedEANs[clean] {
            return learned
        }
        return catalog.first { $0.ean13 == clean }
    }

    func learn(ean13: String, item: SealedCatalogItemDTO) {
        ensureLoaded()
        let clean = ean13.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        learnedEANs[clean] = item
        if let encoded = try? JSONEncoder().encode(learnedEANs) {
            UserDefaults.standard.set(encoded, forKey: learnedKey)
        }
    }

    static let builtInBaselineCatalog: [SealedCatalogItemDTO] = [
        SealedCatalogItemDTO(id: "sv85-etb-fr", name: "ETB Évolutions Prismatiques (FR)", setName: "Évolutions Prismatiques", setCode: "EV8.5", category: .etb, language: .fr, ean13: "0820650559990", msrpEUR: 54.99, estimatedMarketEUR: 115.0, releaseYear: 2025),
        SealedCatalogItemDTO(id: "sv85-bundle-fr", name: "Booster Bundle Évolutions Prismatiques (FR)", setName: "Évolutions Prismatiques", setCode: "EV8.5", category: .bundle, language: .fr, ean13: "0820650559983", msrpEUR: 34.99, estimatedMarketEUR: 68.0, releaseYear: 2025),
        SealedCatalogItemDTO(id: "sv35-etb-fr", name: "ETB Pokémon 151 (FR)", setName: "Écarlate et Violet - 151", setCode: "EV3.5", category: .etb, language: .fr, ean13: "0820650556852", msrpEUR: 54.99, estimatedMarketEUR: 155.0, releaseYear: 2023),
        SealedCatalogItemDTO(id: "sv35-bundle-fr", name: "Booster Bundle 151 (FR)", setName: "Écarlate et Violet - 151", setCode: "EV3.5", category: .bundle, language: .fr, ean13: "0820650556869", msrpEUR: 34.99, estimatedMarketEUR: 75.0, releaseYear: 2023),
        SealedCatalogItemDTO(id: "sv35-upc-fr", name: "Coffret Ultra-Premium Mew 151 (FR)", setName: "Écarlate et Violet - 151", setCode: "EV3.5", category: .coffret, language: .fr, ean13: "0820650556890", msrpEUR: 149.99, estimatedMarketEUR: 260.0, releaseYear: 2023),
        SealedCatalogItemDTO(id: "sv8-display-fr", name: "Display 36 Boosters Étincelles Déferlantes (FR)", setName: "Étincelles Déferlantes", setCode: "EV08", category: .display, language: .fr, ean13: "0820650559105", msrpEUR: 199.90, estimatedMarketEUR: 235.0, releaseYear: 2024),
        SealedCatalogItemDTO(id: "sv8-etb-fr", name: "ETB Étincelles Déferlantes (FR)", setName: "Étincelles Déferlantes", setCode: "EV08", category: .etb, language: .fr, ean13: "0820650559112", msrpEUR: 54.99, estimatedMarketEUR: 69.0, releaseYear: 2024),
        SealedCatalogItemDTO(id: "30th-upc-fr", name: "Coffret Ultra-Premium 30ᵉ Anniversaire (FR)", setName: "30ᵉ Anniversaire", setCode: "30TH", category: .coffret, language: .fr, ean13: nil, msrpEUR: 149.99, estimatedMarketEUR: 195.0, releaseYear: 2026),
        SealedCatalogItemDTO(id: "30th-etb-fr", name: "ETB 30ᵉ Anniversaire (FR)", setName: "30ᵉ Anniversaire", setCode: "30TH", category: .etb, language: .fr, ean13: nil, msrpEUR: 59.99, estimatedMarketEUR: 82.0, releaseYear: 2026),
        SealedCatalogItemDTO(id: "30th-bundle-fr", name: "Booster Bundle 30ᵉ Anniversaire (FR)", setName: "30ᵉ Anniversaire", setCode: "30TH", category: .bundle, language: .fr, ean13: nil, msrpEUR: 32.99, estimatedMarketEUR: 45.0, releaseYear: 2026),
        SealedCatalogItemDTO(id: "me06-etb-fr", name: "ETB Règne Delta (FR)", setName: "Règne Delta", setCode: "ME06", category: .etb, language: .fr, ean13: nil, msrpEUR: 54.99, estimatedMarketEUR: 69.0, releaseYear: 2026),
        SealedCatalogItemDTO(id: "sv45-etb-fr", name: "ETB Destinées de Paldea (FR)", setName: "Destinées de Paldea", setCode: "EV4.5", category: .etb, language: .fr, ean13: "0820650557903", msrpEUR: 54.99, estimatedMarketEUR: 82.0, releaseYear: 2024),
        SealedCatalogItemDTO(id: "sv2a-box-jp", name: "Display Pokémon Card 151 (JP)", setName: "Pokémon Card 151 (sv2a)", setCode: "sv2a", category: .display, language: .jp, ean13: "4521329346038", msrpEUR: 42.0, estimatedMarketEUR: 95.0, releaseYear: 2023),
        SealedCatalogItemDTO(id: "sv8a-box-jp", name: "Display Terastal Festival ex (JP)", setName: "Terastal Festival ex (sv8a)", setCode: "sv8a", category: .display, language: .jp, ean13: "4521329362342", msrpEUR: 42.0, estimatedMarketEUR: 82.0, releaseYear: 2024),
        SealedCatalogItemDTO(id: "sv8-tripack-fr", name: "Tripack Étincelles Déferlantes (FR)", setName: "Étincelles Déferlantes", setCode: "EV08", category: .tripack, language: .fr, ean13: "0820650559136", msrpEUR: 17.99, estimatedMarketEUR: 21.0, releaseYear: 2024),
        SealedCatalogItemDTO(id: "sv9-display-fr", name: "Display 36 Boosters Aventures Ensemble (FR)", setName: "Aventures Ensemble", setCode: "EV09", category: .display, language: .fr, ean13: nil, msrpEUR: 199.90, estimatedMarketEUR: 225.0, releaseYear: 2025),
        SealedCatalogItemDTO(id: "sv9-etb-fr", name: "ETB Aventures Ensemble (FR)", setName: "Aventures Ensemble", setCode: "EV09", category: .etb, language: .fr, ean13: nil, msrpEUR: 54.99, estimatedMarketEUR: 68.0, releaseYear: 2025)
    ]
}
