import Foundation
import SwiftData

@Model
final class StockItem {
    var id: UUID = UUID()
    var pokepokaRemoteId: String?
    var stockBucketRaw: String = StockBucket.binderFR.rawValue
    var itemTypeRaw: String = ItemType.singleCard.rawValue
    var apiCardId: String?
    var eanCode: String?
    var name: String = ""
    var setId: String?
    var setName: String = ""
    var cardNumber: String?
    var rarity: String?
    var imageURLString: String?
    var localImageFilename: String?

    var languageRaw: String = CardLanguage.fr.rawValue
    var conditionRaw: String = CardCondition.nearMint.rawValue
    var variantRaw: String = CardVariant.normal.rawValue
    var sealedCategoryRaw: String?
    var gradingCompanyRaw: String?
    var gradeValue: String?
    var certNumber: String?

    var storageLocation: String = ""
    var quantity: Int = 1

    var purchasePriceUnit: Double = 0.0
    var purchaseDate: Date = Date()
    var purchaseSource: String = ""
    var targetSalePriceUnit: Double = 0.0
    var marketQuoteUnit: Double = 0.0
    var isManualPriceOverride: Bool = false
    var discountPercent: Double = 0.0
    var lastQuoteUpdate: Date?

    var isListedInShop: Bool = false
    var isListedOnVinted: Bool = false
    var vintedListingURL: String?
    var vintedStatusRaw: String? = nil
    var vintedListedAt: Date? = nil
    var vintedLastRefreshAt: Date? = nil
    var vintedPriceEUR: Double? = nil
    var vintedPriceHistoryRaw: String = ""
    var vintedFavoritesCount: Int = 0
    var vintedViewsCount: Int = 0
    var vintedPhotoOrderRaw: String = ""
    var vintedExcludedFromQueue: Bool = false
    var sku: String = ""
    var shopProfileId: UUID? = nil
    var scheduledPublishAt: Date? = nil
    var cardmarketStatusRaw: String? = nil
    var cardmarketPriceEUR: Double? = nil
    var cardmarketListedAt: Date? = nil
    var lifecycleStageRaw: String? = nil
    var vintedAutoRequeueOnSale: Bool = true
    var isListedOnCardmarket: Bool = false
    var cardmarketURL: String?
    var isListedOnLeboncoin: Bool = false
    var leboncoinURL: String?
    var isPersonal: Bool = false
    var tagsRaw: String = ""
    var notes: String = ""

    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    @Relationship(inverse: \Binder.items)
    var binders: [Binder]?

    @Relationship(deleteRule: .cascade, inverse: \PriceSnapshot.item)
    var priceHistory: [PriceSnapshot]?

    init(
        id: UUID = UUID(),
        pokepokaRemoteId: String? = nil,
        stockBucket: StockBucket = .binderFR,
        itemType: ItemType = .singleCard,
        apiCardId: String? = nil,
        eanCode: String? = nil,
        name: String = "",
        setId: String? = nil,
        setName: String = "",
        cardNumber: String? = nil,
        rarity: String? = nil,
        imageURLString: String? = nil,
        localImageFilename: String? = nil,
        language: CardLanguage = .fr,
        condition: CardCondition = .nearMint,
        variant: CardVariant = .normal,
        sealedCategory: SealedCategory? = nil,
        gradingCompany: GradingCompany? = nil,
        gradeValue: String? = nil,
        certNumber: String? = nil,
        storageLocation: String = "",
        quantity: Int = 1,
        purchasePriceUnit: Double = 0.0,
        purchaseDate: Date = Date(),
        purchaseSource: String = "",
        targetSalePriceUnit: Double = 0.0,
        marketQuoteUnit: Double = 0.0,
        isManualPriceOverride: Bool = false,
        discountPercent: Double = 0.0,
        lastQuoteUpdate: Date? = nil,
        notes: String = ""
    ) {
        self.id = id
        self.pokepokaRemoteId = pokepokaRemoteId
        self.stockBucketRaw = stockBucket.rawValue
        self.itemTypeRaw = itemType.rawValue
        self.apiCardId = apiCardId
        self.eanCode = eanCode
        self.name = name
        self.setId = setId
        self.setName = setName
        self.cardNumber = cardNumber
        self.rarity = rarity
        self.imageURLString = imageURLString
        self.localImageFilename = localImageFilename
        self.languageRaw = language.rawValue
        self.conditionRaw = condition.rawValue
        self.variantRaw = variant.rawValue
        self.sealedCategoryRaw = sealedCategory?.rawValue
        self.gradingCompanyRaw = gradingCompany?.rawValue
        self.gradeValue = gradeValue
        self.certNumber = certNumber
        self.storageLocation = storageLocation
        self.quantity = quantity
        self.purchasePriceUnit = purchasePriceUnit
        self.purchaseDate = purchaseDate
        self.purchaseSource = purchaseSource
        self.targetSalePriceUnit = targetSalePriceUnit
        self.marketQuoteUnit = marketQuoteUnit
        self.isManualPriceOverride = isManualPriceOverride
        self.discountPercent = discountPercent
        self.lastQuoteUpdate = lastQuoteUpdate
        self.notes = notes
    }

    var stockBucket: StockBucket {
        get { StockBucket(rawValue: stockBucketRaw) ?? .binderFR }
        set { stockBucketRaw = newValue.rawValue }
    }

    var itemType: ItemType {
        get { ItemType(rawValue: itemTypeRaw) ?? .singleCard }
        set { itemTypeRaw = newValue.rawValue }
    }

    var language: CardLanguage {
        get { CardLanguage(rawValue: languageRaw) ?? .fr }
        set { languageRaw = newValue.rawValue }
    }

    var condition: CardCondition {
        get { CardCondition(rawValue: conditionRaw) ?? .nearMint }
        set { conditionRaw = newValue.rawValue }
    }

    var variant: CardVariant {
        get { CardVariant(rawValue: variantRaw) ?? .normal }
        set { variantRaw = newValue.rawValue }
    }

    var sealedCategory: SealedCategory? {
        get { sealedCategoryRaw.flatMap(SealedCategory.init(rawValue:)) }
        set { sealedCategoryRaw = newValue?.rawValue }
    }

    var gradingCompany: GradingCompany? {
        get { gradingCompanyRaw.flatMap(GradingCompany.init(rawValue:)) }
        set { gradingCompanyRaw = newValue?.rawValue }
    }

    var effectiveSalePriceUnit: Double {
        let base = targetSalePriceUnit > 0 ? targetSalePriceUnit : marketQuoteUnit
        guard discountPercent > 0 else { return base }
        return max(0, base * (1.0 - discountPercent / 100.0))
    }

    var effectiveValuationUnit: Double {
        if marketQuoteUnit > 0 { return marketQuoteUnit }
        if targetSalePriceUnit > 0 { return targetSalePriceUnit }
        return purchasePriceUnit
    }

    var totalPurchaseCost: Double {
        purchasePriceUnit * Double(max(0, quantity))
    }

    var totalPotentialValue: Double {
        effectiveSalePriceUnit * Double(max(0, quantity))
    }

    var totalMarketValue: Double {
        effectiveValuationUnit * Double(max(0, quantity))
    }

    var unrealizedProfitTotal: Double {
        totalMarketValue - totalPurchaseCost
    }

    var unrealizedProfitPercent: Double {
        guard totalPurchaseCost > 0 else { return 0 }
        return (unrealizedProfitTotal / totalPurchaseCost) * 100.0
    }

    var quoteDeltaPercent: Double {
        guard marketQuoteUnit > 0, targetSalePriceUnit > 0 else { return 0 }
        return ((effectiveSalePriceUnit - marketQuoteUnit) / marketQuoteUnit) * 100.0
    }

    var activeListedPlatforms: [SaleChannel] {
        var result: [SaleChannel] = []
        if isListedOnVinted { result.append(.vinted) }
        if isListedOnCardmarket { result.append(.cardmarket) }
        if isListedOnLeboncoin { result.append(.leboncoin) }
        if isListedInShop { result.append(.boutique) }
        return result
    }

    /// En ligne sur au moins une plateforme (Vinted, Cardmarket, Leboncoin ou boutique).
    var isListedForSale: Bool {
        isListedOnVinted || isListedOnCardmarket || isListedOnLeboncoin || isListedInShop
    }

    func isPhotographedForListing(in gallery: VaultPhotoGalleryStore) -> Bool {
        quantity > 0 && itemType != .sealedProduct && !isListedForSale &&
            vintedStatus != .sold && vintedStatus?.isActiveOnVinted != true &&
            gallery.primaryPhoto(for: self) != nil
    }

    /// Les suggestions automatiques excluent la collection perso. Les sélecteurs manuels suivent l’espace actif.
    var needsListing: Bool { !isPersonal && isPhotographedForListing(in: .shared) }

    var isDormant: Bool {
        quantity > 0 && purchaseDate.daysSince() >= 30
    }

    var duplicateSignature: String {
        [
            name.normalizedForSearch,
            setName.normalizedForSearch,
            (cardNumber ?? "").normalizedForSearch,
            languageRaw,
            conditionRaw,
            variantRaw
        ].joined(separator: "|")
    }

    var vintedStatus: VintedListingStatus? {
        get {
            if let raw = vintedStatusRaw, let parsed = VintedListingStatus(rawValue: raw) {
                return parsed
            }
            return isListedOnVinted ? .online : nil
        }
        set {
            vintedStatusRaw = newValue?.rawValue
            isListedOnVinted = newValue?.isActiveOnVinted ?? false
        }
    }

    var effectiveVintedPriceEUR: Double {
        if let v = vintedPriceEUR, v > 0 { return v }
        if effectiveSalePriceUnit > 0 { return effectiveSalePriceUnit }
        return effectiveValuationUnit
    }

    var vintedAgeAnchorDate: Date {
        vintedLastRefreshAt ?? vintedListedAt ?? updatedAt
    }

    var vintedPriceHistoryPoints: [(date: Date, priceEUR: Double)] {
        vintedPriceHistoryRaw
            .split(separator: ";")
            .compactMap { entry -> (Date, Double)? in
                let parts = entry.split(separator: "|")
                guard parts.count == 2,
                      let ts = Double(parts[0]),
                      let price = Double(parts[1]) else { return nil }
                return (Date(timeIntervalSince1970: ts), price)
            }
            .sorted { $0.date < $1.date }
    }

    func recordVintedPrice(_ priceEUR: Double, at date: Date = Date()) {
        let rounded = (priceEUR * 100).rounded() / 100
        vintedPriceEUR = rounded
        let entry = "\(Int(date.timeIntervalSince1970))|\(String(format: "%.2f", rounded))"
        if vintedPriceHistoryRaw.isEmpty {
            vintedPriceHistoryRaw = entry
        } else {
            vintedPriceHistoryRaw += ";\(entry)"
        }
    }

    var cardmarketStatus: VintedListingStatus? {
        get {
            if let raw = cardmarketStatusRaw, let parsed = VintedListingStatus(rawValue: raw) {
                return parsed
            }
            return isListedOnCardmarket ? .online : nil
        }
        set {
            cardmarketStatusRaw = newValue?.rawValue
            isListedOnCardmarket = newValue?.isActiveOnVinted ?? false
        }
    }

    var effectiveCardmarketPriceEUR: Double {
        if let p = cardmarketPriceEUR, p > 0 { return p }
        return max(effectiveVintedPriceEUR, effectiveValuationUnit)
    }

    var resolvedSKU: String {
        if !sku.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return sku }
        return Self.generateSKU(language: language, setName: setName, cardNumber: cardNumber, id: id)
    }

    static func generateSKU(language: CardLanguage, setName: String, cardNumber: String?, id: UUID) -> String {
        let lang = language.rawValue.uppercased().prefix(2)
        let setClean = setName.uppercased().filter { $0.isLetter || $0.isNumber }
        let setCode = setClean.isEmpty ? "GEN" : String(setClean.prefix(4))
        let numClean = (cardNumber ?? "").uppercased().filter { $0.isLetter || $0.isNumber }
        let numCode = numClean.isEmpty ? "000" : String(numClean.prefix(4))
        let suffix = String(id.uuidString.prefix(4)).uppercased()
        return "KDS-\(lang)-\(setCode)-\(numCode)-\(suffix)"
    }
}
