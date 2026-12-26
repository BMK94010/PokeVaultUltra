import Foundation
import SwiftData

enum BackupImportMode: String, CaseIterable, Identifiable {
    case merge = "Fusionner"
    case replace = "Remplacer tout"

    var id: String { rawValue }
}

struct FullBackupSnapshotDTO: Codable {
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

struct StockItemBackupDTO: Codable {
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

struct SaleBackupDTO: Codable {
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

struct PurchaseBackupDTO: Codable {
    let id: UUID
    let date: Date
    let title: String
    let supplier: String
    let totalAmountEUR: Double
    let itemCount: Int
    let paymentMethod: String
    let notes: String
}

struct ParcelBackupDTO: Codable {
    let id: UUID
    let trackingNumber: String
    let carrier: String
    let statusRaw: String
    let recipientName: String
    let saleSummary: String
    let createdAt: Date
    let notes: String
}

struct SupplyBackupDTO: Codable {
    let id: UUID
    let name: String
    let categoryRaw: String
    let quantity: Int
    let lowStockThreshold: Int
    let unitCostEUR: Double
    let supplier: String
}

struct ClientBackupDTO: Codable {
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

struct WishlistBackupDTO: Codable {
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

struct OpeningBackupDTO: Codable {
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

struct BinderBackupDTO: Codable {
    let id: UUID
    let name: String
    let setId: String?
    let setName: String?
    let totalCardsInSet: Int
    let isMasterSet: Bool
    let notes: String
}

@MainActor
enum JSONBackupManager {
    static func exportBackupData(context: ModelContext) throws -> Data {
        let items = try context.fetch(FetchDescriptor<StockItem>())
        let sales = try context.fetch(FetchDescriptor<SaleRecord>())
        let purchases = try context.fetch(FetchDescriptor<PurchaseRecord>())
        let parcels = try context.fetch(FetchDescriptor<Parcel>())
        let supplies = try context.fetch(FetchDescriptor<SupplyItem>())
        let clients = try context.fetch(FetchDescriptor<ClientContact>())
        let wishlist = try context.fetch(FetchDescriptor<WishlistItem>())
        let openings = try context.fetch(FetchDescriptor<OpeningSession>())
        let binders = try context.fetch(FetchDescriptor<Binder>())

        let snapshot = FullBackupSnapshotDTO(
            schemaVersion: 1,
            exportedAt: Date(),
            stockItems: items.map {
                StockItemBackupDTO(
                    id: $0.id, pokepokaRemoteId: $0.pokepokaRemoteId,
                    stockBucketRaw: $0.stockBucketRaw, itemTypeRaw: $0.itemTypeRaw,
                    apiCardId: $0.apiCardId, eanCode: $0.eanCode, name: $0.name,
                    setId: $0.setId, setName: $0.setName, cardNumber: $0.cardNumber,
                    rarity: $0.rarity, imageURLString: $0.imageURLString,
                    languageRaw: $0.languageRaw, conditionRaw: $0.conditionRaw,
                    variantRaw: $0.variantRaw, sealedCategoryRaw: $0.sealedCategoryRaw,
                    gradingCompanyRaw: $0.gradingCompanyRaw, gradeValue: $0.gradeValue,
                    certNumber: $0.certNumber, storageLocation: $0.storageLocation,
                    quantity: $0.quantity, purchasePriceUnit: $0.purchasePriceUnit,
                    purchaseDate: $0.purchaseDate, purchaseSource: $0.purchaseSource,
                    targetSalePriceUnit: $0.targetSalePriceUnit, marketQuoteUnit: $0.marketQuoteUnit,
                    isManualPriceOverride: $0.isManualPriceOverride, discountPercent: $0.discountPercent,
                    isListedInShop: $0.isListedInShop, isListedOnVinted: $0.isListedOnVinted,
                    vintedListingURL: $0.vintedListingURL, isListedOnCardmarket: $0.isListedOnCardmarket,
                    cardmarketURL: $0.cardmarketURL, isListedOnLeboncoin: $0.isListedOnLeboncoin,
                    leboncoinURL: $0.leboncoinURL, notes: $0.notes
                )
            },
            sales: sales.map {
                SaleBackupDTO(
                    id: $0.id, receiptNumber: $0.receiptNumber, date: $0.date,
                    itemId: $0.itemId, itemName: $0.itemName, setName: $0.setName,
                    quantitySold: $0.quantitySold, grossAmountEUR: $0.grossAmountEUR,
                    platformFeesEUR: $0.platformFeesEUR, shippingCostEUR: $0.shippingCostEUR,
                    supplyCostEUR: $0.supplyCostEUR, unitPurchaseCostEUR: $0.unitPurchaseCostEUR,
                    channelRaw: $0.channelRaw, buyerName: $0.buyerName, notes: $0.notes
                )
            },
            purchases: purchases.map {
                PurchaseBackupDTO(
                    id: $0.id, date: $0.date, title: $0.title, supplier: $0.supplier,
                    totalAmountEUR: $0.totalAmountEUR, itemCount: $0.itemCount,
                    paymentMethod: $0.paymentMethod, notes: $0.notes
                )
            },
            parcels: parcels.map {
                ParcelBackupDTO(
                    id: $0.id, trackingNumber: $0.trackingNumber, carrier: $0.carrier,
                    statusRaw: $0.statusRaw, recipientName: $0.recipientName,
                    saleSummary: $0.saleSummary, createdAt: $0.createdAt, notes: $0.notes
                )
            },
            supplies: supplies.map {
                SupplyBackupDTO(
                    id: $0.id, name: $0.name, categoryRaw: $0.categoryRaw,
                    quantity: $0.quantity, lowStockThreshold: $0.lowStockThreshold,
                    unitCostEUR: $0.unitCostEUR, supplier: $0.supplier
                )
            },
            clients: clients.map {
                ClientBackupDTO(
                    id: $0.id, name: $0.name, handle: $0.handle, platformRaw: $0.platformRaw,
                    email: $0.email, phone: $0.phone, totalSpentEUR: $0.totalSpentEUR,
                    orderCount: $0.orderCount, notes: $0.notes
                )
            },
            wishlist: wishlist.map {
                WishlistBackupDTO(
                    id: $0.id, apiCardId: $0.apiCardId, name: $0.name, setName: $0.setName,
                    cardNumber: $0.cardNumber, imageURLString: $0.imageURLString,
                    targetPriceEUR: $0.targetPriceEUR, currentMarketPriceEUR: $0.currentMarketPriceEUR,
                    sourceURL: $0.sourceURL, priority: $0.priority, notes: $0.notes
                )
            },
            openings: openings.map {
                OpeningBackupDTO(
                    id: $0.id, date: $0.date, productName: $0.productName, setName: $0.setName,
                    sealedCostEUR: $0.sealedCostEUR, packsOpened: $0.packsOpened,
                    hitsSummary: $0.hitsSummary, hitsTotalValueEUR: $0.hitsTotalValueEUR,
                    notes: $0.notes
                )
            },
            binders: binders.map {
                BinderBackupDTO(
                    id: $0.id, name: $0.name, setId: $0.setId, setName: $0.setName,
                    totalCardsInSet: $0.totalCardsInSet, isMasterSet: $0.isMasterSet, notes: $0.notes
                )
            }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(snapshot)
    }

    /// Merge never deletes and skips every record whose id already exists.
    /// Replace is refused for an empty file and writes a safety backup before deleting anything.
    @discardableResult
    static func importBackupData(_ data: Data, mode: BackupImportMode, context: ModelContext,
                                 safetyDirectory: URL? = KardsSafetyBackup.defaultDirectory) throws -> BackupImportResult {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let snapshot = try decoder.decode(FullBackupSnapshotDTO.self, from: data)

        var safetyURL: URL?
        if mode == .replace {
            guard !snapshot.stockItems.isEmpty else { throw KardsSafetyBackupError.emptySource }
            safetyURL = try KardsSafetyBackup.snapshotBeforeReplace(context: context, reason: "restauration",
                                                                    directory: safetyDirectory)
            try context.delete(model: StockItem.self)
            try context.delete(model: SaleRecord.self)
            try context.delete(model: PurchaseRecord.self)
            try context.delete(model: Parcel.self)
            try context.delete(model: SupplyItem.self)
            try context.delete(model: ClientContact.self)
            try context.delete(model: WishlistItem.self)
            try context.delete(model: OpeningSession.self)
            try context.delete(model: Binder.self)
        }

        let merging = mode == .merge
        let existingIds = Set(try context.fetch(FetchDescriptor<StockItem>()).map(\.id))
        let saleIds = merging ? Set(try context.fetch(FetchDescriptor<SaleRecord>()).map(\.id)) : []
        let purchaseIds = merging ? Set(try context.fetch(FetchDescriptor<PurchaseRecord>()).map(\.id)) : []
        let parcelIds = merging ? Set(try context.fetch(FetchDescriptor<Parcel>()).map(\.id)) : []
        let supplyIds = merging ? Set(try context.fetch(FetchDescriptor<SupplyItem>()).map(\.id)) : []
        let clientIds = merging ? Set(try context.fetch(FetchDescriptor<ClientContact>()).map(\.id)) : []
        let wishlistIds = merging ? Set(try context.fetch(FetchDescriptor<WishlistItem>()).map(\.id)) : []
        let openingIds = merging ? Set(try context.fetch(FetchDescriptor<OpeningSession>()).map(\.id)) : []
        let binderIds = merging ? Set(try context.fetch(FetchDescriptor<Binder>()).map(\.id)) : []
        var importedCount = 0

        for dto in snapshot.stockItems where mode == .replace || !existingIds.contains(dto.id) {
            let item = StockItem(
                id: dto.id,
                pokepokaRemoteId: dto.pokepokaRemoteId,
                stockBucket: StockBucket(rawValue: dto.stockBucketRaw) ?? .binderFR,
                itemType: ItemType(rawValue: dto.itemTypeRaw) ?? .singleCard,
                apiCardId: dto.apiCardId,
                eanCode: dto.eanCode,
                name: dto.name,
                setId: dto.setId,
                setName: dto.setName,
                cardNumber: dto.cardNumber,
                rarity: dto.rarity,
                imageURLString: dto.imageURLString,
                language: CardLanguage(rawValue: dto.languageRaw) ?? .fr,
                condition: CardCondition(rawValue: dto.conditionRaw) ?? .nearMint,
                variant: CardVariant(rawValue: dto.variantRaw) ?? .normal,
                sealedCategory: dto.sealedCategoryRaw.flatMap(SealedCategory.init(rawValue:)),
                gradingCompany: dto.gradingCompanyRaw.flatMap(GradingCompany.init(rawValue:)),
                gradeValue: dto.gradeValue,
                certNumber: dto.certNumber,
                storageLocation: dto.storageLocation,
                quantity: dto.quantity,
                purchasePriceUnit: dto.purchasePriceUnit,
                purchaseDate: dto.purchaseDate,
                purchaseSource: dto.purchaseSource,
                targetSalePriceUnit: dto.targetSalePriceUnit,
                marketQuoteUnit: dto.marketQuoteUnit,
                isManualPriceOverride: dto.isManualPriceOverride,
                discountPercent: dto.discountPercent,
                notes: dto.notes
            )
            item.isListedInShop = dto.isListedInShop
            item.isListedOnVinted = dto.isListedOnVinted
            item.vintedListingURL = dto.vintedListingURL
            item.isListedOnCardmarket = dto.isListedOnCardmarket
            item.cardmarketURL = dto.cardmarketURL
            item.isListedOnLeboncoin = dto.isListedOnLeboncoin
            item.leboncoinURL = dto.leboncoinURL
            context.insert(item)
            importedCount += 1
        }

        for dto in snapshot.sales where !saleIds.contains(dto.id) {
            context.insert(SaleRecord(
                id: dto.id, receiptNumber: dto.receiptNumber, date: dto.date,
                itemId: dto.itemId, itemName: dto.itemName, setName: dto.setName,
                quantitySold: dto.quantitySold, grossAmountEUR: dto.grossAmountEUR,
                platformFeesEUR: dto.platformFeesEUR, shippingCostEUR: dto.shippingCostEUR,
                supplyCostEUR: dto.supplyCostEUR, unitPurchaseCostEUR: dto.unitPurchaseCostEUR,
                channel: SaleChannel(rawValue: dto.channelRaw) ?? .vinted,
                buyerName: dto.buyerName, notes: dto.notes
            ))
            importedCount += 1
        }

        for dto in snapshot.purchases where !purchaseIds.contains(dto.id) {
            context.insert(PurchaseRecord(
                id: dto.id, date: dto.date, title: dto.title, supplier: dto.supplier,
                totalAmountEUR: dto.totalAmountEUR, itemCount: dto.itemCount,
                paymentMethod: dto.paymentMethod, notes: dto.notes
            ))
            importedCount += 1
        }

        for dto in snapshot.parcels where !parcelIds.contains(dto.id) {
            context.insert(Parcel(
                id: dto.id, trackingNumber: dto.trackingNumber, carrier: dto.carrier,
                status: ParcelStatus(rawValue: dto.statusRaw) ?? .toPrepare,
                recipientName: dto.recipientName, saleSummary: dto.saleSummary, notes: dto.notes
            ))
            importedCount += 1
        }

        for dto in snapshot.supplies where !supplyIds.contains(dto.id) {
            context.insert(SupplyItem(
                id: dto.id, name: dto.name,
                category: SupplyCategory(rawValue: dto.categoryRaw) ?? .autre,
                quantity: dto.quantity, lowStockThreshold: dto.lowStockThreshold,
                unitCostEUR: dto.unitCostEUR, supplier: dto.supplier
            ))
            importedCount += 1
        }

        for dto in snapshot.clients where !clientIds.contains(dto.id) {
            context.insert(ClientContact(
                id: dto.id, name: dto.name, handle: dto.handle,
                platform: SaleChannel(rawValue: dto.platformRaw) ?? .vinted,
                email: dto.email, phone: dto.phone,
                totalSpentEUR: dto.totalSpentEUR, orderCount: dto.orderCount, notes: dto.notes
            ))
            importedCount += 1
        }

        for dto in snapshot.wishlist where !wishlistIds.contains(dto.id) {
            context.insert(WishlistItem(
                id: dto.id, apiCardId: dto.apiCardId, name: dto.name, setName: dto.setName,
                cardNumber: dto.cardNumber, imageURLString: dto.imageURLString,
                targetPriceEUR: dto.targetPriceEUR, currentMarketPriceEUR: dto.currentMarketPriceEUR,
                sourceURL: dto.sourceURL, priority: dto.priority, notes: dto.notes
            ))
            importedCount += 1
        }

        for dto in snapshot.openings where !openingIds.contains(dto.id) {
            context.insert(OpeningSession(
                id: dto.id, date: dto.date, productName: dto.productName, setName: dto.setName,
                sealedCostEUR: dto.sealedCostEUR, packsOpened: dto.packsOpened,
                hitsSummary: dto.hitsSummary, hitsTotalValueEUR: dto.hitsTotalValueEUR,
                notes: dto.notes
            ))
            importedCount += 1
        }

        for dto in snapshot.binders where !binderIds.contains(dto.id) {
            context.insert(Binder(
                id: dto.id, name: dto.name, setId: dto.setId, setName: dto.setName,
                totalCardsInSet: dto.totalCardsInSet, isMasterSet: dto.isMasterSet, notes: dto.notes
            ))
            importedCount += 1
        }

        try context.save()
        return BackupImportResult(importedCount: importedCount, safetyBackupURL: safetyURL)
    }
}
