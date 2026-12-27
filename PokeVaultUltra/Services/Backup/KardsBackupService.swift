import Foundation
import SwiftData

/// Portable `.kards` backup: line 1 is the JSON metadata (stock, sales, photo gallery index),
/// every following line is `filename<TAB>base64` for one photo. Photos are streamed so a large
/// library never has to fit in memory.
enum KardsBackupService {
    static let formatVersion = 2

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
        /// Raw content of the photo gallery index file, when there is one.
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

    struct RestoreResult {
        let itemsAdded: Int
        let itemsSkipped: Int
        let salesAdded: Int
        let photosAdded: Int
    }

    enum BackupError: LocalizedError {
        case unreadable
        case unsupportedVersion(Int)

        var errorDescription: String? {
            switch self {
            case .unreadable: return "Ce fichier n'est pas une sauvegarde KARDS lisible."
            case .unsupportedVersion(let version): return "Sauvegarde au format \(version), plus récent que cette version de KARDS."
            }
        }
    }

    private static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
    }
    private static var photosDirectory: URL { documents.appendingPathComponent("PokeVaultLocalPhotos", isDirectory: true) }
    private static var galleryIndexURL: URL { documents.appendingPathComponent("pokevault_photo_gallery.json") }

    // MARK: - Export

    @MainActor
    static func export(items: [StockItem], sales: [SaleRecord]) async throws -> ExportResult {
        let itemRecords = items.map { itemRecord(from: $0) }
        let saleRecords = sales.map { saleRecord(from: $0) }
        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let suiteData = KardsSuiteStore.shared.exportRawData()
        return try await Task.detached(priority: .userInitiated) {
            try write(items: itemRecords, sales: saleRecords, appVersion: appVersion, suiteData: suiteData)
        }.value
    }

    private static func write(items: [ItemRecord], sales: [SaleRecordDTO], appVersion: String, suiteData: Data?) throws -> ExportResult {
        let fm = FileManager.default
        let photoNames = ((try? fm.contentsOfDirectory(atPath: photosDirectory.path)) ?? [])
            .filter { !$0.hasPrefix(".") }
            .sorted()
        let header = Header(
            app: "KARDS",
            formatVersion: formatVersion,
            appVersion: appVersion,
            exportedAt: Date(),
            items: items,
            sales: sales,
            galleryIndex: try? Data(contentsOf: galleryIndexURL),
            suiteData: suiteData,
            photoCount: photoNames.count
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let stamp = Date().formatted(.iso8601.year().month().day().dateSeparator(.dash))
        let url = fm.temporaryDirectory.appendingPathComponent("KARDS_\(stamp).kards")
        fm.createFile(atPath: url.path, contents: nil)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.write(contentsOf: try encoder.encode(header))
        try handle.write(contentsOf: Data("\n".utf8))

        var written = 0
        for name in photoNames {
            guard let data = try? Data(contentsOf: photosDirectory.appendingPathComponent(name)) else { continue }
            try handle.write(contentsOf: Data("\(name)\t\(data.base64EncodedString())\n".utf8))
            written += 1
        }
        try handle.synchronize()
        let attributes = try? fm.attributesOfItem(atPath: url.path)
        let bytes = (attributes?[.size] as? NSNumber)?.intValue ?? 0
        return ExportResult(url: url, itemCount: items.count, saleCount: sales.count, photoCount: written, bytes: bytes)
    }

    // MARK: - Restore (merge: nothing already on the device is modified or deleted)

    @MainActor
    static func restore(from url: URL, context: ModelContext) async throws -> RestoreResult {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let (header, photosAdded) = try await Task.detached(priority: .userInitiated) {
            try await readBackup(from: url)
        }.value

        let fm = FileManager.default
        let existingItemIds = Set((try context.fetch(FetchDescriptor<StockItem>())).map(\.id))
        let existingSaleIds = Set((try context.fetch(FetchDescriptor<SaleRecord>())).map(\.id))
        var itemsAdded = 0, itemsSkipped = 0, salesAdded = 0
        for record in header.items {
            if existingItemIds.contains(record.id) {
                itemsSkipped += 1
            } else {
                context.insert(item(from: record))
                itemsAdded += 1
            }
        }
        for record in header.sales where !existingSaleIds.contains(record.id) {
            context.insert(sale(from: record))
            salesAdded += 1
        }
        try context.save()

        if let index = header.galleryIndex, !fm.fileExists(atPath: galleryIndexURL.path) {
            try? index.write(to: galleryIndexURL, options: .atomic)
            VaultPhotoGalleryStore.shared.load()
        }
        if let suite = header.suiteData {
            _ = KardsSuiteStore.shared.importRawData(suite)
        }
        return RestoreResult(itemsAdded: itemsAdded, itemsSkipped: itemsSkipped, salesAdded: salesAdded, photosAdded: photosAdded)
    }

    /// Decodes the header and writes the missing photos off the main actor.
    private static func readBackup(from url: URL) async throws -> (Header, Int) {
        let fm = FileManager.default
        try? fm.createDirectory(at: photosDirectory, withIntermediateDirectories: true)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        var header: Header?
        var photosAdded = 0
        for try await line in url.lines {
            if header == nil {
                guard let decoded = try? decoder.decode(Header.self, from: Data(line.utf8)), decoded.app == "KARDS" else {
                    throw BackupError.unreadable
                }
                guard decoded.formatVersion <= formatVersion else {
                    throw BackupError.unsupportedVersion(decoded.formatVersion)
                }
                header = decoded
                continue
            }
            guard let tab = line.firstIndex(of: "\t") else { continue }
            let name = String(line[..<tab])
            // A photo name is a plain file name: refuse anything that could leave the photo folder.
            guard !name.isEmpty, !name.contains("/"), !name.contains("..") else { continue }
            let target = photosDirectory.appendingPathComponent(name)
            guard !fm.fileExists(atPath: target.path),
                  let data = Data(base64Encoded: String(line[line.index(after: tab)...])) else { continue }
            try data.write(to: target, options: .atomic)
            photosAdded += 1
        }
        guard let header else { throw BackupError.unreadable }
        return (header, photosAdded)
    }

    // MARK: - Mapping

    private static func itemRecord(from item: StockItem) -> ItemRecord {
        ItemRecord(
            id: item.id, pokepokaRemoteId: item.pokepokaRemoteId, stockBucketRaw: item.stockBucketRaw,
            itemTypeRaw: item.itemTypeRaw, apiCardId: item.apiCardId, eanCode: item.eanCode, name: item.name,
            setId: item.setId, setName: item.setName, cardNumber: item.cardNumber, rarity: item.rarity,
            imageURLString: item.imageURLString, localImageFilename: item.localImageFilename,
            languageRaw: item.languageRaw, conditionRaw: item.conditionRaw, variantRaw: item.variantRaw,
            sealedCategoryRaw: item.sealedCategoryRaw, gradingCompanyRaw: item.gradingCompanyRaw,
            gradeValue: item.gradeValue, certNumber: item.certNumber, storageLocation: item.storageLocation,
            quantity: item.quantity, purchasePriceUnit: item.purchasePriceUnit, purchaseDate: item.purchaseDate,
            purchaseSource: item.purchaseSource, targetSalePriceUnit: item.targetSalePriceUnit,
            marketQuoteUnit: item.marketQuoteUnit, isManualPriceOverride: item.isManualPriceOverride,
            discountPercent: item.discountPercent, lastQuoteUpdate: item.lastQuoteUpdate,
            isListedInShop: item.isListedInShop, isListedOnVinted: item.isListedOnVinted,
            vintedListingURL: item.vintedListingURL, isListedOnCardmarket: item.isListedOnCardmarket,
            cardmarketURL: item.cardmarketURL, isListedOnLeboncoin: item.isListedOnLeboncoin,
            leboncoinURL: item.leboncoinURL, isPersonal: item.isPersonal, tagsRaw: item.tagsRaw,
            notes: item.notes, createdAt: item.createdAt, updatedAt: item.updatedAt
        )
    }

    private static func item(from r: ItemRecord) -> StockItem {
        let item = StockItem(id: r.id, name: r.name)
        item.pokepokaRemoteId = r.pokepokaRemoteId
        item.stockBucketRaw = r.stockBucketRaw
        item.itemTypeRaw = r.itemTypeRaw
        item.apiCardId = r.apiCardId
        item.eanCode = r.eanCode
        item.setId = r.setId
        item.setName = r.setName
        item.cardNumber = r.cardNumber
        item.rarity = r.rarity
        item.imageURLString = r.imageURLString
        item.localImageFilename = r.localImageFilename
        item.languageRaw = r.languageRaw
        item.conditionRaw = r.conditionRaw
        item.variantRaw = r.variantRaw
        item.sealedCategoryRaw = r.sealedCategoryRaw
        item.gradingCompanyRaw = r.gradingCompanyRaw
        item.gradeValue = r.gradeValue
        item.certNumber = r.certNumber
        item.storageLocation = r.storageLocation
        item.quantity = r.quantity
        item.purchasePriceUnit = r.purchasePriceUnit
        item.purchaseDate = r.purchaseDate
        item.purchaseSource = r.purchaseSource
        item.targetSalePriceUnit = r.targetSalePriceUnit
        item.marketQuoteUnit = r.marketQuoteUnit
        item.isManualPriceOverride = r.isManualPriceOverride
        item.discountPercent = r.discountPercent
        item.lastQuoteUpdate = r.lastQuoteUpdate
        item.isListedInShop = r.isListedInShop
        item.isListedOnVinted = r.isListedOnVinted
        item.vintedListingURL = r.vintedListingURL
        item.isListedOnCardmarket = r.isListedOnCardmarket
        item.cardmarketURL = r.cardmarketURL
        item.isListedOnLeboncoin = r.isListedOnLeboncoin
        item.leboncoinURL = r.leboncoinURL
        item.isPersonal = r.isPersonal
        item.tagsRaw = r.tagsRaw
        item.notes = r.notes
        item.createdAt = r.createdAt
        item.updatedAt = r.updatedAt
        return item
    }

    private static func saleRecord(from sale: SaleRecord) -> SaleRecordDTO {
        SaleRecordDTO(
            id: sale.id, receiptNumber: sale.receiptNumber, date: sale.date, itemId: sale.itemId,
            itemName: sale.itemName, setName: sale.setName, quantitySold: sale.quantitySold,
            grossAmountEUR: sale.grossAmountEUR, platformFeesEUR: sale.platformFeesEUR,
            shippingCostEUR: sale.shippingCostEUR, supplyCostEUR: sale.supplyCostEUR,
            unitPurchaseCostEUR: sale.unitPurchaseCostEUR, channelRaw: sale.channelRaw,
            buyerName: sale.buyerName, clientId: sale.clientId, parcelId: sale.parcelId,
            isPersonal: sale.isPersonal, notes: sale.notes
        )
    }

    private static func sale(from r: SaleRecordDTO) -> SaleRecord {
        let sale = SaleRecord(
            id: r.id, receiptNumber: r.receiptNumber, date: r.date, itemId: r.itemId, itemName: r.itemName,
            setName: r.setName, quantitySold: r.quantitySold, grossAmountEUR: r.grossAmountEUR,
            platformFeesEUR: r.platformFeesEUR, shippingCostEUR: r.shippingCostEUR, supplyCostEUR: r.supplyCostEUR,
            unitPurchaseCostEUR: r.unitPurchaseCostEUR, buyerName: r.buyerName, clientId: r.clientId,
            parcelId: r.parcelId, notes: r.notes
        )
        sale.channelRaw = r.channelRaw
        sale.isPersonal = r.isPersonal
        return sale
    }
}
