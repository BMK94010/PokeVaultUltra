import Foundation
import SwiftData
import XCTest
@testable import PokeVaultUltra

@MainActor
final class CriticalFlowsIntegrationTests: XCTestCase {

    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema([
            StockItem.self,
            Binder.self,
            SaleRecord.self,
            PurchaseRecord.self,
            Parcel.self,
            SupplyItem.self,
            ClientContact.self,
            WishlistItem.self,
            OpeningSession.self,
            PriceSnapshot.self
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    func testAllTenSwiftDataModelsPersistAndFilterByWorkspaceScope() throws {
        let container = try makeInMemoryContainer()
        let ctx = container.mainContext

        let proItem = StockItem(name: "Dracaufeu ex", setName: "151", quantity: 2, purchasePriceUnit: 80, targetSalePriceUnit: 140)
        proItem.isPersonal = false
        let persoItem = StockItem(name: "Pikachu Illustrator Proxy", setName: "Promo", quantity: 1, purchasePriceUnit: 20, targetSalePriceUnit: 50)
        persoItem.isPersonal = true

        ctx.insert(proItem)
        ctx.insert(persoItem)
        ctx.insert(Binder(name: "Master Set 151", setName: "151"))
        ctx.insert(SaleRecord(itemName: "Dracaufeu ex", grossAmountEUR: 140, unitPurchaseCostEUR: 80))
        ctx.insert(PurchaseRecord(title: "Lot Brocante", totalAmountEUR: 100))
        ctx.insert(Parcel(trackingNumber: "MR123456", carrier: "Mondial Relay", recipientName: "Lucas"))
        ctx.insert(SupplyItem(name: "Toploaders", quantity: 100, unitCostEUR: 0.15))
        ctx.insert(ClientContact(name: "Lucas", handle: "@lucas"))
        ctx.insert(WishlistItem(name: "Noctali VMAX", setName: "EV7", targetPriceEUR: 450))
        ctx.insert(OpeningSession(productName: "ETB 151", setName: "151", sealedCostEUR: 55, packsOpened: 9))
        ctx.insert(PriceSnapshot(valueEUR: 145, costBasisEUR: 80, isGlobalPortfolio: false, item: proItem))
        try ctx.save()

        let fetchedItems = try ctx.fetch(FetchDescriptor<StockItem>())
        XCTAssertEqual(fetchedItems.count, 2)
        XCTAssertEqual(fetchedItems.filter { WorkspaceScope.pro.matches(isPersonal: $0.isPersonal) }.count, 1)
        XCTAssertEqual(fetchedItems.filter { WorkspaceScope.perso.matches(isPersonal: $0.isPersonal) }.count, 1)
        XCTAssertEqual(fetchedItems.filter { WorkspaceScope.all.matches(isPersonal: $0.isPersonal) }.count, 2)

        XCTAssertEqual(try ctx.fetch(FetchDescriptor<Binder>()).count, 1)
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<SaleRecord>()).count, 1)
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<PurchaseRecord>()).count, 1)
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<Parcel>()).count, 1)
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<SupplyItem>()).count, 1)
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<ClientContact>()).count, 1)
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<WishlistItem>()).count, 1)
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<OpeningSession>()).count, 1)
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<PriceSnapshot>()).count, 1)
    }

    func testScanToValidationQueueToSwiftDataStockAndUndo() async throws {
        let container = try makeInMemoryContainer()
        let ctx = container.mainContext
        let repo = SwiftDataKardsVaultRepository(modelContext: ctx, isPersonalProvider: { false })
        let bridge = NoOpBridgeClient()
        let store = ValidationQueueStore(vaultRepository: repo, bridgeManager: bridge, persistBuffer: false)

        let scanned = ScannedCardResult(
            jobId: "job-e2e-1",
            sessionCategory: .cardsFR,
            confidence: 0.97,
            autoAddEligible: true,
            receivedAt: Date(),
            externalId: "sv3pt5-199",
            name: "Dracaufeu ex",
            setName: "151",
            number: "199/165",
            rarity: "SIR",
            language: "FR",
            conditionEstimate: "NM",
            gradingEstimate: nil,
            priceEur: 145.0,
            priceTrend7d: "+3%",
            imageUrl: nil,
            localThumbnailPath: nil
        )

        store.enqueue(scanned)
        store.acceptCurrentCard()
        try await Task.sleep(for: .milliseconds(80))

        let afterAdd = try ctx.fetch(FetchDescriptor<StockItem>())
        XCTAssertEqual(afterAdd.count, 1)
        XCTAssertEqual(afterAdd.first?.name, "Dracaufeu ex")
        XCTAssertEqual(afterAdd.first?.language, .fr)
        XCTAssertFalse(afterAdd.first?.isPersonal ?? true)

        store.undoLastAction()
        try await Task.sleep(for: .milliseconds(80))

        let afterUndo = try ctx.fetch(FetchDescriptor<StockItem>())
        XCTAssertEqual(afterUndo.count, 0)
        XCTAssertEqual(store.currentCard?.jobId, "job-e2e-1")
    }

    func testSaleDecrementAndURSSAFCalculation() throws {
        let container = try makeInMemoryContainer()
        let ctx = container.mainContext

        let item = StockItem(name: "Mew ex", setName: "151", quantity: 3, purchasePriceUnit: 15, targetSalePriceUnit: 35)
        ctx.insert(item)

        let sale = SaleRecord(
            itemId: item.id,
            itemName: item.name,
            setName: item.setName,
            quantitySold: 1,
            grossAmountEUR: 35.0,
            platformFeesEUR: 0.0,
            shippingCostEUR: 0.0,
            supplyCostEUR: 0.5,
            unitPurchaseCostEUR: item.purchasePriceUnit,
            channel: .vinted
        )
        item.quantity -= sale.quantitySold
        ctx.insert(sale)
        try ctx.save()

        XCTAssertEqual(item.quantity, 2)
        XCTAssertEqual(sale.netProfitBeforeTaxEUR, 19.5, accuracy: 0.01)
        // URSSAF 12.3% on 35 EUR = 4.305 -> 19.5 - 4.305 = 15.195
        XCTAssertEqual(sale.netProfitAfterURSSAF(ratePercent: 12.3), 15.195, accuracy: 0.01)
    }

    func testBackupExportAndReplaceRestoreRoundTrip() throws {
        let sourceContainer = try makeInMemoryContainer()
        let sourceCtx = sourceContainer.mainContext
        sourceCtx.insert(StockItem(name: "Pikachu VMAX", setName: "Voltage Éclatant", quantity: 2, purchasePriceUnit: 12, targetSalePriceUnit: 25))
        sourceCtx.insert(SaleRecord(itemName: "Pikachu VMAX", grossAmountEUR: 25, unitPurchaseCostEUR: 12))
        sourceCtx.insert(Binder(name: "Classeur FR", setName: "EV"))
        try sourceCtx.save()

        let exportedData = try JSONBackupManager.exportBackupData(context: sourceCtx)
        XCTAssertGreaterThan(exportedData.count, 100)

        let targetContainer = try makeInMemoryContainer()
        let targetCtx = targetContainer.mainContext
        let importedCount = try JSONBackupManager.importBackupData(exportedData, mode: .replace, context: targetCtx)
        XCTAssertGreaterThanOrEqual(importedCount, 3)

        XCTAssertEqual(try targetCtx.fetch(FetchDescriptor<StockItem>()).first?.name, "Pikachu VMAX")
        XCTAssertEqual(try targetCtx.fetch(FetchDescriptor<SaleRecord>()).count, 1)
        XCTAssertEqual(try targetCtx.fetch(FetchDescriptor<Binder>()).count, 1)
    }

    func testAppContainerDeepLinksAndPDFImportRouting() {
        let app = AppContainer()
        let itemId = UUID()

        app.handleDeepLink(URL(string: "pokevault://scanner")!)
        XCTAssertEqual(app.selectedTab, .scanner)

        app.handleDeepLink(URL(string: "pokevault://vinted/\(itemId.uuidString)")!)
        XCTAssertEqual(app.selectedTab, .vinted)
        XCTAssertEqual(app.deepLinkedItemId, itemId)

        let secondId = UUID()
        app.handleDeepLink(URL(string: "pokevault://item/\(secondId.uuidString)")!)
        XCTAssertEqual(app.selectedTab, .stocks)
        XCTAssertEqual(app.deepLinkedItemId, secondId)

        let pdfURL = URL(fileURLWithPath: "/tmp/bordereau_vinted.pdf")
        app.handleDeepLink(pdfURL)
        XCTAssertEqual(app.incomingThermalPDFURL, pdfURL)
    }
}

private actor NoOpBridgeClient: DevinBridgeClientProtocol {
    func requeueJob(jobId: String, category: SessionCategory) async {}
}
