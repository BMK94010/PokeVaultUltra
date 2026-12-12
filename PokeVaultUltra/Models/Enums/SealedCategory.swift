import Foundation

enum SealedCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    case display
    case etb
    case coffret
    case tripack
    case duopack
    case booster
    case blister
    case pokebox
    case bundle
    case other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .display: return "Display"
        case .etb: return "ETB"
        case .coffret: return "Coffret"
        case .tripack: return "Tripack"
        case .duopack: return "Duopack"
        case .booster: return "Booster"
        case .blister: return "Blister"
        case .pokebox: return "Pokébox"
        case .bundle: return "Bundle"
        case .other: return "Autre scellé"
        }
    }
}
