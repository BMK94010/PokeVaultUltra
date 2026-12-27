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

        // The sensor delivers landscape frames; the app is portrait-only.
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer).oriented(.right)
        guard let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) else { return }
        await processCGImage(cgImage, matcher: matcher, sealedService: sealedService, fastMode: true)
    }

    /// Routes to the JP session only when the user picked the JP language chip.
    var devinRoutingHint: String {
        selectedCatalogLanguage == .ja ? DevinAutoRouter.japaneseHint : ""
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

    func processCGImage(
        _ cgImage: CGImage,
        matcher: CardMatcherService,
        sealedService: SealedCatalogService,
        fastMode: Bool = false
    ) async {
        // Devin is the only identifier: the phone keeps the latest frame for the send buttons, nothing else.
        lastFrameCGImage = cgImage
    }
}
