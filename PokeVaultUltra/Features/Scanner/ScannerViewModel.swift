import Foundation
import SwiftUI
import Observation
import CoreImage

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
    var isAligned: Bool = false
    var isProcessing: Bool = false
    var statusBanner: String = "Vise une carte (ME · EV · SL)…"

    /// Single #1 instant suggestion shown directly over the scanner preview
    var topSuggestion: MatchedCardCandidate?
    var matchedCandidates: [MatchedCardCandidate] = []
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
    private var lastDismissedCardId: String?
    private var lastDismissedAt: Date = .distantPast

    func dismissSuggestion() {
        lastDismissedCardId = topSuggestion?.id
        lastDismissedAt = Date()
        withAnimation(PVTheme.snappySpring) {
            topSuggestion = nil
            matchedCandidates = []
        }
        statusBanner = "Vise une carte (ME · EV · SL)…"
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
            let (aligned, extraction) = await VisionOCRService.recognizeAndDetectCard(in: cgImage, fastMode: fastMode)
            isAligned = aligned

            guard extraction.candidateName != nil || extraction.cardNumber != nil else { return }

            if let best = await matcher.matchBestSingle(extraction: extraction) {
                // Skip if user just dismissed this exact card within the last 2.2 seconds
                if best.id == lastDismissedCardId && Date().timeIntervalSince(lastDismissedAt) < 2.2 {
                    return
                }
                if topSuggestion?.id != best.id {
                    withAnimation(PVTheme.snappySpring) {
                        topSuggestion = best
                        matchedCandidates = [best]
                    }
                    statusBanner = "\(best.name) · \(best.setName)"
                    Haptics.impact(.light)

                    // Enrich live Cardmarket price in background without blocking suggestion display
                    Task {
                        let enriched = await matcher.enrichWithLivePrice(best)
                        if self.topSuggestion?.id == enriched.id {
                            self.topSuggestion = enriched
                            self.matchedCandidates = [enriched]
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
