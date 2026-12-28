import XCTest
@testable import PokeVaultUltra

@MainActor
final class VintedSuiteTests: XCTestCase {

    func testPlatformsLimitedToVintedAndCardmarket() {
        XCTAssertEqual(KardsResalePlatform.allCases, [.vinted, .cardmarket])
        XCTAssertEqual(KardsResalePlatform.vinted.feePercent, 0.0)
        XCTAssertEqual(KardsResalePlatform.cardmarket.feePercent, 5.0)
    }

    func testCardmarketPriceCompensates5PercentFee() {
        let cm = CrosslistEngine.cardmarketPriceMatchingVintedNet(19.0)
        XCTAssertEqual(cm, 20.0, accuracy: 0.01)
    }

    func testCardmarketConditionMapping() {
        XCTAssertEqual(CrosslistEngine.cardmarketConditionCode(from: .mint), "MT")
        XCTAssertEqual(CrosslistEngine.cardmarketConditionCode(from: .nearMint), "NM")
        XCTAssertEqual(CrosslistEngine.cardmarketConditionCode(from: .excellent), "EX")
        XCTAssertEqual(CrosslistEngine.cardmarketConditionCode(from: .poor), "PO")
    }

    func testSKUAutoGenerationFormat() {
        let item = StockItem(name: "Dracaufeu ex", setName: "SV04", cardNumber: "199/165", language: .fr)
        let sku = item.resolvedSKU
        XCTAssertTrue(sku.hasPrefix("KDS-FR-SV04-1991-"))
    }

    func testCustomTemplateVariableRenderingAnd100CharCap() {
        let item = StockItem(name: String(repeating: "Pikachu ", count: 20), setName: "151", cardNumber: "025", language: .fr)
        let tpl = VintedUserTemplate(
            name: "Test",
            platform: .vinted,
            titlePattern: "{nom} {numero} {serie} {sku}",
            bodyPattern: "Prix {prix} · SKU {sku}"
        )
        let rendered = CrosslistEngine.renderTemplate(tpl, item: item, priceEUR: 24.90)
        XCTAssertLessThanOrEqual(rendered.title.count, 100)
        XCTAssertTrue(rendered.body.contains("24,90\u{a0}€"))
        XCTAssertTrue(rendered.body.contains(item.resolvedSKU))
    }

    func testCrossPlatformDoubleSaleAlertDetectsCardmarketAndVinted() {
        let item = StockItem(name: "Noctali VMAX", quantity: 0)
        item.vintedStatus = .online
        item.cardmarketStatus = .online
        let alerts = CrosslistEngine.crossPlatformDoubleSaleAlerts(items: [item], workspace: .all)
        XCTAssertEqual(alerts.count, 1)
        XCTAssertEqual(alerts[0].platforms, [.vinted, .cardmarket])
    }

    func testLifecycleEngineEvaluatesAgesAndRespectsDailyCap() {
        let old25 = StockItem(name: "Carte 25j", quantity: 1, purchasePriceUnit: 5, targetSalePriceUnit: 20)
        old25.vintedStatus = .online
        old25.vintedListedAt = Calendar.current.date(byAdding: .day, value: -25, to: Date())

        let old50 = StockItem(name: "Carte 50j", quantity: 1, purchasePriceUnit: 5, targetSalePriceUnit: 20)
        old50.vintedStatus = .online
        old50.vintedListedAt = Calendar.current.date(byAdding: .day, value: -50, to: Date())

        let recs = VintedLifecycleEngine.evaluate(items: [old25, old50], workspace: .all, urssafRatePercent: 12.3, dailyCap: 1)
        XCTAssertEqual(recs.count, 1)
        XCTAssertEqual(recs[0].kind, .bundleOrClearance)
    }

    func testMultiTurnNegotiationAcceptCounterDecline() {
        let profile = KardsSuiteStore.defaultState().negotiationProfiles[1]
        let accept = VintedNegotiationEngine.evaluate(offerEUR: 46, listPriceEUR: 50, purchaseEUR: 20, round: 1, profile: profile, urssafRatePercent: 12.3, isPersonal: false)
        XCTAssertEqual(accept.decision, .accept)

        let counter = VintedNegotiationEngine.evaluate(offerEUR: 40, listPriceEUR: 50, purchaseEUR: 20, round: 1, profile: profile, urssafRatePercent: 12.3, isPersonal: false)
        XCTAssertEqual(counter.decision, .counter)
        XCTAssertNotNil(counter.counterEUR)
        XCTAssertGreaterThanOrEqual(counter.counterEUR ?? 0, counter.floorEUR)

        let decline = VintedNegotiationEngine.evaluate(offerEUR: 10, listPriceEUR: 50, purchaseEUR: 20, round: 2, profile: profile, urssafRatePercent: 12.3, isPersonal: false)
        XCTAssertEqual(decline.decision, .decline)
    }

    func testSequentialInvoiceNumberingWithoutGaps() {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("suite_test_\(UUID().uuidString).json")
        let store = KardsSuiteStore(fileURL: tmp)
        let d = Date()
        let year = Calendar.current.component(.year, from: d)
        XCTAssertEqual(store.nextInvoiceNumber(prefix: "FAC", date: d), "FAC-\(year)-0001")
        XCTAssertEqual(store.nextInvoiceNumber(prefix: "FAC", date: d), "FAC-\(year)-0002")
        try? FileManager.default.removeItem(at: tmp)
    }

    func testPoliceLedgerSequentialOrderNumbers() {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("suite_police_\(UUID().uuidString).json")
        let store = KardsSuiteStore(fileURL: tmp)
        let e1 = store.appendPoliceLedger(acquiredAt: Date(), itemDescription: "Dracaufeu", sku: "KDS-1", provenanceName: "Brocante", provenanceIdentityRef: "ID-1", purchasePriceEUR: 30)
        let e2 = store.appendPoliceLedger(acquiredAt: Date(), itemDescription: "Mewtwo", sku: "KDS-2", provenanceName: "Vinted", provenanceIdentityRef: "ID-2", purchasePriceEUR: 20)
        XCTAssertEqual(e1.orderNumber, 1)
        XCTAssertEqual(e2.orderNumber, 2)
        try? FileManager.default.removeItem(at: tmp)
    }

    func testExportAnalyzerParsesCSVAndFlagsDuplicates() {
        let csv = """
        Date;Article;Montant;Ref
        2026-12-01;Pikachu VMAX;24,90 €;#VNT12345
        2026-12-02;Dracaufeu ex Cardmarket;45.00 €;#CM99999
        """
        let summary = VintedExportAnalyzer.parse(rawText: csv, existingOrderRefs: ["VNT12345"])
        XCTAssertEqual(summary.rows.count, 2)
        XCTAssertEqual(summary.duplicateCount, 1)
        XCTAssertEqual(summary.newSalesCount, 1)
        XCTAssertEqual(summary.totalGrossEUR, 45.0, accuracy: 0.01)
    }

    func testCarrierDetection() {
        XCTAssertEqual(BatchLabelService.detectCarrier(from: "Bordereau Mondial Relay Point Relais"), "Mondial Relay")
        XCTAssertEqual(BatchLabelService.detectCarrier(from: "Vinted Go Locker"), "Vinted Go")
        XCTAssertEqual(BatchLabelService.detectCarrier(from: "Chronopost Shop2Shop"), "Chronopost")
        XCTAssertEqual(BatchLabelService.detectCarrier(from: "La Poste Colissimo"), "Colissimo")
    }

    func testSchedulerNextMatchingDateIsInFuture() {
        let rule = VintedRelistScheduleRule(name: "Test", weekdays: [1, 4, 6], hour: 18, minute: 30)
        let now = Date()
        let next = VintedSchedulerEngine.nextMatchingDate(for: rule, from: now)
        XCTAssertGreaterThan(next, now)
    }

    func testBridgeOutgoingRoundTripJSON() throws {
        let payload = KardsBridgeOutgoing(
            publishQueue: [
                KardsBridgeListingPayload(id: UUID(), sku: "KDS-FR-1", name: "Pikachu", title: "Pikachu FR", description: "NM", priceEUR: 14.90, floorEUR: 11.0, platform: "vinted", conditionCode: "NM")
            ],
            quickReplies: [],
            dailyCap: 15,
            todayActions: 3
        )
        let data = try JSONEncoder().encode(payload)
        let decoded = try JSONDecoder().decode(KardsBridgeOutgoing.self, from: data)
        XCTAssertEqual(decoded.publishQueue.count, 1)
        XCTAssertEqual(decoded.todayActions, 3)
    }
    func testDressingSnapshotFromPrecomputedListsMatchesFullSnapshot() {
        let online = StockItem(name: "Pikachu", quantity: 2, purchasePriceUnit: 3, targetSalePriceUnit: 12)
        online.isListedOnVinted = true
        online.vintedListedAt = Calendar.current.date(byAdding: .day, value: -30, to: Date())
        let fresh = StockItem(name: "Évoli", quantity: 1, purchasePriceUnit: 2, targetSalePriceUnit: 8)
        fresh.isListedOnVinted = true
        fresh.vintedListedAt = Date()
        let toPublish = StockItem(name: "Salamèche", quantity: 1, purchasePriceUnit: 1, targetSalePriceUnit: 5)
        let soldOut = StockItem(name: "Mewtwo", quantity: 0)
        soldOut.isListedOnVinted = true
        let items = [online, fresh, toPublish, soldOut]
        let parcels = [Parcel(status: .toPrepare), Parcel(status: .delivered)]

        let full = VintedDressingStats.snapshot(items: items, sales: [], parcels: parcels, workspace: .all, staleThresholdDays: 21)
        let key = VintedHubCacheKey(
            workspace: .all, staleDays: 21, urssafRatePercent: 12.3, dailyCap: 5,
            itemCount: items.count, saleCount: 0, parcelCount: parcels.count, revision: 0
        )
        let cache = VintedHubCache.build(items: items, sales: [], parcels: parcels, key: key)

        XCTAssertEqual(cache.snapshot, full)
        XCTAssertEqual(full.onlineCount, 2)
        XCTAssertEqual(full.staleCount, 1)
        XCTAssertEqual(full.doubleSaleCount, 1)
        XCTAssertEqual(full.toShipCount, 1)
        XCTAssertEqual(cache.stale.map(\.name), ["Pikachu"])
        XCTAssertEqual(cache.doubleSale.map(\.name), ["Mewtwo"])
    }

    func testVintedHubCacheSearchFiltersWithoutRebuilding() {
        let a = StockItem(name: "Dracaufeu ex", quantity: 1)
        a.isListedOnVinted = true
        let b = StockItem(name: "Pikachu", quantity: 1)
        b.isListedOnVinted = true
        let key = VintedHubCacheKey(
            workspace: .all, staleDays: 21, urssafRatePercent: 12.3, dailyCap: 5,
            itemCount: 2, saleCount: 0, parcelCount: 0, revision: 0
        )
        var cache = VintedHubCache.build(items: [a, b], sales: [], parcels: [], key: key)
        XCTAssertEqual(cache.visibleOnline.count, 2)
        cache.applySearch("  dracau ")
        XCTAssertEqual(cache.visibleOnline.map(\.name), ["Dracaufeu ex"])
        XCTAssertEqual(cache.online.count, 2)
        cache.applySearch("")
        XCTAssertEqual(cache.visibleOnline.count, 2)
    }

    func testDeliveredParcelRawValueMatchesHubPredicate() {
        XCTAssertEqual(ParcelStatus.delivered.rawValue, "delivered")
    }
}
