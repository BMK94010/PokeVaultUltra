import Foundation
import CoreVideo
import CoreImage
import UIKit
import SwiftData
import Network

// MARK: - Live Scanner -> Auto-Devin Photo, Price & Official Card Scan Pipeline (v10.1)

@MainActor
final class LiveScannerDevinAutoPipeline: ObservableObject {
    @Published var isAutoDevinEnabled: Bool = true
    @Published var isProcessing: Bool = false
    @Published var statusText: String = ""
    @Published var latestResult: SuperAICardAnalysis? = nil
    @Published var resultSerial: Int = 0
    @Published var latestOfficialScanURL: String? = nil
    @Published var latestCapturedJPEG: Data? = nil
    @Published var lastError: String? = nil
    /// Photos sent with the « File Devin » button, waiting or in progress.
    @Published var queuedCount: Int = 0
    /// When the waiting batch leaves for Devin (nil when nothing waits).
    @Published var queueDeadline: Date?
    @Published var lastResultWasQueued: Bool = false
    @Published var lastResultWasSealed: Bool = false

    private struct QueuedPhoto {
        /// Downscaled JPEG encoded once off the main actor; reused for the queue file, history and preview.
        let jpeg: Data
        let ocrHint: String
        let isSealed: Bool
        let tcgdex: TCGdexService
        let file: String
        var historyID: UUID?
        var bypassCache = false
        var queuedAt = Date()
    }
    /// On-disk copy of the queue so photos survive an app close (Application Support/KardsDevinQueue).
    private typealias StoredPhoto = DevinCaptureEncoder.StoredPhoto
    @Published private(set) var sentPhotos: [DevinSentPhoto] = DevinSentPhoto.load()
    private var photoQueue: [QueuedPhoto] = []
    /// The queue leaves for Devin once it holds this many photos, or this many seconds after its oldest photo.
    static let batchWindowSeconds: TimeInterval = 50
    static let maxPhotosPerMessage = 6
    private var sendTimer: Task<Void, Never>?
    private var activeQueuedPhotos: [QueuedPhoto] = []
    /// Serialises photo preparation so photos keep their order and the queue index is never overwritten mid-resume.
    private var preparationChain: Task<Void, Never>?
    /// Offline: queued photos wait for the network, then leave for Devin automatically.
    @Published private(set) var isOnline = true
    private let pathMonitor = NWPathMonitor()

    init() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in
                guard let self, self.isOnline != online else { return }
                self.isOnline = online
                if online {
                    self.processNextQueuedPhoto()
                } else if self.queuedCount > 0 {
                    self.statusText = "Hors ligne : \(self.queuedCount) photo(s) en attente du réseau"
                }
            }
        }
        pathMonitor.start(queue: DispatchQueue(label: "com.pokevault.devin.network"))
    }

    deinit {
        pathMonitor.cancel()
    }

    private static var queueDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("KardsDevinQueue", isDirectory: true)
    }
    private static var queueIndexURL: URL { queueDirectory.appendingPathComponent("queue.json") }

    private var lastTriggerTime: Date = .distantPast
    private var consecutiveLockedFrames: Int = 0
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private let cooldownSeconds: TimeInterval = 9.0

    func handleLiveFrame(
        pixelBuffer: CVPixelBuffer,
        hasLockedQuad: Bool,
        ocrHint: String,
        isSealed: Bool,
        tcgdex: TCGdexService
    ) {
        guard isAutoDevinEnabled,
              DevinCardExpertService.shared.hasSavedDevinKey,
              !isProcessing,
              photoQueue.isEmpty else { return }

        guard hasLockedQuad else {
            consecutiveLockedFrames = 0
            return
        }

        consecutiveLockedFrames += 1
        // Require 3 steady frames with locked 4-corner card + cooldown so we never spam credits
        guard consecutiveLockedFrames >= 3,
              Date().timeIntervalSince(lastTriggerTime) >= cooldownSeconds else { return }

        consecutiveLockedFrames = 0
        lastTriggerTime = Date()
        captureAndAnalyze(pixelBuffer, ocrHint: ocrHint, isSealed: isSealed, tcgdex: tcgdex)
    }

    func triggerManualCapture(
        pixelBuffer: CVPixelBuffer?,
        ocrHint: String,
        isSealed: Bool,
        tcgdex: TCGdexService
    ) {
        guard let pixelBuffer, !isProcessing else { return }
        lastTriggerTime = Date()
        captureAndAnalyze(pixelBuffer, ocrHint: ocrHint, isSealed: isSealed, tcgdex: tcgdex)
    }

    private func captureAndAnalyze(_ pixelBuffer: CVPixelBuffer, ocrHint: String, isSealed: Bool, tcgdex: TCGdexService) {
        isProcessing = true
        let context = ciContext
        Task { [weak self] in
            let jpeg = await DevinCaptureEncoder.uprightJPEG(from: pixelBuffer, context: context)
            guard let self else { return }
            guard let jpeg else {
                self.isProcessing = false
                return
            }
            self.triggerDevinAnalysis(jpeg: jpeg, ocrHint: ocrHint, isSealed: isSealed, tcgdex: tcgdex)
        }
    }

    /// Sends the photo to the Devin session with /queue; each result is added to the stock in order.
    func enqueueToDevin(image: UIImage, ocrHint: String, isSealed: Bool, tcgdex: TCGdexService, historyID: UUID? = nil, bypassCache: Bool = false) {
        enqueue(.image(image), ocrHint: ocrHint, isSealed: isSealed, tcgdex: tcgdex, historyID: historyID, bypassCache: bypassCache)
    }

    /// Downscales, encodes and writes the photo off the main actor, then appends it to the queue in call order.
    private func enqueue(_ source: DevinCaptureEncoder.Source, ocrHint: String, isSealed: Bool, tcgdex: TCGdexService, historyID: UUID?, bypassCache: Bool) {
        let file = "\(UUID().uuidString).jpg"
        let queueFileURL = Self.queueDirectory.appendingPathComponent(file)
        enqueueStep { [weak self] in
            let prepared = await DevinCaptureEncoder.prepare(source, queueFileURL: queueFileURL, recordHistory: historyID == nil, isSealed: isSealed, ocrHint: ocrHint)
            guard let self else { return }
            guard let prepared else {
                self.lastError = historyID == nil ? "Photo illisible : non ajoutée à la File Devin." : "Photo introuvable : renvoi impossible."
                if let historyID { self.markSent(historyID, status: .failed) }
                return
            }
            if let message = prepared.queueSaveError {
                self.lastError = "Photo non sauvegardée pour la file : \(message)"
            }
            if let message = prepared.historySaveError {
                self.lastError = "Photo non gardée pour un renvoi : \(message)"
            }
            let recordedID = prepared.history.flatMap { self.recordSent($0) }
            self.photoQueue.append(QueuedPhoto(jpeg: prepared.jpeg, ocrHint: ocrHint, isSealed: isSealed, tcgdex: tcgdex, file: file, historyID: historyID ?? recordedID, bypassCache: bypassCache))
            self.queuedCount += 1
            self.saveQueueIndex()
            self.scheduleQueueFlush()
        }
    }

    private func enqueueStep(_ step: @escaping @MainActor () async -> Void) {
        let previous = preparationChain
        preparationChain = Task {
            await previous?.value
            await step()
        }
    }

    private var isQueueReady: Bool {
        guard let oldest = photoQueue.first else { return false }
        return photoQueue.count >= Self.maxPhotosPerMessage
            || Date().timeIntervalSince(oldest.queuedAt) >= Self.batchWindowSeconds - 0.5
    }

    /// Sends at 6 photos, otherwise waits until the oldest photo has been in the queue for 50 s.
    private func scheduleQueueFlush() {
        sendTimer?.cancel()
        sendTimer = nil
        guard let oldest = photoQueue.first else {
            queueDeadline = nil
            return
        }
        queueDeadline = oldest.queuedAt.addingTimeInterval(Self.batchWindowSeconds)
        if isQueueReady {
            processNextQueuedPhoto()
            return
        }
        let wait = max(1, Self.batchWindowSeconds - Date().timeIntervalSince(oldest.queuedAt))
        statusText = "File Devin : \(photoQueue.count)/\(Self.maxPhotosPerMessage) photo(s), envoi dans \(Int(wait.rounded(.up))) s…"
        sendTimer = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.processNextQueuedPhoto()
        }
    }

    /// Restarts photos left in the queue when the app was closed.
    func resumePersistedQueue(tcgdex: TCGdexService) {
        enqueueStep { [weak self] in
            guard let self, self.photoQueue.isEmpty, self.activeQueuedPhotos.isEmpty else { return }
            guard let loaded = await DevinCaptureEncoder.loadQueue(indexURL: Self.queueIndexURL, directory: Self.queueDirectory) else { return }
            guard self.photoQueue.isEmpty, self.activeQueuedPhotos.isEmpty else { return }
            switch loaded {
            case .failure(let error):
                self.lastError = "File Devin illisible : \(error.localizedDescription)"
                return
            case .success(let photos):
                self.photoQueue = photos.map { item, jpeg in
                    QueuedPhoto(jpeg: jpeg, ocrHint: item.ocrHint, isSealed: item.isSealed, tcgdex: tcgdex, file: item.file, historyID: item.historyID, bypassCache: item.bypassCache ?? false)
                }
            }
            self.queuedCount = self.photoQueue.count
            if !self.photoQueue.isEmpty {
                self.statusText = "Reprise de la file Devin (\(self.photoQueue.count))…"
            }
            self.processNextQueuedPhoto()
        }
    }

    private func processNextQueuedPhoto() {
        guard !isProcessing, !photoQueue.isEmpty else { return }
        guard isOnline else {
            statusText = "Hors ligne : \(queuedCount) photo(s) en attente du réseau"
            return
        }
        guard isQueueReady else {
            scheduleQueueFlush()
            return
        }
        sendTimer?.cancel()
        sendTimer = nil
        let next = photoQueue.removeFirst()
        var batch = [next]
        while batch.count < Self.maxPhotosPerMessage, let peer = photoQueue.first, peer.isSealed == next.isSealed, peer.ocrHint == next.ocrHint, peer.bypassCache == next.bypassCache {
            batch.append(photoQueue.removeFirst())
        }
        activeQueuedPhotos = batch
        if batch.count > 1 {
            triggerDevinBatch(batch)
        } else {
            triggerDevinAnalysis(jpeg: next.jpeg, ocrHint: next.ocrHint, isSealed: next.isSealed, tcgdex: next.tcgdex, queued: true)
        }
    }

    private func saveQueueIndex() {
        let pending = (activeQueuedPhotos + photoQueue)
            .map { StoredPhoto(file: $0.file, ocrHint: $0.ocrHint, isSealed: $0.isSealed, historyID: $0.historyID, bypassCache: $0.bypassCache) }
        do {
            try FileManager.default.createDirectory(at: Self.queueDirectory, withIntermediateDirectories: true)
            try JSONEncoder().encode(pending).write(to: Self.queueIndexURL, options: .atomic)
        } catch {
            lastError = "File Devin non sauvegardée : \(error.localizedDescription)"
        }
    }

    private func triggerDevinAnalysis(
        jpeg: Data,
        ocrHint: String,
        isSealed: Bool,
        tcgdex: TCGdexService,
        queued: Bool = false
    ) {
        isProcessing = true
        lastError = nil
        latestCapturedJPEG = jpeg
        let channel = DevinAutoRouter.inferChannel(ocrText: ocrHint, isSealedProduct: isSealed)
        let historyID = queued ? activeQueuedPhotos.first?.historyID : nil
        let bypassCache = queued && (activeQueuedPhotos.first?.bypassCache ?? false)
        statusText = queued
            ? "File Devin (\(queuedCount)) : envoi vers \(channel.rawValue)…"
            : "Envoi auto vers Devin (\(channel.rawValue))…"

        Task {
            do {
                guard let image = UIImage(data: jpeg) else { throw DevinCardAPIError.imageCompressionFailed }
                let res = try await DevinCardExpertService.shared.analyzeWithDevin(
                    image: image,
                    channel: channel,
                    queued: queued,
                    ocrHint: ocrHint,
                    bypassCache: bypassCache
                )

                // Resolve official high-res card scan URL (Devin URL or TCGdex fallback)
                var scanURL = res.cardImageURL?.trimmingCharacters(in: .whitespacesAndNewlines)
                if !isSealed, scanURL == nil || scanURL?.isEmpty == true {
                    if let hit = try? await tcgdex.searchCards(query: res.cardName).first {
                        scanURL = hit.highImageURL
                    }
                }

                await MainActor.run {
                    self.latestResult = res
                    self.latestOfficialScanURL = scanURL
                    self.lastResultWasQueued = queued
                    self.lastResultWasSealed = isSealed
                    self.resultSerial += 1
                    self.isProcessing = false
                    self.statusText = DevinCardExpertService.shared.lastCacheHit
                        ? "Cache 0 crédit : \(res.cardName) · \(String(format: "%.2f €", res.estimatedMarketEUR))"
                        : "Devin : \(res.cardName) · \(String(format: "%.2f €", res.estimatedMarketEUR))"
                    Haptics.success()
                    self.markSent(historyID, status: .done, cardName: res.cardName)
                    self.finishQueuedJob(queued)
                }
            } catch {
                await MainActor.run {
                    self.isProcessing = false
                    self.lastError = error.localizedDescription
                    self.statusText = ""
                    self.markSent(historyID, status: .failed)
                    self.finishQueuedJob(queued)
                }
            }
        }
    }

    /// Photos that piled up while Devin was busy leave together: one message, one wake-up.
    private func triggerDevinBatch(_ batch: [QueuedPhoto]) {
        isProcessing = true
        lastError = nil
        let channel = DevinAutoRouter.inferChannel(ocrText: batch[0].ocrHint, isSealedProduct: batch[0].isSealed)
        statusText = "File Devin : \(batch.count) photos en un seul envoi vers \(channel.rawValue)…"
        Task {
            do {
                let results = try await DevinCardExpertService.shared.analyzeBatchWithDevin(images: batch.map { UIImage(data: $0.jpeg) ?? UIImage() }, channel: channel, bypassCache: batch[0].bypassCache)
                for (photo, result) in zip(batch, results) {
                    guard let res = result else {
                        markSent(photo.historyID, status: .failed)
                        continue
                    }
                    markSent(photo.historyID, status: .done, cardName: res.cardName)
                    var scanURL = res.cardImageURL?.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !photo.isSealed, scanURL?.isEmpty ?? true, let hit = try? await photo.tcgdex.searchCards(query: res.cardName).first {
                        scanURL = hit.highImageURL
                    }
                    latestCapturedJPEG = photo.jpeg
                    latestResult = res
                    latestOfficialScanURL = scanURL
                    lastResultWasQueued = true
                    lastResultWasSealed = photo.isSealed
                    resultSerial += 1
                    Haptics.success()
                    try? await Task.sleep(nanoseconds: 400_000_000)
                }
                let unread = results.filter { $0 == nil }.count
                statusText = "Devin : \(results.count - unread) carte(s) sur \(batch.count) en un seul envoi"
                if unread > 0 { lastError = "Devin n'a pas lu \(unread) photo(s) du lot : renvoie-les." }
            } catch {
                lastError = error.localizedDescription
                statusText = ""
                for photo in batch { markSent(photo.historyID, status: .failed) }
            }
            isProcessing = false
            finishQueuedJob(true)
        }
    }

    /// Sends the selected photos again, oldest first, skipping the cache so Devin really looks again.
    func resend(_ ids: Set<UUID>, tcgdex: TCGdexService) {
        for record in sentPhotos.reversed() where ids.contains(record.id) {
            markSent(record.id, status: .pending)
            enqueue(.file(record.imageURL), ocrHint: record.ocrHint, isSealed: record.isSealed, tcgdex: tcgdex, historyID: record.id, bypassCache: true)
        }
    }

    private func recordSent(_ record: DevinSentPhoto) -> UUID? {
        do {
            sentPhotos.insert(record, at: 0)
            for old in sentPhotos.dropFirst(DevinSentPhoto.maxCount) {
                try? FileManager.default.removeItem(at: old.imageURL)
            }
            sentPhotos = Array(sentPhotos.prefix(DevinSentPhoto.maxCount))
            try DevinSentPhoto.save(sentPhotos)
            return record.id
        } catch {
            lastError = "Photo non gardée pour un renvoi : \(error.localizedDescription)"
            return nil
        }
    }

    private func markSent(_ id: UUID?, status: DevinSentPhoto.Status, cardName: String? = nil) {
        guard let id, let index = sentPhotos.firstIndex(where: { $0.id == id }) else { return }
        sentPhotos[index].status = status
        if let cardName { sentPhotos[index].cardName = cardName }
        do {
            try DevinSentPhoto.save(sentPhotos)
        } catch {
            lastError = "Historique des photos non sauvegardé : \(error.localizedDescription)"
        }
    }

    private func finishQueuedJob(_ queued: Bool) {
        if queued {
            queuedCount = max(0, queuedCount - max(1, activeQueuedPhotos.count))
            for done in activeQueuedPhotos {
                try? FileManager.default.removeItem(at: Self.queueDirectory.appendingPathComponent(done.file))
            }
            activeQueuedPhotos = []
            saveQueueIndex()
        }
        processNextQueuedPhoto()
    }

    func saveLatestToStock(modelContext: ModelContext, isPersonal: Bool) -> StockItem? {
        guard let res = latestResult else { return nil }
        let lang: CardLanguage = {
            switch res.language.uppercased() {
            case "JP": return .jp
            case "EN": return .en
            default: return .fr
            }
        }()
        let cond: CardCondition = CardCondition.allCases.first(where: { $0.code.uppercased() == res.conditionGrade.uppercased() }) ?? .nearMint
        let bucket: StockBucket = (lang == .jp) ? .binderJP : .binderFR
        let item = StockItem(
            stockBucket: bucket,
            name: res.cardName,
            setName: res.setName,
            cardNumber: res.cardNumber,
            rarity: res.rarity,
            imageURLString: latestOfficialScanURL,
            language: lang,
            condition: cond,
            quantity: 1,
            purchasePriceUnit: 0,
            targetSalePriceUnit: max(0, res.estimatedMarketEUR),
            marketQuoteUnit: max(0, res.estimatedMarketEUR),
            notes: "Analysé auto via Devin · \(res.defectsNote)"
        )
        item.isPersonal = isPersonal
        modelContext.insert(item)
        KardsPersistence.save(modelContext)
        Haptics.success()
        latestResult = nil
        return item
    }
}
