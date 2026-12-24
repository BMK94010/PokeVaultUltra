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
        let image: UIImage
        let ocrHint: String
        let isSealed: Bool
        let tcgdex: TCGdexService
        let file: String
        var historyID: UUID?
        var bypassCache = false
        var queuedAt = Date()
    }
    /// On-disk copy of the queue so photos survive an app close (Application Support/KardsDevinQueue).
    private struct StoredPhoto: Codable {
        let file: String
        let ocrHint: String
        let isSealed: Bool
        var historyID: UUID?
        var bypassCache: Bool?
    }
    @Published private(set) var sentPhotos: [DevinSentPhoto] = DevinSentPhoto.load()
    private var photoQueue: [QueuedPhoto] = []
    /// The queue leaves for Devin once it holds this many photos, or this many seconds after its oldest photo.
    static let batchWindowSeconds: TimeInterval = 50
    static let maxPhotosPerMessage = 6
    private var sendTimer: Task<Void, Never>?
    private var activeQueuedPhotos: [QueuedPhoto] = []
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

        guard let image = makeUprightImage(from: pixelBuffer) else { return }
        consecutiveLockedFrames = 0
        lastTriggerTime = Date()
        triggerDevinAnalysis(image: image, ocrHint: ocrHint, isSealed: isSealed, tcgdex: tcgdex)
    }

    func triggerManualCapture(
        pixelBuffer: CVPixelBuffer?,
        ocrHint: String,
        isSealed: Bool,
        tcgdex: TCGdexService
    ) {
        guard let pixelBuffer, let image = makeUprightImage(from: pixelBuffer) else { return }
        lastTriggerTime = Date()
        triggerDevinAnalysis(image: image, ocrHint: ocrHint, isSealed: isSealed, tcgdex: tcgdex)
    }

    /// Sends the photo to the Devin session with /queue; each result is added to the stock in order.
    func enqueueToDevin(image: UIImage, ocrHint: String, isSealed: Bool, tcgdex: TCGdexService, historyID: UUID? = nil, bypassCache: Bool = false) {
        let historyID = historyID ?? recordSent(image, isSealed: isSealed, ocrHint: ocrHint)
        let file = "\(UUID().uuidString).jpg"
        do {
            try FileManager.default.createDirectory(at: Self.queueDirectory, withIntermediateDirectories: true)
            if let jpeg = image.jpegData(compressionQuality: 0.8) {
                try jpeg.write(to: Self.queueDirectory.appendingPathComponent(file), options: .atomic)
            }
        } catch {
            lastError = "Photo non sauvegardée pour la file : \(error.localizedDescription)"
        }
        photoQueue.append(QueuedPhoto(image: image, ocrHint: ocrHint, isSealed: isSealed, tcgdex: tcgdex, file: file, historyID: historyID, bypassCache: bypassCache))
        queuedCount += 1
        saveQueueIndex()
        scheduleQueueFlush()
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
        guard photoQueue.isEmpty, activeQueuedPhotos.isEmpty,
              FileManager.default.fileExists(atPath: Self.queueIndexURL.path) else { return }
        let stored: [StoredPhoto]
        do {
            stored = try JSONDecoder().decode([StoredPhoto].self, from: Data(contentsOf: Self.queueIndexURL))
        } catch {
            lastError = "File Devin illisible : \(error.localizedDescription)"
            return
        }
        for item in stored {
            guard let image = UIImage(contentsOfFile: Self.queueDirectory.appendingPathComponent(item.file).path) else { continue }
            photoQueue.append(QueuedPhoto(image: image, ocrHint: item.ocrHint, isSealed: item.isSealed, tcgdex: tcgdex, file: item.file, historyID: item.historyID, bypassCache: item.bypassCache ?? false))
        }
        queuedCount = photoQueue.count
        if !photoQueue.isEmpty {
            statusText = "Reprise de la file Devin (\(photoQueue.count))…"
        }
        processNextQueuedPhoto()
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
            triggerDevinAnalysis(image: next.image, ocrHint: next.ocrHint, isSealed: next.isSealed, tcgdex: next.tcgdex, queued: true)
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
        image: UIImage,
        ocrHint: String,
        isSealed: Bool,
        tcgdex: TCGdexService,
        queued: Bool = false
    ) {
        isProcessing = true
        lastError = nil
        latestCapturedJPEG = image.jpegData(compressionQuality: 0.78)
        let channel = DevinAutoRouter.inferChannel(ocrText: ocrHint, isSealedProduct: isSealed)
        let historyID = queued ? activeQueuedPhotos.first?.historyID : nil
        let bypassCache = queued && (activeQueuedPhotos.first?.bypassCache ?? false)
        statusText = queued
            ? "File Devin (\(queuedCount)) : envoi vers \(channel.rawValue)…"
            : "Envoi auto vers Devin (\(channel.rawValue))…"

        Task {
            do {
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
                let results = try await DevinCardExpertService.shared.analyzeBatchWithDevin(images: batch.map(\.image), channel: channel, bypassCache: batch[0].bypassCache)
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
                    latestCapturedJPEG = photo.image.jpegData(compressionQuality: 0.78)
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
            guard let image = record.loadImage() else {
                lastError = "Photo introuvable : renvoi impossible."
                continue
            }
            markSent(record.id, status: .pending)
            enqueueToDevin(image: image, ocrHint: record.ocrHint, isSealed: record.isSealed, tcgdex: tcgdex, historyID: record.id, bypassCache: true)
        }
    }

    private func recordSent(_ image: UIImage, isSealed: Bool, ocrHint: String) -> UUID? {
        do {
            let record = try DevinSentPhoto.store(image, isSealed: isSealed, ocrHint: ocrHint)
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

    private func makeUprightImage(from pixelBuffer: CVPixelBuffer) -> UIImage? {
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer).oriented(.right)
        guard let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
