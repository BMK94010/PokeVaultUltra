import Foundation

enum GradingCompany: String, CaseIterable, Codable, Identifiable, Sendable {
    case psa
    case pca
    case bgs
    case cgc
    case ccc
    case sgc
    case collectAura

    var id: String { rawValue }

    var label: String {
        switch self {
        case .psa: return "PSA"
        case .pca: return "PCA"
        case .bgs: return "BGS"
        case .cgc: return "CGC"
        case .ccc: return "CCC"
        case .sgc: return "SGC"
        case .collectAura: return "CollectAura"
        }
    }

    var typicalFeeEUR: Double {
        switch self {
        case .psa: return 28.0
        case .pca: return 19.0
        case .bgs: return 32.0
        case .cgc: return 20.0
        case .ccc: return 16.0
        case .sgc: return 22.0
        case .collectAura: return 18.0
        }
    }
}
