import Foundation

enum CardLanguage: String, CaseIterable, Codable, Identifiable, Sendable {
    case fr, en, jp, kr, de, it, es

    var id: String { rawValue }

    var label: String {
        switch self {
        case .fr: return "Français"
        case .en: return "Anglais"
        case .jp: return "Japonais"
        case .kr: return "Coréen"
        case .de: return "Allemand"
        case .it: return "Italien"
        case .es: return "Espagnol"
        }
    }

    var shortCode: String { rawValue.uppercased() }

    /// Language code supported by TCGdex API v2.
    var tcgdexPathCode: String {
        switch self {
        case .kr: return "en"
        default: return rawValue
        }
    }

    /// Active languages shown in pickers (FR + JP priority, EN secondary).
    static var activeCases: [CardLanguage] {
        [.fr, .jp, .en]
    }
}
