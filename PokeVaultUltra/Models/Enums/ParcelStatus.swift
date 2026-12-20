import SwiftUI

enum ParcelStatus: String, CaseIterable, Codable, Identifiable, Sendable {
    case toPrepare
    case packed
    case shipped
    case delivered
    case issue

    var id: String { rawValue }

    var label: String {
        switch self {
        case .toPrepare: return "À préparer"
        case .packed: return "Emballé"
        case .shipped: return "Expédié"
        case .delivered: return "Livré"
        case .issue: return "Litige"
        }
    }

    var icon: String {
        switch self {
        case .toPrepare: return "clock.fill"
        case .packed: return "shippingbox.fill"
        case .shipped: return "paperplane.fill"
        case .delivered: return "checkmark.circle.fill"
        case .issue: return "exclamationmark.triangle.fill"
        }
    }

    var color: Color {
        switch self {
        case .toPrepare: return KardsTokens.warning
        case .packed: return KardsTokens.accent()
        case .shipped: return Color.purple
        case .delivered: return KardsTokens.gain
        case .issue: return KardsTokens.loss
        }
    }
}
