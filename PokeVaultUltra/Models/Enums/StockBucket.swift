import Foundation

enum StockBucket: String, CaseIterable, Codable, Identifiable, Sendable {
    case binderFR
    case binderJP
    case sealedFR
    case graded

    var id: String { rawValue }

    /// Decodes a stored raw value; the retired Korean binder ("binderKR") now maps to the Japanese one.
    static func stored(_ raw: String) -> StockBucket? {
        raw == "binderKR" ? .binderJP : StockBucket(rawValue: raw)
    }

    var label: String {
        switch self {
        case .binderFR: return "Classeur FR"
        case .binderJP: return "Japonais"
        case .sealedFR: return "Scellé FR"
        case .graded: return "Gradées"
        }
    }

    var shortLabel: String {
        switch self {
        case .binderFR: return "FR"
        case .binderJP: return "JP"
        case .sealedFR: return "Scellé"
        case .graded: return "Gradées"
        }
    }

    var icon: String {
        switch self {
        case .binderFR: return "book.closed.fill"
        case .binderJP: return "sun.max.fill"
        case .sealedFR: return "shippingbox.fill"
        case .graded: return "checkmark.seal.fill"
        }
    }
}
