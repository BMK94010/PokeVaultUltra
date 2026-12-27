import Foundation
import Observation
import SwiftUI
import SwiftData

// MARK: - FIFO Validation Queue Store for Mini-Deck Empilé (Crash-Safe Buffer + Undo + Auto-Add)

@MainActor
protocol KardsVaultRepositoryProtocol: AnyObject {
    /// Returns the stock quantity after the add (> 1 when an identical card was already in stock).
    @discardableResult
    func addCardToVault(_ card: ScannedCardResult) async -> Int
    func removeCardFromVault(jobId: String) async
}

@MainActor
final class SwiftDataKardsVaultRepository: KardsVaultRepositoryProtocol {
    private let modelContext: ModelContext
    private let isPersonalProvider: () -> Bool
    private var insertedByJobId: [String: StockItem] = [:]
    private var incrementedByJobId: [String: StockItem] = [:]

    init(modelContext: ModelContext, isPersonalProvider: @escaping () -> Bool) {
        self.modelContext = modelContext
        self.isPersonalProvider = isPersonalProvider
    }

    @discardableResult
    func addCardToVault(_ card: ScannedCardResult) async -> Int {
        let lang: CardLanguage = {
            switch card.language.uppercased() {
            case "KR": return .kr
            case "JP": return .jp
            case "EN": return .en
            default: return .fr
            }
        }()
        let cond: CardCondition = {
            guard let raw = card.conditionEstimate?.uppercased() else { return .nearMint }
            return CardCondition.allCases.first(where: { $0.code.uppercased() == raw }) ?? .nearMint
        }()
        let bucket: StockBucket = {
            switch card.sessionCategory {
            case .sealedFR, .sealedJP: return .sealedFR
            case .cardsJP: return .binderJP
            case .grading: return .graded
            case .cardsFR: return .binderFR
            }
        }()

        if let existing = existingItem(for: card, language: lang) {
            existing.quantity += 1
            if card.priceEur > 0 { existing.marketQuoteUnit = card.priceEur }
            existing.updatedAt = Date()
            KardsPersistence.save(modelContext)
            incrementedByJobId[card.jobId] = existing
            return existing.quantity
        }

        let isSealedProduct = card.sessionCategory == .sealedFR || card.sessionCategory == .sealedJP
        let item = StockItem(
            stockBucket: bucket,
            itemType: isSealedProduct ? .sealedProduct : .singleCard,
            name: card.name,
            setName: card.setName,
            cardNumber: card.number,
            rarity: card.rarity,
            imageURLString: card.imageUrl?.absoluteString,
            language: lang,
            condition: cond,
            quantity: 1,
            purchasePriceUnit: 0,
            targetSalePriceUnit: max(0, card.priceEur),
            marketQuoteUnit: max(0, card.priceEur),
            notes: "\(isSealedProduct ? "Scellé Devin" : "Validé Mini-Deck") [job:\(card.jobId)]"
        )
        item.isPersonal = isPersonalProvider()
        modelContext.insert(item)
        KardsPersistence.save(modelContext)
        insertedByJobId[card.jobId] = item
        return 1
    }

    private func existingItem(for card: ScannedCardResult, language: CardLanguage) -> StockItem? {
        let name = card.name
        guard !name.isEmpty else { return nil }
        let descriptor = FetchDescriptor<StockItem>(predicate: #Predicate { $0.name == name && $0.quantity > 0 })
        let personal = isPersonalProvider()
        do {
            return try modelContext.fetch(descriptor).first { item in
                (item.cardNumber ?? "") == card.number
                    && item.language == language
                    && item.isPersonal == personal
            }
        } catch {
            return nil
        }
    }

    func removeCardFromVault(jobId: String) async {
        if let item = incrementedByJobId.removeValue(forKey: jobId) {
            item.quantity = max(0, item.quantity - 1)
            item.updatedAt = Date()
            KardsPersistence.save(modelContext)
        } else if let item = insertedByJobId.removeValue(forKey: jobId) {
            modelContext.delete(item)
            KardsPersistence.save(modelContext)
        }
    }
}

struct UndoableValidationAction: Equatable, Sendable {
    enum ActionType: Equatable, Sendable {
        case accepted
        case discarded
        case requeued
    }
    let card: ScannedCardResult
    let type: ActionType
    let timestamp: Date
}

@MainActor
@Observable
final class ValidationQueueStore {
    private(set) var readyCards: [ScannedCardResult] = []
    var pendingDevinJobsCount: Int = 0
    private(set) var lastAction: UndoableValidationAction?
    /// Cards added to the stock during this scan session, newest last (for the « − Retirer » button).
    private(set) var addedHistory: [ScannedCardResult] = []
    /// Toast text for the last stock add (« Nouvelle carte » vs « Déjà en stock ×N »), bumped by `lastAddedSerial`.
    private(set) var lastAddedMessage: String?
    private(set) var lastAddedSerial = 0
    var isAutoAddEnabled: Bool = QoLPreferences.miniDeckAutoAdd {
        didSet { QoLPreferences.miniDeckAutoAdd = isAutoAddEnabled }
    }
    var inspectedCard: ScannedCardResult? = nil
    var bridgeState: BridgeConnectionState = .disconnected

    private var seenJobIds: Set<String> = []
    private var undoClearTask: Task<Void, Never>?
    private var observerIds: [UUID] = []

    private let vaultRepository: KardsVaultRepositoryProtocol
    private let bridgeManager: DevinBridgeClientProtocol
    private let hapticEngine: RarityHapticEngine
    private let persistBuffer: Bool

    private static var bufferFileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("KardsMiniDeck", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("pending_validation_queue.json")
    }

    init(
        vaultRepository: KardsVaultRepositoryProtocol,
        bridgeManager: DevinBridgeClientProtocol = DevinBridgeManager.shared,
        hapticEngine: RarityHapticEngine = .shared,
        persistBuffer: Bool = true
    ) {
        self.vaultRepository = vaultRepository
        self.bridgeManager = bridgeManager
        self.hapticEngine = hapticEngine
        self.persistBuffer = persistBuffer
        if persistBuffer {
            restoreBufferFromDisk()
        }
    }

    var currentCard: ScannedCardResult? { readyCards.first }
    var remainingCount: Int { max(0, readyCards.count - 1) }

    func startListeningToBridge() {
        Task {
            let stateId = await DevinBridgeManager.shared.onStateChange { [weak self] newState in
                Task { @MainActor in self?.bridgeState = newState }
            }
            let cardId = await DevinBridgeManager.shared.onCardReady { [weak self] card in
                Task { @MainActor in self?.enqueue(card) }
            }
            await MainActor.run {
                self.observerIds = [stateId, cardId]
            }
            await DevinBridgeManager.shared.connectStream()
        }
    }

    func stopListeningToBridge() {
        let ids = observerIds
        observerIds = []
        Task {
            await DevinBridgeManager.shared.removeObservers(ids: ids)
        }
    }

    /// Strict FIFO enqueue with job_id deduplication.
    func enqueue(_ result: ScannedCardResult) {
        guard !seenJobIds.contains(result.jobId) else { return }
        seenJobIds.insert(result.jobId)

        if pendingDevinJobsCount > 0 {
            pendingDevinJobsCount -= 1
        }

        let wasEmpty = readyCards.isEmpty
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
            readyCards.append(result)
        }
        persistBufferIfNeeded()

        if wasEmpty {
            hapticEngine.playCardArrived(isHighValue: result.isHighValue)
        }
    }

    /// « File Devin » results go straight to the stock, in the order they come back.
    func addDirectly(_ card: ScannedCardResult) {
        guard !seenJobIds.contains(card.jobId) else { return }
        seenJobIds.insert(card.jobId)
        hapticEngine.playAcceptFeedback(priceEur: card.priceEur, rarity: card.rarity)
        scheduleUndoToast(UndoableValidationAction(card: card, type: .accepted, timestamp: .now))
        addToVault(card, logSource: "Devin /queue")
    }

    private func addToVault(_ card: ScannedCardResult, logSource: String?) {
        addedHistory.append(card)
        Task {
            let quantity = await vaultRepository.addCardToVault(card)
            lastAddedMessage = quantity > 1 ? "Déjà en stock · \(card.name) ×\(quantity)" : "\(card.sessionCategory == .sealedFR || card.sessionCategory == .sealedJP ? "Nouveau scellé" : "Nouvelle carte") · \(card.name)"
            lastAddedSerial += 1
            if let logSource {
                KardsAutoAddLog.shared.record(
                    name: card.name,
                    confidence: card.confidence,
                    source: logSource,
                    quantity: quantity,
                    latency: Date().timeIntervalSince(card.receivedAt)
                )
            }
        }
    }

    /// Removes the last card added to the stock from this scanner session.
    @discardableResult
    func removeLastAdded() -> ScannedCardResult? {
        guard let card = addedHistory.popLast() else { return nil }
        if lastAction?.card.jobId == card.jobId {
            undoClearTask?.cancel()
            lastAction = nil
        }
        Haptics.notification(.warning)
        Task {
            await vaultRepository.removeCardFromVault(jobId: card.jobId)
        }
        return card
    }

    /// Swipe Right / Quick Tap ✓ -> Add to vault immediately and advance queue in < 180ms.
    /// `expectedJobId` prevents a late auto-add timer from validating the next card after a manual tap.
    func acceptCurrentCard(expectedJobId: String? = nil, isAutomatic: Bool = false) {
        guard let card = readyCards.first else { return }
        if let expectedJobId, card.jobId != expectedJobId { return }
        withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
            readyCards.removeFirst()
        }
        persistBufferIfNeeded()
        hapticEngine.playAcceptFeedback(priceEur: card.priceEur, rarity: card.rarity)
        scheduleUndoToast(UndoableValidationAction(card: card, type: .accepted, timestamp: .now))
        addToVault(card, logSource: isAutomatic ? "Devin auto" : nil)
    }

    /// Swipe Left (short = discard, deep <= -160pt = requeue to Devin /queue).
    /// `expectedJobId` prevents a swipe that completes late from rejecting the next card.
    func rejectCurrentCard(requeueToDevin: Bool = false, expectedJobId: String? = nil) {
        guard let card = readyCards.first else { return }
        if let expectedJobId, card.jobId != expectedJobId { return }
        withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
            readyCards.removeFirst()
        }
        persistBufferIfNeeded()
        hapticEngine.playRejectFeedback()
        scheduleUndoToast(
            UndoableValidationAction(
                card: card,
                type: requeueToDevin ? .requeued : .discarded,
                timestamp: .now
            )
        )

        if requeueToDevin {
            pendingDevinJobsCount += 1
            seenJobIds.remove(card.jobId)
            Task {
                await bridgeManager.requeueJob(jobId: card.jobId, category: card.sessionCategory)
            }
        }
    }

    /// Swipe Up -> Open full card inspection sheet without blocking incoming WebSocket results.
    func inspectCurrentCard() {
        guard let card = readyCards.first else { return }
        hapticEngine.playSelectionTick()
        inspectedCard = card
    }

    /// Undo toast action (within 4 seconds).
    func undoLastAction() {
        guard let action = lastAction else { return }
        undoClearTask?.cancel()
        lastAction = nil

        withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
            readyCards.insert(action.card, at: 0)
        }
        seenJobIds.insert(action.card.jobId)
        persistBufferIfNeeded()

        if action.type == .accepted {
            addedHistory.removeAll { $0.jobId == action.card.jobId }
            Task {
                await vaultRepository.removeCardFromVault(jobId: action.card.jobId)
            }
        }
    }

    private func scheduleUndoToast(_ action: UndoableValidationAction) {
        undoClearTask?.cancel()
        lastAction = action
        undoClearTask = Task {
            try? await Task.sleep(for: .seconds(4.0))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                if self.lastAction == action {
                    self.lastAction = nil
                }
            }
        }
    }

    private func persistBufferIfNeeded() {
        guard persistBuffer else { return }
        if let data = try? JSONEncoder().encode(readyCards) {
            try? data.write(to: Self.bufferFileURL, options: .atomic)
        }
    }

    private func restoreBufferFromDisk() {
        guard let data = try? Data(contentsOf: Self.bufferFileURL),
              let saved = try? JSONDecoder().decode([ScannedCardResult].self, from: data),
              !saved.isEmpty else { return }
        readyCards = saved
        seenJobIds = Set(saved.map(\.jobId))
    }
}
