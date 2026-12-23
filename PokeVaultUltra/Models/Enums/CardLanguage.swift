import Foundation

enum CardLanguage: String, CaseIterable, Codable, Identifiable, Sendable {
    case fr, en, jp, de, it, es

    var id: String { rawValue }

    var label: String {
        switch self {
        case .fr: return "Français"
        case .en: return "Anglais"
        case .jp: return "Japonais"
        case .de: return "Allemand"
        case .it: return "Italien"
        case .es: return "Espagnol"
        }
    }

    var shortCode: String { rawValue.uppercased() }

    /// Decodes a stored raw value; the retired Korean code ("kr") now maps to Japanese.
    static func stored(_ raw: String) -> CardLanguage? {
        raw == "kr" ? .jp : CardLanguage(rawValue: raw)
    }

    /// Language code supported by TCGdex API v2.
    var tcgdexPathCode: String {
        switch self {
        case .jp: return "ja"
        default: return rawValue
        }
    }
}
