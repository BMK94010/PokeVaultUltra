import Foundation
import CoreGraphics
import UIKit

struct AIVisionCardIdentification: Codable, Sendable {
    let nameFR: String?
    let nameEN: String?
    let cardNumber: String?
    let setCode: String?
    let setName: String?
    let rarity: String?
    let language: String?
    let finish: String?
    let estimatedCondition: String?
}

/// Cloud identification boost. Routed exclusively through the KARDS Devin sessions (no third-party AI).
@MainActor
final class AIScannerVisionService {
    static let shared = AIScannerVisionService()

    static var hasAPIKey: Bool { DevinCardExpertService.shared.hasSavedDevinKey }

    func identifyCard(from cgImage: CGImage) async throws -> AIVisionCardIdentification {
        let analysis = try await DevinCardExpertService.shared.analyzeWithDevin(
            image: UIImage(cgImage: cgImage),
            channel: .fr,
            extraNote: "Si la carte est japonaise, mets language = JP."
        )
        func value(_ text: String) -> String? { text.isEmpty ? nil : text }
        return AIVisionCardIdentification(
            nameFR: value(analysis.cardName),
            nameEN: nil,
            cardNumber: value(analysis.cardNumber),
            setCode: nil,
            setName: value(analysis.setName),
            rarity: value(analysis.rarity),
            language: value(analysis.language),
            finish: nil,
            estimatedCondition: value(analysis.conditionGrade)
        )
    }
}
