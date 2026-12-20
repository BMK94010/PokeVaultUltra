import Foundation

enum VintedListingStatus: String, CaseIterable, Codable, Identifiable, Sendable {
    case draft
    case online
    case reserved
    case sold
    case removed

    var id: String { rawValue }

    var label: String {
        switch self {
        case .draft: return "Brouillon"
        case .online: return "En ligne"
        case .reserved: return "Réservé"
        case .sold: return "Vendu"
        case .removed: return "Retiré"
        }
    }

    var isActiveOnVinted: Bool {
        self == .online || self == .reserved
    }
}
