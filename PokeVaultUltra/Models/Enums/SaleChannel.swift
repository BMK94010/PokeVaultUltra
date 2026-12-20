import SwiftUI

enum SaleChannel: String, CaseIterable, Codable, Identifiable, Sendable {
    case vinted
    case cardmarket
    case leboncoin
    case boutique
    case mainPropre
    case autre

    var id: String { rawValue }

    var label: String {
        switch self {
        case .vinted: return "Vinted"
        case .cardmarket: return "Cardmarket"
        case .leboncoin: return "Leboncoin"
        case .boutique: return "Boutique"
        case .mainPropre: return "Main propre"
        case .autre: return "Autre"
        }
    }

    var defaultFeePercent: Double {
        switch self {
        case .vinted: return 0.0
        case .cardmarket: return 5.0
        case .leboncoin: return 0.0
        case .boutique: return 2.9
        case .mainPropre: return 0.0
        case .autre: return 0.0
        }
    }

    var badgeColor: Color {
        switch self {
        case .vinted: return Color.teal
        case .cardmarket: return KardsTokens.accent()
        case .leboncoin: return Color.orange
        case .boutique: return Color.purple
        case .mainPropre: return KardsTokens.gain
        case .autre: return KardsTokens.textSecondary
        }
    }
}
