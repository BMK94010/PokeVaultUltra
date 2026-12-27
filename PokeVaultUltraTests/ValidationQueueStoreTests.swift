import XCTest
import SwiftData
@testable import PokeVaultUltra

@MainActor
private final class MockVaultRepository: KardsVaultRepositoryProtocol {
    var addedJobIds: [String] = []
    var removedJobIds: [String] = []

    func addCardToVault(_ card: ScannedCardResult) async -> Int {
        addedJobIds.append(card.jobId)
        return 1
    }

    func removeCardFromVault(jobId: String) async {
        removedJobIds.append(jobId)
    }
}

private actor MockBridgeClient: DevinBridgeClientProtocol {
    private(set) var requeuedJobs: [(String, SessionCategory)] = []

    func requeueJob(jobId: String, category: SessionCategory) async {
        requeuedJobs.append((jobId, category))
    }
}

@MainActor
final class ValidationQueueStoreTests: XCTestCase {
    private func makeCard(id: String, name: String, price: Double = 50.0, confidence: Double = 0.96) -> ScannedCardResult {
        ScannedCardResult(
            jobId: id,
            sessionCategory: .cardsJP,
            confidence: confidence,
            autoAddEligible: true,
            receivedAt: Date(),
            externalId: "ext-\(id)",
            name: name,
            setName: "Eevee Heroes (JP)",
            number: "095/069",
            rarity: "Secret Rare",
            language: "JP",
            conditionEstimate: "NM",
            gradingEstimate: "PSA 9-10",
            priceEur: price,
            priceTrend7d: "+4.2%",
            imageUrl: nil,
            localThumbnailPath: nil
        )
    }

    /// 1. Ordre FIFO strict
    func testStrictFIFOOrder() {
        let vault = MockVaultRepository()
        let bridge = MockBridgeClient()
        let store = ValidationQueueStore(vaultRepository: vault, bridgeManager: bridge, persistBuffer: false)

        store.enqueue(makeCard(id: "A", name: "Card A"))
        store.enqueue(makeCard(id: "B", name: "Card B"))
        store.enqueue(makeCard(id: "C", name: "Card C"))

        XCTAssertEqual(store.currentCard?.jobId, "A")
        XCTAssertEqual(store.remainingCount, 2)

        store.acceptCurrentCard()
        XCTAssertEqual(store.currentCard?.jobId, "B")
        XCTAssertEqual(store.remainingCount, 1)
    }

    /// 2. Déduplication WebSocket sur job_id
    func testWebSocketJobIdDeduplication() {
        let vault = MockVaultRepository()
        let bridge = MockBridgeClient()
        let store = ValidationQueueStore(vaultRepository: vault, bridgeManager: bridge, persistBuffer: false)

        store.enqueue(makeCard(id: "dup_1", name: "Dracaufeu ex"))
        store.enqueue(makeCard(id: "dup_1", name: "Dracaufeu ex"))

        XCTAssertEqual(store.readyCards.count, 1)
    }

    /// 3. Annulation (Undo) remet A en index 0 et retire du vaultRepository
    func testUndoRestoresCardAndRemovesFromVault() async {
        let vault = MockVaultRepository()
        let bridge = MockBridgeClient()
        let store = ValidationQueueStore(vaultRepository: vault, bridgeManager: bridge, persistBuffer: false)

        store.enqueue(makeCard(id: "A", name: "Noctali VMAX", price: 285.0))
        store.enqueue(makeCard(id: "B", name: "Pikachu", price: 24.9))

        store.acceptCurrentCard()
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(vault.addedJobIds, ["A"])
        XCTAssertEqual(store.currentCard?.jobId, "B")

        store.undoLastAction()
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(store.currentCard?.jobId, "A")
        XCTAssertEqual(vault.removedJobIds, ["A"])
    }

    /// 4. Requeue Devin incrémente pendingDevinJobsCount, libère seenJobIds et appelle bridgeManager.requeueJob
    func testRequeueDevinReleasesSeenJobIdAndCallsBridge() async {
        let vault = MockVaultRepository()
        let bridge = MockBridgeClient()
        let store = ValidationQueueStore(vaultRepository: vault, bridgeManager: bridge, persistBuffer: false)

        store.enqueue(makeCard(id: "requeue_1", name: "Mew ex"))
        store.rejectCurrentCard(requeueToDevin: true)
        try? await Task.sleep(for: .milliseconds(50))

        XCTAssertEqual(store.pendingDevinJobsCount, 1)
        let calls = await bridge.requeuedJobs
        XCTAssertEqual(calls.count, 1)
        XCTAssertEqual(calls.first?.0, "requeue_1")

        // Updated result with the same job_id is accepted again
        store.enqueue(makeCard(id: "requeue_1", name: "Mew ex (v2)"))
        XCTAssertEqual(store.currentCard?.name, "Mew ex (v2)")
        XCTAssertEqual(store.pendingDevinJobsCount, 0)
    }

    /// 5. Auto-Add eligibility & L1 Hamming distance helper
    func testAutoAddAndL1HammingDistance() {
        let highConf = makeCard(id: "h1", name: "Dracaufeu ex", price: 145.0, confidence: 0.98)
        XCTAssertTrue(highConf.isHighConfidence)
        XCTAssertTrue(highConf.isHighValue)

        let lowConf = makeCard(id: "l1", name: "Carte floue", price: 5.0, confidence: 0.80)
        XCTAssertFalse(lowConf.isHighConfidence)
        XCTAssertFalse(lowConf.isHighValue)

        XCTAssertEqual(LocalCardCache.hammingDistance("ff00aa5511223344", "ff00aa5511223347"), 2)
    }

    /// 5. Un minuteur d'auto-ajout en retard ne valide jamais la carte suivante
    func testStaleAutoAddTimerIsIgnored() {
        let store = ValidationQueueStore(vaultRepository: MockVaultRepository(), bridgeManager: MockBridgeClient(), persistBuffer: false)
        store.enqueue(makeCard(id: "A", name: "Card A"))
        store.enqueue(makeCard(id: "B", name: "Card B"))
        store.acceptCurrentCard()
        store.acceptCurrentCard(expectedJobId: "A", isAutomatic: true)
        XCTAssertEqual(store.currentCard?.jobId, "B")
    }

    /// 5 bis. Un swipe qui se termine en retard ne valide ni ne rejette la carte suivante
    func testStaleSwipeCommitIsIgnored() {
        let store = ValidationQueueStore(vaultRepository: MockVaultRepository(), bridgeManager: MockBridgeClient(), persistBuffer: false)
        store.enqueue(makeCard(id: "A", name: "Card A"))
        store.enqueue(makeCard(id: "B", name: "Card B"))
        store.acceptCurrentCard()
        store.rejectCurrentCard(requeueToDevin: false, expectedJobId: "A")
        store.acceptCurrentCard(expectedJobId: "A")
        XCTAssertEqual(store.currentCard?.jobId, "B")
    }

    /// 6. File Devin : ajout direct puis bouton « Retirer »
    func testAddDirectlyThenRemoveLastAdded() async {
        let vault = MockVaultRepository()
        let store = ValidationQueueStore(vaultRepository: vault, bridgeManager: MockBridgeClient(), persistBuffer: false)
        store.addDirectly(makeCard(id: "Q1", name: "Queued 1"))
        store.addDirectly(makeCard(id: "Q2", name: "Queued 2"))
        XCTAssertEqual(store.addedHistory.map(\.jobId), ["Q1", "Q2"])
        XCTAssertEqual(store.removeLastAdded()?.jobId, "Q2")
        XCTAssertEqual(store.addedHistory.map(\.jobId), ["Q1"])
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(vault.addedJobIds, ["Q1", "Q2"])
        XCTAssertEqual(vault.removedJobIds, ["Q2"])
    }

    /// 7. Bout en bout : ScannedCardResult → store → StockItem SwiftData (doublon = quantité +1)
    func testEndToEndStockItemWithDuplicateIncrement() async throws {
        let schema = Schema([StockItem.self, Binder.self, SaleRecord.self, PurchaseRecord.self, Parcel.self,
                             SupplyItem.self, ClientContact.self, WishlistItem.self, OpeningSession.self, PriceSnapshot.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
        let context = container.mainContext
        let repo = SwiftDataKardsVaultRepository(modelContext: context, isPersonalProvider: { false })

        let first = await repo.addCardToVault(makeCard(id: "E1", name: "Pikachu", price: 12))
        let second = await repo.addCardToVault(makeCard(id: "E2", name: "Pikachu", price: 14))
        XCTAssertEqual(first, 1)
        XCTAssertEqual(second, 2)

        var items = try context.fetch(FetchDescriptor<StockItem>())
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.quantity, 2)
        XCTAssertEqual(items.first?.language, .jp)
        XCTAssertEqual(items.first?.marketQuoteUnit ?? 0, 14, accuracy: 0.001)

        await repo.removeCardFromVault(jobId: "E2")
        items = try context.fetch(FetchDescriptor<StockItem>())
        XCTAssertEqual(items.first?.quantity, 1)
    }
}
