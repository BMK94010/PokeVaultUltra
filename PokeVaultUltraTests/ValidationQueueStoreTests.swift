import XCTest
@testable import PokeVaultUltra

@MainActor
private final class MockVaultRepository: KardsVaultRepositoryProtocol {
    var addedJobIds: [String] = []
    var removedJobIds: [String] = []

    func addCardToVault(_ card: ScannedCardResult) async {
        addedJobIds.append(card.jobId)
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
            sessionCategory: .cardsKR,
            confidence: confidence,
            autoAddEligible: true,
            receivedAt: Date(),
            externalId: "ext-\(id)",
            name: name,
            setName: "Eevee Heroes (KR)",
            number: "095/069",
            rarity: "Secret Rare",
            language: "KR",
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
}
