import Foundation
import SwiftData
import Observation

enum StockDisplayMode: String, CaseIterable {
    case grid = "Cartes"
    case table = "Tableur"
}

enum StockSortOption: String, CaseIterable, Identifiable {
    case recent = "Récents"
    case highestValue = "Valeur décroissante"
    case nameAZ = "Nom A → Z"
    case location = "Emplacement"

    var id: String { rawValue }
}

@Observable
@MainActor
final class StocksViewModel {
    var selectedBucket: StockBucket? = nil
    var searchText: String = ""
    var selectedCondition: CardCondition? = nil
    var selectedLanguage: CardLanguage? = nil
    var selectedVariant: CardVariant? = nil
    var selectedRarity: String = ""
    var onlyListedOnVinted: Bool = false
    var showOutOfStock: Bool = false
    var displayMode: StockDisplayMode = .grid
    var sortOption: StockSortOption = .recent
    var selectedForLabels: Set<UUID> = []

    func filteredItems(from allItems: [StockItem]) -> [StockItem] {
        let q = searchText.normalizedForSearch

        let filtered = allItems.filter { item in
            if !showOutOfStock && item.quantity <= 0 { return false }
            if let selectedBucket, item.stockBucket != selectedBucket { return false }
            if let selectedCondition, item.condition != selectedCondition { return false }
            if let selectedLanguage, item.language != selectedLanguage { return false }
            if let selectedVariant, item.variant != selectedVariant { return false }
            if !selectedRarity.isEmpty, !(item.rarity?.normalizedForSearch.contains(selectedRarity.normalizedForSearch) ?? false) {
                return false
            }
            if onlyListedOnVinted && !item.isListedOnVinted { return false }
            if !q.isEmpty {
                let matches = item.name.normalizedForSearch.contains(q)
                    || item.setName.normalizedForSearch.contains(q)
                    || item.storageLocation.normalizedForSearch.contains(q)
                    || (item.cardNumber?.normalizedForSearch.contains(q) ?? false)
                    || (item.rarity?.normalizedForSearch.contains(q) ?? false)
                if !matches { return false }
            }
            return true
        }

        switch sortOption {
        case .recent:
            return filtered.sorted { $0.updatedAt > $1.updatedAt }
        case .highestValue:
            return filtered.sorted { $0.totalMarketValue > $1.totalMarketValue }
        case .nameAZ:
            return filtered.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .location:
            return filtered.sorted { $0.storageLocation.localizedCaseInsensitiveCompare($1.storageLocation) == .orderedAscending }
        }
    }

    func duplicateGroups(from allItems: [StockItem]) -> [[StockItem]] {
        let grouped = Dictionary(grouping: allItems.filter { $0.quantity > 0 }, by: \.duplicateSignature)
        return grouped.values.filter { $0.count > 1 }.sorted { $0.count > $1.count }
    }

    func mergeDuplicateGroup(_ group: [StockItem], context: ModelContext) {
        guard let primary = group.first, group.count > 1 else { return }
        for duplicate in group.dropFirst() {
            let newPRU = LotSplitCalculator.weightedAveragePRU(
                q1: primary.quantity,
                p1: primary.purchasePriceUnit,
                q2: duplicate.quantity,
                p2: duplicate.purchasePriceUnit
            )
            primary.quantity += duplicate.quantity
            primary.purchasePriceUnit = newPRU
            primary.isListedOnVinted = primary.isListedOnVinted || duplicate.isListedOnVinted
            primary.isListedOnCardmarket = primary.isListedOnCardmarket || duplicate.isListedOnCardmarket
            primary.isListedOnLeboncoin = primary.isListedOnLeboncoin || duplicate.isListedOnLeboncoin
            Self.inheritMissingDetails(from: duplicate, into: primary)
            primary.updatedAt = Date()
            context.delete(duplicate)
        }
        KardsPersistence.save(context)
        Haptics.notification(.success)
    }

    /// Keeps the photo, links and notes of a duplicate that the kept item lacks.
    static func inheritMissingDetails(from duplicate: StockItem, into primary: StockItem) {
        func fill(_ keyPath: ReferenceWritableKeyPath<StockItem, String?>) {
            if (primary[keyPath: keyPath] ?? "").isEmpty, let value = duplicate[keyPath: keyPath], !value.isEmpty {
                primary[keyPath: keyPath] = value
            }
        }
        [\StockItem.localImageFilename, \.imageURLString, \.vintedListingURL, \.cardmarketURL,
         \.leboncoinURL, \.apiCardId, \.eanCode].forEach(fill)
        if primary.storageLocation.isEmpty { primary.storageLocation = duplicate.storageLocation }
        if primary.marketQuoteUnit == 0 { primary.marketQuoteUnit = duplicate.marketQuoteUnit }
        if primary.targetSalePriceUnit == 0 { primary.targetSalePriceUnit = duplicate.targetSalePriceUnit }
        if !duplicate.notes.isEmpty, !primary.notes.contains(duplicate.notes) {
            primary.notes = primary.notes.isEmpty ? duplicate.notes : primary.notes + "\n" + duplicate.notes
        }
    }

    func applyDiscount(_ percent: Double, to items: [StockItem], context: ModelContext) {
        for item in items {
            item.discountPercent = max(0, min(90, percent))
            item.updatedAt = Date()
        }
        KardsPersistence.save(context)
        Haptics.notification(.success)
    }

    func toggleLabelSelection(_ id: UUID) {
        if selectedForLabels.contains(id) {
            selectedForLabels.remove(id)
        } else {
            selectedForLabels.insert(id)
        }
        Haptics.selection()
    }
}
