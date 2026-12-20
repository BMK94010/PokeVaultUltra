import Foundation

/// Sealed products come from the offline KARDS catalog (real Cardmarket products and quotes).
/// Barcodes are learned on the device: the first time an EAN is scanned the user picks the product once.
actor SealedCatalogService {
    private var learnedEANs: [String: SealedCatalogItemDTO] = [:]
    private let learnedKey = "pv.learnedEANMap"
    private var isLoaded = false

    init() {}

    private func ensureLoaded() {
        guard !isLoaded else { return }
        isLoaded = true
        if let data = UserDefaults.standard.data(forKey: learnedKey),
           let decoded = try? JSONDecoder().decode([String: SealedCatalogItemDTO].self, from: data) {
            learnedEANs = decoded
        }
    }

    func search(query: String, category: SealedCategory? = nil) async -> [SealedCatalogItemDTO] {
        let products = await KardsCatalogEngine.shared.sealed(query: query, category: category)
        return products.map { product in
            SealedCatalogItemDTO(
                id: "cm-\(product.productId)",
                name: product.name,
                setName: product.expansionName,
                setCode: "",
                category: product.category,
                // Cardmarket products are not language-specific; stock items default to French.
                language: .fr,
                ean13: nil,
                msrpEUR: 0,
                estimatedMarketEUR: product.quote?.marketEUR ?? 0,
                releaseYear: Int(product.dateAdded.prefix(4)) ?? 0
            )
        }
    }

    func lookup(ean13: String) -> SealedCatalogItemDTO? {
        ensureLoaded()
        return learnedEANs[ean13.trimmingCharacters(in: .whitespacesAndNewlines)]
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
}
