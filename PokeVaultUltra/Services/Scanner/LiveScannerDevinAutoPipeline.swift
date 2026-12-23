import Foundation
import CoreVideo
import CoreImage
import UIKit
import SwiftData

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
    @Published var lastResultWasQueued: Bool = false

    private struct QueuedPhoto {
        let image: UIImage
        let ocrHint: String
        let isSealed: Bool
        let tcgdex: TCGdexService
    }
    private var photoQueue: [QueuedPhoto] = []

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
    func enqueueToDevin(image: UIImage, ocrHint: String, isSealed: Bool, tcgdex: TCGdexService) {
        photoQueue.append(QueuedPhoto(image: image, ocrHint: ocrHint, isSealed: isSealed, tcgdex: tcgdex))
        queuedCount += 1
        processNextQueuedPhoto()
    }

    private func processNextQueuedPhoto() {
        guard !isProcessing, !photoQueue.isEmpty else { return }
        let next = photoQueue.removeFirst()
        triggerDevinAnalysis(image: next.image, ocrHint: next.ocrHint, isSealed: next.isSealed, tcgdex: next.tcgdex, queued: true)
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
        statusText = queued
            ? "File Devin (\(queuedCount)) : envoi vers \(channel.rawValue)…"
            : "Envoi auto vers Devin (\(channel.rawValue))…"

        Task {
            do {
                let res = try await DevinCardExpertService.shared.analyzeWithDevin(
                    image: image,
                    channel: channel,
                    queued: queued,
                    ocrHint: ocrHint
                )

                // Resolve official high-res card scan URL (Devin URL or TCGdex fallback)
                var scanURL = res.cardImageURL?.trimmingCharacters(in: .whitespacesAndNewlines)
                if scanURL == nil || scanURL?.isEmpty == true {
                    if let hit = try? await tcgdex.searchCards(query: res.cardName).first {
                        scanURL = hit.highImageURL
                    }
                }

                await MainActor.run {
                    self.latestResult = res
                    self.latestOfficialScanURL = scanURL
                    self.lastResultWasQueued = queued
                    self.resultSerial += 1
                    self.isProcessing = false
                    self.statusText = DevinCardExpertService.shared.lastCacheHit
                        ? "Cache 0 crédit : \(res.cardName) · \(String(format: "%.2f €", res.estimatedMarketEUR))"
                        : "Devin : \(res.cardName) · \(String(format: "%.2f €", res.estimatedMarketEUR))"
                    Haptics.success()
                    self.finishQueuedJob(queued)
                }
            } catch {
                await MainActor.run {
                    self.isProcessing = false
                    self.lastError = error.localizedDescription
                    self.statusText = ""
                    self.finishQueuedJob(queued)
                }
            }
        }
    }

    private func finishQueuedJob(_ queued: Bool) {
        if queued { queuedCount = max(0, queuedCount - 1) }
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
        try? modelContext.save()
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
