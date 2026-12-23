import Foundation
import SwiftUI
import Observation
import CoreImage
import AVFoundation
import AudioToolbox

enum ScannerMode: String, CaseIterable, Identifiable {
    case cardToInventory = "Carte"
    case sealedEAN = "Scellé"
    case multiCardLot = "Lot Tapis"
    case expressSale = "Vente"
    case parcelBarcode = "Colis"
    case preGrading = "Pre-Grad."

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .cardToInventory: return "rectangle.portrait.on.rectangle.portrait"
        case .sealedEAN: return "barcode.viewfinder"
        case .multiCardLot: return "square.grid.3x3.fill"
        case .expressSale: return "eurosign.circle"
        case .parcelBarcode: return "shippingbox.fill"
        case .preGrading: return "ruler.fill"
        }
    }
}

@Observable
@MainActor
final class ScannerViewModel {
    var mode: ScannerMode = .cardToInventory
    var isBurstMode: Bool = false
    var isTurboBurstMode: Bool = false
    var isHandsFreeAutoAdd: Bool = QoLPreferences.scannerAutoAdd {
        didSet { QoLPreferences.scannerAutoAdd = isHandsFreeAutoAdd }
    }
    var isVoiceFeedbackEnabled: Bool = false
    var isAutoSetLockEnabled: Bool = true
    var autoCapturePhotoAndLabel: Bool = false
    var defaultBurstPurchasePrice: Double = 0.0
    var isLotBudgetMode: Bool = false
    var lotBudgetTotalEUR: Double = 0.0
    var lotScannedItemIds: [UUID] = []
    var isAligned: Bool = false
    var isProcessing: Bool = false
    var statusBanner: String = "Vise une carte (ME · EV · SL · XY · NB)…"

    /// Optional Set Lock (e.g. "me06" or "sv03.5") for ~99% accuracy when ripping a display
    var lockedSetId: String? = nil
    var lockedSetName: String? = nil

    /// Top 5 interactive suggestions shown directly over the scanner preview
    var topSuggestion: MatchedCardCandidate?
    var matchedCandidates: [MatchedCardCandidate] = []
    var lastFrameCGImage: CGImage? = nil
    var isRunningAIVision: Bool = false
    var aiStatusError: String? = nil
    /// Quick Language selector (nil = Auto, or explicit FR / KR / JP / EN)
    var selectedCatalogLanguage: CatalogLanguage? = nil
    var detectedLanguage: CardLanguage = .fr
    var detectedVariant: CardVariant = .normal
    var quickCondition: CardCondition = .nearMint
    var lastOCRSignature: String? = nil
    var recentScans: [MatchedCardCandidate] = []

    /// Callback triggered by Hands-Free Auto-Add when consensus >= 92%
    var onHandsFreeAutoAdd: ((MatchedCardCandidate) -> Void)?

    var detectedSealedItem: SealedCatalogItemDTO?
    var detectedEAN: String?
    var detectedParcelTracking: String?
    var detectedQRItemUUID: UUID?
    var lastBurstSet: String = ""
    var lastBurstLocation: String = ""
    var lastBurstCondition: CardCondition = .nearMint
    var burstSessionCount: Int = 0
    var burstSessionValueEUR: Double = 0

    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private let speechSynthesizer = AVSpeechSynthesizer()
    private var consensusVoter = MultiFrameConsensusVoter()
    private var autoSetLockTracker = AutoSetLockTracker()
    private var lastDismissedCardId: String?
    private var lastDismissedAt: Date = .distantPast
    private var lastAutoAddedCardId: String?
    private var lastAutoAddedAt: Date = .distantPast
    private var trackedCandidateId: String?
    private var trackedCandidateSince: Date = Date()
    /// Seconds between the first frame showing the card and its automatic add.
    private(set) var lastAutoAddLatency: Double?

    func lockSet(_ option: CatalogSetOption?) {
        lockedSetId = option?.id
        lockedSetName = option?.name
        consensusVoter.reset()
        autoSetLockTracker.reset()
        statusBanner = option.map { "Série verrouillée : \($0.name)" } ?? "Vise une carte (ME · EV · SL · XY · NB)…"
        Haptics.selection()
    }

    func recordSetForAutoLock(setId: String, setName: String) {
        guard isAutoSetLockEnabled, lockedSetId == nil else { return }
        if let autoLocked = autoSetLockTracker.record(setId: setId, setName: setName) {
            lockedSetId = autoLocked.id
            lockedSetName = autoLocked.name
            statusBanner = "Auto-verrouillage : \(autoLocked.name)"
            Haptics.selection()
        }
    }

    func dismissSuggestion() {
        lastDismissedCardId = topSuggestion?.id
        lastDismissedAt = Date()
        consensusVoter.reset()
        KardsMotion.animate(KardsMotion.snappy) {
            topSuggestion = nil
            matchedCandidates = []
        }
        statusBanner = lockedSetName.map { "Série : \($0) · Vise une carte…" } ?? "Vise une carte (ME · EV · SL · XY · NB)…"
    }

    func speakCardConfirmation(name: String, eurPrice: Double) {
        guard isVoiceFeedbackEnabled else { return }
        let phrase = eurPrice > 0
            ? "\(name), \(Int(eurPrice.rounded())) euros"
            : name
        let utterance = AVSpeechUtterance(string: phrase)
        utterance.voice = AVSpeechSynthesisVoice(language: "fr-FR")
        utterance.rate = 0.54
        speechSynthesizer.stopSpeaking(at: .immediate)
        speechSynthesizer.speak(utterance)
    }

    func recordInHistory(_ candidate: MatchedCardCandidate) {
        recentScans.removeAll { $0.id == candidate.id }
        recentScans.insert(candidate, at: 0)
        if recentScans.count > 30 {
            recentScans.removeLast(recentScans.count - 30)
        }
    }

    func processPixelBuffer(
        _ pixelBuffer: CVPixelBuffer,
        matcher: CardMatcherService,
        sealedService: SealedCatalogService
    ) async {
        guard !isProcessing else { return }
        isProcessing = true
        defer { isProcessing = false }

        // Zero-Copy Metal GPU Quality Gate (< 0.4ms on A18/A20 Pro)
        let quality = MetalVisionPipeline.shared.evaluateQuality(pixelBuffer: pixelBuffer)
        if quality.isBlurry || quality.hasExcessiveGlare {
            if let hint = quality.userHint, topSuggestion == nil {
                statusBanner = hint
            }
            return
        }

        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        guard let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) else { return }
        await processCGImage(cgImage, matcher: matcher, sealedService: sealedService, fastMode: true)
    }

    func selectCandidate(_ card: MatchedCardCandidate, matcher: CardMatcherService) {
        if let sig = lastOCRSignature {
            ScannerCorrectionMemory.remember(signature: sig, cardId: card.id)
        }
        KardsMotion.animate(KardsMotion.snappy) {
            topSuggestion = card
        }
        statusBanner = "\(card.name) · \(card.setName)"
        Haptics.selection()
        if card.estimatedEUR <= 0 {
            Task {
                let enriched = await matcher.enrichWithLivePrice(card, language: detectedLanguage)
                if self.topSuggestion?.id == enriched.id {
                    self.topSuggestion = enriched
                }
                if let idx = self.matchedCandidates.firstIndex(where: { $0.id == enriched.id }) {
                    self.matchedCandidates[idx] = enriched
                }
            }
        }
    }

    func runCloudAIVisionBoost(matcher: CardMatcherService) async {
        guard let cg = lastFrameCGImage else {
            aiStatusError = "Vise une carte devant la caméra d'abord."
            return
        }
        isRunningAIVision = true
        aiStatusError = nil
        defer { isRunningAIVision = false }

        do {
            let ai = try await AIScannerVisionService.shared.identifyCard(from: cg)
            let extraction = OCRCardExtraction(
                candidateName: ai.nameFR ?? ai.nameEN,
                cardNumber: ai.cardNumber.map { ScannerIntelligenceEngine.repairCardNumberOCR($0) },
                rawLines: [ai.nameFR, ai.setName, ai.setCode, ai.cardNumber].compactMap { $0 },
                setCode: ai.setCode.flatMap { ScannerIntelligenceEngine.extractSetCode(from: [$0]) } ?? ai.setCode?.lowercased(),
                detectedLanguage: CardLanguage(rawValue: (ai.language ?? "fr").lowercased()) ?? .fr,
                detectedVariant: CardVariant(rawValue: ai.finish ?? "normal") ?? .normal
            )
            detectedLanguage = extraction.detectedLanguage
            detectedVariant = extraction.detectedVariant

            let top5 = await matcher.matchTop5(
                extraction: extraction,
                lockedSetId: lockedSetId,
                rectifiedCard: cg,
                language: extraction.detectedLanguage
            )
            if let first = top5.first {
                KardsMotion.animate(KardsMotion.snappy) {
                    topSuggestion = first
                    matchedCandidates = top5
                }
                recordInHistory(first)
                statusBanner = "✨ IA : \(first.name) · \(first.setName)"
                Haptics.notification(.success)
                let enriched = await matcher.enrichWithLivePrice(first, language: extraction.detectedLanguage)
                if self.topSuggestion?.id == enriched.id {
                    self.topSuggestion = enriched
                }
                if let idx = self.matchedCandidates.firstIndex(where: { $0.id == enriched.id }) {
                    self.matchedCandidates[idx] = enriched
                }
            } else {
                aiStatusError = "Carte IA (\(ai.nameFR ?? "?")) hors base Ultra Rares / 5 blocs."
            }
        } catch {
            aiStatusError = error.localizedDescription
        }
    }

    func processCGImage(
        _ cgImage: CGImage,
        matcher: CardMatcherService,
        sealedService: SealedCatalogService,
        fastMode: Bool = false
    ) async {
        switch mode {
        case .cardToInventory:
            lastFrameCGImage = cgImage
            let smart = await VisionOCRService.recognizeCardSmart(in: cgImage, fastMode: fastMode)
            isAligned = smart.aligned
            if let rect = smart.rectifiedCard {
                lastFrameCGImage = rect
            }
            if smart.isBlurry { return }

            let extraction = smart.extraction
            guard extraction.candidateName != nil || extraction.cardNumber != nil else { return }

            let effectiveLang = selectedCatalogLanguage?.cardLanguage ?? extraction.detectedLanguage
            detectedLanguage = effectiveLang
            detectedVariant = extraction.detectedVariant
            lastOCRSignature = ScannerCorrectionMemory.signature(for: extraction)

            let top5 = await matcher.matchTop5(
                extraction: extraction,
                lockedSetId: lockedSetId,
                rectifiedCard: smart.rectifiedCard,
                language: effectiveLang,
                explicitCatalogLanguage: selectedCatalogLanguage
            )
            if let rawBest = top5.first {
                // In live camera mode, require multi-frame consensus (or >= 90% direct confidence)
                let resolved: MatchedCardCandidate?
                if fastMode {
                    resolved = consensusVoter.vote(for: rawBest)
                } else {
                    resolved = rawBest
                }
                guard let best = resolved else { return }
                if best.id != trackedCandidateId {
                    trackedCandidateId = best.id
                    trackedCandidateSince = Date()
                }

                // Skip if user just dismissed this exact card within the last 2.2 seconds
                if best.id == lastDismissedCardId && Date().timeIntervalSince(lastDismissedAt) < 2.2 {
                    return
                }

                // Turbo Burst (<0.6s on card change) / Burst Mode / Hands-Free Auto-Add with beep + haptics
                if TurboBurstEvaluator.shouldAutoAdd(
                    candidateId: best.id,
                    confidence: best.confidenceScore,
                    isTurboMode: isTurboBurstMode,
                    isBurstMode: isBurstMode,
                    isHandsFree: isHandsFreeAutoAdd,
                    lastCardId: lastAutoAddedCardId,
                    lastAddedAt: lastAutoAddedAt
                ) {
                    lastAutoAddedCardId = best.id
                    lastAutoAddedAt = Date()
                    lastAutoAddLatency = Date().timeIntervalSince(trackedCandidateSince)
                    AudioServicesPlaySystemSound(1108)
                    Haptics.notification(.success)
                    recordInHistory(best)
                    onHandsFreeAutoAdd?(best)
                    return
                }

                if topSuggestion?.id != best.id {
                    var orderedTop5 = top5
                    orderedTop5.removeAll { $0.id == best.id }
                    orderedTop5.insert(best, at: 0)
                    KardsMotion.animate(KardsMotion.snappy) {
                        topSuggestion = best
                        matchedCandidates = Array(orderedTop5.prefix(5))
                    }
                    recordInHistory(best)
                    statusBanner = "\(best.name) · \(best.setName)"
                    Haptics.impact(.light)

                    // Enrich live Cardmarket price in background without blocking suggestion display
                    Task {
                        let enriched = await matcher.enrichWithLivePrice(best, language: extraction.detectedLanguage)
                        if self.topSuggestion?.id == enriched.id {
                            self.topSuggestion = enriched
                            self.recordInHistory(enriched)
                            self.speakCardConfirmation(name: enriched.name, eurPrice: enriched.estimatedEUR)
                        }
                        if let idx = self.matchedCandidates.firstIndex(where: { $0.id == enriched.id }) {
                            self.matchedCandidates[idx] = enriched
                        }
                    }
                }
            }

        case .sealedEAN:
            let barcodes = await VisionOCRService.detectBarcodes(in: cgImage)
            if let code = barcodes.first?.payload {
                detectedEAN = code
                detectedSealedItem = await sealedService.lookup(ean13: code)
                statusBanner = detectedSealedItem?.name ?? "EAN \(code) détecté"
                Haptics.impact(.medium)
            }

        case .expressSale:
            let barcodes = await VisionOCRService.detectBarcodes(in: cgImage)
            if let qr = barcodes.first(where: { $0.payload.hasPrefix("pokevault://item/") }),
               let uuidStr = qr.payload.split(separator: "/").last,
               let uuid = UUID(uuidString: String(uuidStr)) {
                detectedQRItemUUID = uuid
                Haptics.notification(.success)
            }

        case .parcelBarcode:
            let barcodes = await VisionOCRService.detectBarcodes(in: cgImage)
            if let code = barcodes.first?.payload {
                detectedParcelTracking = code
                statusBanner = "Bordereau détecté : \(code)"
                Haptics.notification(.success)
            }

        case .multiCardLot, .preGrading:
            let rects = await VisionOCRService.detectCardRectangles(in: cgImage, maxCount: 9)
            isAligned = !rects.isEmpty
            statusBanner = rects.isEmpty ? "Alignez vos cartes à plat" : "\(rects.count) carte(s) détectée(s)"
        }
    }
}
