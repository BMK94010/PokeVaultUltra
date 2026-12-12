import Foundation

enum CardVariant: String, CaseIterable, Codable, Identifiable, Sendable {
    case normal
    case reverse
    case holo
    case fullArt
    case ar
    case sar
    case promo
    case firstEdition
    case stamp

    var id: String { rawValue }

    var label: String {
        switch self {
        case .normal: return "Normale"
        case .reverse: return "Reverse"
        case .holo: return "Holo"
        case .fullArt: return "Full Art"
        case .ar: return "Art Rare (AR)"
        case .sar: return "Special Art Rare (SAR)"
        case .promo: return "Promo"
        case .firstEdition: return "1re Édition"
        case .stamp: return "Stamp"
        }
    }
}
