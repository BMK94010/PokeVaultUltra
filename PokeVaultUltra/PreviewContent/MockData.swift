import Foundation
import SwiftData

@MainActor
enum MockData {
    static func seedDemoData(into context: ModelContext) {
        let now = Date()
        let cal = Calendar.current

        let demoItems: [StockItem] = [
            StockItem(
                stockBucket: .binderFR, itemType: .singleCard, apiCardId: "sv03.5-199",
                name: "Dracaufeu ex", setId: "sv03.5", setName: "Écarlate et Violet - 151",
                cardNumber: "199/165", rarity: "Spéciale Art Rare",
                imageURLString: "https://assets.tcgdex.net/fr/sv/sv03.5/199/high.webp",
                language: .fr, condition: .nearMint, variant: .sar, storageLocation: "B1-A01",
                quantity: 1, purchasePriceUnit: 115, purchaseDate: cal.date(byAdding: .day, value: -45, to: now) ?? now,
                purchaseSource: "Ouverture ETB", targetSalePriceUnit: 185, marketQuoteUnit: 179
            ),
            StockItem(
                stockBucket: .binderFR, itemType: .singleCard, apiCardId: "sv03.5-173",
                name: "Pikachu", setId: "sv03.5", setName: "Écarlate et Violet - 151",
                cardNumber: "173/165", rarity: "Illustration Rare",
                imageURLString: "https://assets.tcgdex.net/fr/sv/sv03.5/173/high.webp",
                language: .fr, condition: .nearMint, variant: .ar, storageLocation: "B1-T12",
                quantity: 2, purchasePriceUnit: 16, purchaseDate: cal.date(byAdding: .day, value: -18, to: now) ?? now,
                purchaseSource: "Brocante", targetSalePriceUnit: 29, marketQuoteUnit: 27.5
            ),
            StockItem(
                stockBucket: .sealedFR, itemType: .sealedProduct, eanCode: "0820650559990",
                name: "ETB Évolutions Prismatiques (FR)", setId: "sv08.5", setName: "Évolutions Prismatiques",
                language: .fr, condition: .mint, sealedCategory: .etb, storageLocation: "SC-01",
                quantity: 3, purchasePriceUnit: 54.99, purchaseDate: cal.date(byAdding: .day, value: -25, to: now) ?? now,
                purchaseSource: "Magasin", targetSalePriceUnit: 119, marketQuoteUnit: 115
            ),
            StockItem(
                stockBucket: .graded, itemType: .gradedCard,
                name: "Noctali VMAX Alt Art", setId: "swsh7", setName: "Évolution Céleste",
                cardNumber: "215/203", rarity: "Secrète",
                language: .fr, condition: .mint, variant: .sar,
                gradingCompany: .psa, gradeValue: "10", certNumber: "89451203",
                storageLocation: "COFFRE-01", quantity: 1, purchasePriceUnit: 680,
                purchaseDate: cal.date(byAdding: .day, value: -90, to: now) ?? now,
                purchaseSource: "Collection", targetSalePriceUnit: 1250, marketQuoteUnit: 1190
            ),
            StockItem(
                stockBucket: .binderJP, itemType: .singleCard,
                name: "Mew ex SAR (JP)", setId: "sv2a", setName: "151 Japonais",
                cardNumber: "205/165", rarity: "SAR",
                language: .jp, condition: .nearMint, variant: .sar, storageLocation: "JP-04",
                quantity: 2, purchasePriceUnit: 22, purchaseDate: cal.date(byAdding: .day, value: -12, to: now) ?? now,
                purchaseSource: "Import JP", targetSalePriceUnit: 45, marketQuoteUnit: 42
            )
        ]

        demoItems[1].isListedOnVinted = true
        for item in demoItems { context.insert(item) }

        let binder = Binder(name: "Master Set 151 (FR)", setId: "sv03.5", setName: "Écarlate et Violet - 151", totalCardsInSet: 165, isMasterSet: true)
        binder.items = [demoItems[0], demoItems[1]]
        context.insert(binder)

        context.insert(SaleRecord(
            receiptNumber: "REC-2026-0001", date: cal.date(byAdding: .day, value: -3, to: now) ?? now,
            itemName: "Tortank ex 200/165", setName: "151", quantitySold: 1,
            grossAmountEUR: 64, platformFeesEUR: 0, shippingCostEUR: 0, supplyCostEUR: 0.40,
            unitPurchaseCostEUR: 38, channel: .vinted, buyerName: "poke_fan92"
        ))
        context.insert(Parcel(
            trackingNumber: "MR-884512093", carrier: "Mondial Relay", status: .toPrepare,
            recipientName: "poke_fan92", saleSummary: "Tortank ex 200/165 ×1"
        ))
        context.insert(SupplyItem(name: "Sleeves Ultra Pro", category: .sleeves, quantity: 140, lowStockThreshold: 30, unitCostEUR: 0.02))
        context.insert(SupplyItem(name: "Toploaders 35pt", category: .toploaders, quantity: 14, lowStockThreshold: 20, unitCostEUR: 0.14))
        context.insert(ClientContact(name: "Lucas M.", handle: "@poke_fan92", platform: .vinted, totalSpentEUR: 128, orderCount: 2))
        context.insert(WishlistItem(name: "Évoli SAR Évolutions Prismatiques", setName: "Évolutions Prismatiques", targetPriceEUR: 85, currentMarketPriceEUR: 82))

        // Historical portfolio snapshots for Swift Charts
        let points: [(Int, Double, Double)] = [
            (-28, 1420, 1050), (-21, 1510, 1080), (-14, 1620, 1120), (-7, 1740, 1150), (0, 1859, 1190)
        ]
        for (daysAgo, val, cost) in points {
            context.insert(PriceSnapshot(
                date: cal.date(byAdding: .day, value: daysAgo, to: now) ?? now,
                valueEUR: val, costBasisEUR: cost, isGlobalPortfolio: true
            ))
        }

        KardsPersistence.save(context)
    }
}
