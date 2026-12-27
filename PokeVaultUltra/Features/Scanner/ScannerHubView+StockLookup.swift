import SwiftUI
import SwiftData
import OSLog

private let scannerLookupLogger = Logger(subsystem: "com.pokevault.ultra", category: "scanner-lookup")

/// Recherches ponctuelles du scanner via des `FetchDescriptor` ciblés, au lieu de matérialiser
/// tout l'inventaire et toute la wishlist avec des `@Query` non filtrées.
extension ScannerHubView {
    func existingStockMatch(for card: MatchedCardCandidate) -> StockItem? {
        let cardId: String? = card.id
        let predicate: Predicate<StockItem>
        switch container.activeWorkspace {
        case .all:
            predicate = #Predicate { $0.quantity > 0 && $0.apiCardId == cardId }
        case .perso, .pro:
            let personal = container.activeWorkspace == .perso
            predicate = #Predicate { $0.quantity > 0 && $0.apiCardId == cardId && $0.isPersonal == personal }
        }
        var descriptor = FetchDescriptor<StockItem>(predicate: predicate)
        descriptor.fetchLimit = 1
        return fetchForScanner(descriptor).first
    }

    func isWishlisted(_ card: MatchedCardCandidate) -> Bool {
        let cardId: String? = card.id
        var byId = FetchDescriptor<WishlistItem>(predicate: #Predicate { $0.apiCardId == cardId })
        byId.fetchLimit = 1
        if !fetchForScanner(byId).isEmpty { return true }

        let target = card.name.normalizedForSearch
        var byName = FetchDescriptor<WishlistItem>(predicate: #Predicate { $0.name != "" })
        byName.propertiesToFetch = [\.name]
        return fetchForScanner(byName).contains { $0.name.normalizedForSearch.contains(target) }
    }

    func fetchStockItem(id: UUID) -> StockItem? {
        var descriptor = FetchDescriptor<StockItem>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return fetchForScanner(descriptor).first
    }

    func fetchStockItems(ids: [UUID]) -> [StockItem] {
        guard !ids.isEmpty else { return [] }
        return fetchForScanner(FetchDescriptor<StockItem>(predicate: #Predicate { ids.contains($0.id) }))
    }

    /// Mémorise le match stock / wishlist de la suggestion affichée, pour ne pas le recalculer dans `body`.
    func refreshSuggestionLookup() {
        guard let card = viewModel.topSuggestion else {
            suggestionLookup = nil
            return
        }
        suggestionLookup = ScannerSuggestionLookup(
            cardId: card.id,
            stockMatch: existingStockMatch(for: card),
            isWishlisted: isWishlisted(card)
        )
    }

    private func fetchForScanner<T: PersistentModel>(_ descriptor: FetchDescriptor<T>) -> [T] {
        do {
            return try modelContext.fetch(descriptor)
        } catch {
            scannerLookupLogger.error("Échec de la recherche SwiftData du scanner : \(error.localizedDescription, privacy: .public)")
            return []
        }
    }
}

struct ScannerSuggestionLookup {
    let cardId: String
    let stockMatch: StockItem?
    let isWishlisted: Bool
}
