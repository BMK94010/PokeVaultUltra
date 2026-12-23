import Foundation
import SwiftData

extension KardsBackupService {
    struct ItemRecord: Codable, Sendable {
        var id: UUID
        var pokepokaRemoteId: String?
        var stockBucketRaw: String
        var itemTypeRaw: String
        var apiCardId: String?
        var eanCode: String?
        var name: String
        var setId: String?
        var setName: String
        var cardNumber: String?
        var rarity: String?
        var imageURLString: String?
        var localImageFilename: String?
        var languageRaw: String
        var conditionRaw: String
        var variantRaw: String
        var sealedCategoryRaw: String?
        var gradingCompanyRaw: String?
        var gradeValue: String?
        var certNumber: String?
        var storageLocation: String
        var quantity: Int
        var purchasePriceUnit: Double
        var purchaseDate: Date
        var purchaseSource: String
        var targetSalePriceUnit: Double
        var marketQuoteUnit: Double
        var isManualPriceOverride: Bool
        var discountPercent: Double
        var lastQuoteUpdate: Date?
        var isListedInShop: Bool
        var isListedOnVinted: Bool
        var vintedListingURL: String?
        var isListedOnCardmarket: Bool
        var cardmarketURL: String?
        var isListedOnLeboncoin: Bool
        var leboncoinURL: String?
        var isPersonal: Bool
        var tagsRaw: String
        var notes: String
        var createdAt: Date
        var updatedAt: Date
    }

    struct SaleRecordDTO: Codable, Sendable {
        var id: UUID
        var receiptNumber: String
        var date: Date
        var itemId: UUID?
        var itemName: String
        var setName: String
        var quantitySold: Int
        var grossAmountEUR: Double
        var platformFeesEUR: Double
        var shippingCostEUR: Double
        var supplyCostEUR: Double
        var unitPurchaseCostEUR: Double
        var channelRaw: String
        var buyerName: String
        var clientId: UUID?
        var parcelId: UUID?
        var isPersonal: Bool
        var notes: String
    }

    struct Header: Codable, Sendable {
        var app: String
        var formatVersion: Int
        var appVersion: String
        var exportedAt: Date
        var items: [ItemRecord]
        var sales: [SaleRecordDTO]
        var galleryIndex: Data?
        var suiteData: Data?
        var photoCount: Int
    }

    struct ExportResult: Sendable {
        let url: URL
        let itemCount: Int
        let saleCount: Int
        let photoCount: Int
        let bytes: Int
    }

    struct RestoreResult: Sendable {
        let itemsAdded: Int
        let itemsSkipped: Int
        let salesAdded: Int
        let photosAdded: Int
    }

    enum BackupError: LocalizedError, Sendable {
        case unreadable
        case unsupportedVersion(Int)

        var errorDescription: String? {
            switch self {
            case .unreadable: return "Ce fichier n'est pas une sauvegarde KARDS lisible."
            case .unsupportedVersion(let version): return "Sauvegarde au format \(version), plus récent que cette version de KARDS."
            }
        }
    }
}
