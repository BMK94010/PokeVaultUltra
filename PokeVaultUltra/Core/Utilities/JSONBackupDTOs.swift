import Foundation

enum BackupImportMode: String, CaseIterable, Identifiable, Sendable {
    case merge = "Fusionner"
    case replace = "Remplacer tout"

    var id: String { rawValue }
}

struct FullBackupSnapshotDTO: Codable, Sendable {
    let schemaVersion: Int
    let exportedAt: Date
    let stockItems: [StockItemBackupDTO]
    let sales: [SaleBackupDTO]
    let purchases: [PurchaseBackupDTO]
    let parcels: [ParcelBackupDTO]
    let supplies: [SupplyBackupDTO]
    let clients: [ClientBackupDTO]
    let wishlist: [WishlistBackupDTO]
    let openings: [OpeningBackupDTO]
    let binders: [BinderBackupDTO]
}

struct StockItemBackupDTO: Codable, Sendable {
    let id: UUID
    let pokepokaRemoteId: String?
    let stockBucketRaw: String
    let itemTypeRaw: String
    let apiCardId: String?
    let eanCode: String?
    let name: String
    let setId: String?
    let setName: String
    let cardNumber: String?
    let rarity: String?
    let imageURLString: String?
    let languageRaw: String
    let conditionRaw: String
    let variantRaw: String
    let sealedCategoryRaw: String?
    let gradingCompanyRaw: String?
    let gradeValue: String?
    let certNumber: String?
    let storageLocation: String
    let quantity: Int
    let purchasePriceUnit: Double
    let purchaseDate: Date
    let purchaseSource: String
    let targetSalePriceUnit: Double
    let marketQuoteUnit: Double
    let isManualPriceOverride: Bool
    let discountPercent: Double
    let isListedInShop: Bool
    let isListedOnVinted: Bool
    let vintedListingURL: String?
    let isListedOnCardmarket: Bool
    let cardmarketURL: String?
    let isListedOnLeboncoin: Bool
    let leboncoinURL: String?
    let notes: String
}

struct SaleBackupDTO: Codable, Sendable {
    let id: UUID
    let receiptNumber: String
    let date: Date
    let itemId: UUID?
    let itemName: String
    let setName: String
    let quantitySold: Int
    let grossAmountEUR: Double
    let platformFeesEUR: Double
    let shippingCostEUR: Double
    let supplyCostEUR: Double
    let unitPurchaseCostEUR: Double
    let channelRaw: String
    let buyerName: String
    let notes: String
}

struct PurchaseBackupDTO: Codable, Sendable {
    let id: UUID
    let date: Date
    let title: String
    let supplier: String
    let totalAmountEUR: Double
    let itemCount: Int
    let paymentMethod: String
    let notes: String
}

struct ParcelBackupDTO: Codable, Sendable {
    let id: UUID
    let trackingNumber: String
    let carrier: String
    let statusRaw: String
    let recipientName: String
    let saleSummary: String
    let createdAt: Date
    let notes: String
}

struct SupplyBackupDTO: Codable, Sendable {
    let id: UUID
    let name: String
    let categoryRaw: String
    let quantity: Int
    let lowStockThreshold: Int
    let unitCostEUR: Double
    let supplier: String
}

struct ClientBackupDTO: Codable, Sendable {
    let id: UUID
    let name: String
    let handle: String
    let platformRaw: String
    let email: String
    let phone: String
    let totalSpentEUR: Double
    let orderCount: Int
    let notes: String
}

struct WishlistBackupDTO: Codable, Sendable {
    let id: UUID
    let apiCardId: String?
    let name: String
    let setName: String
    let cardNumber: String?
    let imageURLString: String?
    let targetPriceEUR: Double
    let currentMarketPriceEUR: Double
    let sourceURL: String?
    let priority: Int
    let notes: String
}

struct OpeningBackupDTO: Codable, Sendable {
    let id: UUID
    let date: Date
    let productName: String
    let setName: String
    let sealedCostEUR: Double
    let packsOpened: Int
    let hitsSummary: String
    let hitsTotalValueEUR: Double
    let notes: String
}

struct BinderBackupDTO: Codable, Sendable {
    let id: UUID
    let name: String
    let setId: String?
    let setName: String?
    let totalCardsInSet: Int
    let isMasterSet: Bool
    let notes: String
}
