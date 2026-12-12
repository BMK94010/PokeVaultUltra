import Foundation

enum SupplyCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    case sleeves
    case toploaders
    case enveloppes
    case cartons
    case scotch
    case etiquettes
    case autre

    var id: String { rawValue }

    var label: String {
        switch self {
        case .sleeves: return "Sleeves"
        case .toploaders: return "Toploaders"
        case .enveloppes: return "Enveloppes bulles"
        case .cartons: return "Cartons"
        case .scotch: return "Scotch"
        case .etiquettes: return "Étiquettes"
        case .autre: return "Autre"
        }
    }
}
