import Foundation

enum StockBucket: String, CaseIterable, Codable, Identifiable, Sendable {
    case binderFR
    case binderKR
    case binderJP
    case sealedFR
    case graded

    var id: String { rawValue }

    var label: String {
        switch self {
        case .binderFR: return "Classeur FR"
        case .binderKR: return "Coréen"
        case .binderJP: return "Japonais"
        case .sealedFR: return "Scellé FR"
        case .graded: return "Gradées"
        }
    }

    var shortLabel: String {
        switch self {
        case .binderFR: return "FR"
        case .binderKR: return "KR"
        case .binderJP: return "JP"
        case .sealedFR: return "Scellé"
        case .graded: return "Gradées"
        }
    }

    var icon: String {
        switch self {
        case .binderFR: return "book.closed.fill"
        case .binderKR: return "globe.asia.australia.fill"
        case .binderJP: return "sun.max.fill"
        case .sealedFR: return "shippingbox.fill"
        case .graded: return "checkmark.seal.fill"
        }
    }

    /// Active buckets shown throughout KARDS UI (FR + JP only; legacy KR kept only for safe SwiftData decoding).
    static var activeCases: [StockBucket] {
        [.binderFR, .binderJP, .sealedFR, .graded]
    }
}
