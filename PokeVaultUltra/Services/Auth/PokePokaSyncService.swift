import Foundation
import SwiftData

enum PokePokaImportMode: String, CaseIterable, Identifiable {
    case merge = "Fusionner"
    case replace = "Remplacer tout"

    var id: String { rawValue }
}

@MainActor
final class PokePokaSyncService {
    static let extractionScript: String = """
    (function() {
        try {
            const payload = { stockItems: [], sales: [], purchases: [], parcels: [], supplies: [], clients: [] };
            const rawKeys = Object.keys(localStorage || {});
            for (const key of rawKeys) {
                const lower = key.toLowerCase();
                if (lower.includes('stock') || lower.includes('inventory') || lower.includes('cards')) {
                    try {
                        const parsed = JSON.parse(localStorage.getItem(key));
                        if (Array.isArray(parsed)) {
                            for (const row of parsed) {
                                if (row && row.name) {
                                    payload.stockItems.push({
                                        remoteId: String(row.id || ''),
                                        name: String(row.name),
                                        setName: String(row.set || row.setName || ''),
                                        cardNumber: row.number || row.cardNumber || null,
                                        rarity: row.rarity || null,
                                        stockBucket: row.bucket || 'binderFR',
                                        itemType: row.type || 'singleCard',
                                        language: row.language || 'fr',
                                        condition: row.condition || 'nearMint',
                                        variant: row.variant || 'normal',
                                        storageLocation: row.location || row.emplacement || '',
                                        quantity: Number(row.quantity || 1),
                                        purchasePriceUnit: Number(row.purchasePrice || row.pru || 0),
                                        targetSalePriceUnit: Number(row.salePrice || row.price || 0),
                                        marketQuoteUnit: Number(row.marketPrice || row.cote || 0),
                                        imageURLString: row.image || row.imageUrl || null,
                                        notes: row.notes || ''
                                    });
                                }
                            }
                        }
                    } catch (_) {}
                }
            }
            return JSON.stringify(payload);
        } catch (e) {
            return JSON.stringify({ error: String(e) });
        }
    })();
    """

    func parsePayload(from data: Data) throws -> PokePokaSyncPayloadDTO {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(PokePokaSyncPayloadDTO.self, from: data)
    }

    func applyPayload(
        _ payload: PokePokaSyncPayloadDTO,
        mode: PokePokaImportMode,
        context: ModelContext,
        safetyDirectory: URL? = KardsSafetyBackup.defaultDirectory
    ) throws -> BackupImportResult {
        var safetyURL: URL?
        if mode == .replace {
            guard !payload.stockItems.isEmpty else { throw KardsSafetyBackupError.emptySource }
            safetyURL = try KardsSafetyBackup.snapshotBeforeReplace(context: context, reason: "pokepoka",
                                                                    directory: safetyDirectory)
            try context.delete(model: StockItem.self)
            try context.delete(model: SaleRecord.self)
            try context.delete(model: PurchaseRecord.self)
            try context.delete(model: Parcel.self)
            try context.delete(model: SupplyItem.self)
            try context.delete(model: ClientContact.self)
        }

        let existingRemoteIds = Set(try context.fetch(FetchDescriptor<StockItem>()).compactMap(\.pokepokaRemoteId))
        let merging = mode == .merge
        let existingReceipts = merging ? Set(try context.fetch(FetchDescriptor<SaleRecord>()).map(\.receiptNumber)) : []
        let existingTrackings = merging ? Set(try context.fetch(FetchDescriptor<Parcel>()).map(\.trackingNumber)) : []

        var imported = 0

        for dto in payload.stockItems {
            if mode == .merge, let rid = dto.remoteId, !rid.isEmpty, existingRemoteIds.contains(rid) {
                continue
            }
            let item = StockItem(
                pokepokaRemoteId: dto.remoteId,
                stockBucket: StockBucket(rawValue: dto.stockBucket ?? "") ?? .binderFR,
                itemType: ItemType(rawValue: dto.itemType ?? "") ?? .singleCard,
                name: dto.name,
                setName: dto.setName,
                cardNumber: dto.cardNumber,
                rarity: dto.rarity,
                imageURLString: dto.imageURLString,
                language: CardLanguage(rawValue: dto.language ?? "") ?? .fr,
                condition: CardCondition(rawValue: dto.condition ?? "") ?? .nearMint,
                variant: CardVariant(rawValue: dto.variant ?? "") ?? .normal,
                storageLocation: dto.storageLocation ?? "",
                quantity: max(0, dto.quantity),
                purchasePriceUnit: dto.purchasePriceUnit,
                targetSalePriceUnit: dto.targetSalePriceUnit,
                marketQuoteUnit: dto.marketQuoteUnit,
                notes: dto.notes ?? ""
            )
            context.insert(item)
            imported += 1
        }

        for sale in payload.sales {
            if let receipt = sale.receiptNumber, existingReceipts.contains(receipt) { continue }
            context.insert(SaleRecord(
                receiptNumber: sale.receiptNumber ?? "PKP-\(Int.random(in: 1000...9999))",
                date: sale.date ?? Date(),
                itemName: sale.itemName,
                setName: sale.setName ?? "",
                quantitySold: max(1, sale.quantitySold),
                grossAmountEUR: sale.grossAmountEUR,
                platformFeesEUR: sale.platformFeesEUR ?? 0,
                shippingCostEUR: sale.shippingCostEUR ?? 0,
                unitPurchaseCostEUR: sale.unitPurchaseCostEUR ?? 0,
                channel: SaleChannel(rawValue: sale.channel ?? "") ?? .vinted,
                buyerName: sale.buyerName ?? ""
            ))
            imported += 1
        }

        for purchase in payload.purchases {
            context.insert(PurchaseRecord(
                date: purchase.date ?? Date(),
                title: purchase.title,
                supplier: purchase.supplier ?? "",
                totalAmountEUR: purchase.totalAmountEUR,
                itemCount: purchase.itemCount ?? 1
            ))
            imported += 1
        }

        for parcel in payload.parcels {
            if !parcel.trackingNumber.isEmpty, existingTrackings.contains(parcel.trackingNumber) { continue }
            context.insert(Parcel(
                trackingNumber: parcel.trackingNumber,
                carrier: parcel.carrier ?? "Mondial Relay",
                status: ParcelStatus(rawValue: parcel.status ?? "") ?? .toPrepare,
                recipientName: parcel.recipientName ?? "",
                saleSummary: parcel.saleSummary ?? ""
            ))
            imported += 1
        }

        for supply in payload.supplies {
            context.insert(SupplyItem(
                name: supply.name,
                category: SupplyCategory(rawValue: supply.category ?? "") ?? .autre,
                quantity: supply.quantity,
                lowStockThreshold: supply.lowStockThreshold ?? 20,
                unitCostEUR: supply.unitCostEUR ?? 0.05
            ))
            imported += 1
        }

        for client in payload.clients {
            context.insert(ClientContact(
                name: client.name,
                handle: client.handle ?? "",
                platform: SaleChannel(rawValue: client.platform ?? "") ?? .vinted,
                email: client.email ?? "",
                totalSpentEUR: client.totalSpentEUR ?? 0,
                orderCount: client.orderCount ?? 0
            ))
            imported += 1
        }

        try context.save()
        return BackupImportResult(importedCount: imported, safetyBackupURL: safetyURL)
    }
}
