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
}
