import SwiftUI

enum CardCondition: String, CaseIterable, Codable, Identifiable, Sendable {
    case mint
    case nearMint
    case excellent
    case good
    case lightPlayed
    case played
    case poor

    var id: String { rawValue }

    var code: String {
        switch self {
        case .mint: return "M"
        case .nearMint: return "NM"
        case .excellent: return "EX"
        case .good: return "GD"
        case .lightPlayed: return "LP"
        case .played: return "PL"
        case .poor: return "PO"
        }
    }

    var label: String {
        switch self {
        case .mint: return "Mint (M)"
        case .nearMint: return "Near Mint (NM)"
        case .excellent: return "Excellent (EX)"
        case .good: return "Good (GD)"
        case .lightPlayed: return "Light Played (LP)"
        case .played: return "Played (PL)"
        case .poor: return "Poor (PO)"
        }
    }

    var badgeColor: Color {
        switch self {
        case .mint, .nearMint: return KardsTokens.gain
        case .excellent, .good: return KardsTokens.warning
        case .lightPlayed, .played, .poor: return KardsTokens.loss
        }
    }

    /// Standard condition multiplier relative to Near Mint market quote.
    var priceMultiplier: Double {
        switch self {
        case .mint: return 1.15
        case .nearMint: return 1.00
        case .excellent: return 0.80
        case .good: return 0.65
        case .lightPlayed: return 0.50
        case .played: return 0.35
        case .poor: return 0.20
        }
    }
}
