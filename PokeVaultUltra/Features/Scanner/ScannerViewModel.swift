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
    var statusBanner: String = "Vise une carte Pokémon…"
    var matchedCandidates: [MatchedCardCandidate] = []
    var detectedSealedItem: SealedCatalogItemDTO?
    var detectedEAN: String?
    var detectedParcelTracking: String?
    var detectedQRItemUUID: UUID?
    var lastBurstSet: String = ""
    var lastBurstLocation: String = ""
    var lastBurstCondition: CardCondition = .nearMint

    private let ciContext = CIContext()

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
        await processCGImage(cgImage, matcher: matcher, sealedService: sealedService)
    }

    func processCGImage(
        _ cgImage: CGImage,
        matcher: CardMatcherService,
        sealedService: SealedCatalogService
    ) async {
        switch mode {
        case .cardToInventory:
            let rects = await VisionOCRService.detectCardRectangles(in: cgImage, maxCount: 1)
            isAligned = !rects.isEmpty
            let extraction = await VisionOCRService.recognizeCard(in: cgImage)
            if extraction.candidateName != nil || extraction.cardNumber != nil {
                statusBanner = "Recherche \(extraction.candidateName ?? "") \(extraction.cardNumber ?? "")…"
                let results = await matcher.match(extraction: extraction)
                if !results.isEmpty {
                    matchedCandidates = results
                    Haptics.impact(.medium)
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
