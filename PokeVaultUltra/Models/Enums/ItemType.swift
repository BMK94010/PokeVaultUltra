import Foundation

enum ItemType: String, CaseIterable, Codable, Identifiable, Sendable {
    case singleCard
    case gradedCard
    case sealedProduct

    var id: String { rawValue }

    var label: String {
        switch self {
        case .singleCard: return "Carte à l'unité"
        case .gradedCard: return "Carte gradée"
        case .sealedProduct: return "Produit scellé"
        }
    }
}
