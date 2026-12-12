import Foundation
import SwiftUI
import Observation
import CoreImage
import AVFoundation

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
    var isHandsFreeAutoAdd: Bool = false
    var isVoiceFeedbackEnabled: Bool = false
    var isAligned: Bool = false
    var isProcessing: Bool = false
    var statusBanner: String = "Vise une carte (ME · EV · SL · XY · NB)…"

    /// Optional Set Lock (e.g. "me06" or "sv03.5") for ~99% accuracy when ripping a display
    var lockedSetId: String? = nil
    var lockedSetName: String? = nil

    /// Single #1 instant suggestion shown directly over the scanner preview
    var topSuggestion: MatchedCardCandidate?
    var matchedCandidates: [MatchedCardCandidate] = []
    var detectedLanguage: CardLanguage = .fr
    var detectedVariant: CardVariant = .normal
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
    private var lastDismissedCardId: String?
    private var lastDismissedAt: Date = .distantPast
    private var lastAutoAddedCardId: String?
    private var lastAutoAddedAt: Date = .distantPast

    func lockSet(_ option: CatalogSetOption?) {
        lockedSetId = option?.id
        lockedSetName = option?.name
        consensusVoter.reset()
        statusBanner = option.map { "Série verrouillée : \($0.name)" } ?? "Vise une carte (ME · EV · SL · XY · NB)…"
        Haptics.selection()
    }

    func dismissSuggestion() {
        lastDismissedCardId = topSuggestion?.id
        lastDismissedAt = Date()
        consensusVoter.reset()
        withAnimation(PVTheme.snappySpring) {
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

        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        guard let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) else { return }
        await processCGImage(cgImage, matcher: matcher, sealedService: sealedService, fastMode: true)
    }

    func processCGImage(
        _ cgImage: CGImage,
        matcher: CardMatcherService,
        sealedService: SealedCatalogService,
        fastMode: Bool = false
    ) async {
        switch mode {
        case .cardToInventory:
            let smart = await VisionOCRService.recognizeCardSmart(in: cgImage, fastMode: fastMode)
            isAligned = smart.aligned
            if smart.isBlurry { return }

            let extraction = smart.extraction
            guard extraction.candidateName != nil || extraction.cardNumber != nil else { return }

            detectedLanguage = extraction.detectedLanguage
            detectedVariant = extraction.detectedVariant
            lastOCRSignature = ScannerCorrectionMemory.signature(for: extraction)

            if let rawBest = await matcher.matchBestSingle(
                extraction: extraction,
                lockedSetId: lockedSetId,
                rectifiedCard: smart.rectifiedCard,
                language: extraction.detectedLanguage
            ) {
                // In live camera mode, require multi-frame consensus (or >= 90% direct confidence)
                let resolved: MatchedCardCandidate?
                if fastMode {
                    resolved = consensusVoter.vote(for: rawBest)
                } else {
                    resolved = rawBest
                }
                guard let best = resolved else { return }

                // Skip if user just dismissed this exact card within the last 2.2 seconds
                if best.id == lastDismissedCardId && Date().timeIntervalSince(lastDismissedAt) < 2.2 {
                    return
                }

                // Hands-free Auto-Add mode with 3.5s anti-double-scan cooldown
                if isHandsFreeAutoAdd && best.confidenceScore >= 0.92 {
                    let cooledDown = (best.id != lastAutoAddedCardId) || (Date().timeIntervalSince(lastAutoAddedAt) >= 3.5)
                    if cooledDown {
                        lastAutoAddedCardId = best.id
                        lastAutoAddedAt = Date()
                        recordInHistory(best)
                        onHandsFreeAutoAdd?(best)
                        return
                    }
                }

                if topSuggestion?.id != best.id {
                    withAnimation(PVTheme.snappySpring) {
                        topSuggestion = best
                        matchedCandidates = [best]
                    }
                    recordInHistory(best)
                    statusBanner = "\(best.name) · \(best.setName)"
                    Haptics.impact(.light)

                    // Enrich live Cardmarket price in background without blocking suggestion display
                    Task {
                        let enriched = await matcher.enrichWithLivePrice(best, language: extraction.detectedLanguage)
                        if self.topSuggestion?.id == enriched.id {
                            self.topSuggestion = enriched
                            self.matchedCandidates = [enriched]
                            self.recordInHistory(enriched)
                            self.speakCardConfirmation(name: enriched.name, eurPrice: enriched.estimatedEUR)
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
