import Foundation

// MARK: - Aligned Swift Codable <-> Python Pydantic Contract for KARDS Devin Bridge

enum SessionCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case cardsFR = "cards_fr"
    case cardsJP = "cards_jp"
    case sealedFR = "sealed_fr"
    case sealedJP = "sealed_jp"
    case grading = "grading"

    var id: String { rawValue }

    /// Retired Korean categories saved before the switch to Japanese decode as their Japanese twins.
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        switch raw {
        case "cards_kr": self = .cardsJP
        case "sealed_kr": self = .sealedJP
        default:
            guard let value = SessionCategory(rawValue: raw) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown session category \(raw)"))
            }
            self = value
        }
    }

    var label: String {
        switch self {
        case .cardsFR: return "Cartes FR"
        case .cardsJP: return "Cartes JP"
        case .sealedFR: return "Scellé FR"
        case .sealedJP: return "Scellé JP"
        case .grading: return "Gradation"
        }
    }
}

struct ScannedCardResult: Identifiable, Equatable, Codable, Sendable {
    let jobId: String
    let sessionCategory: SessionCategory
    let confidence: Double
    let autoAddEligible: Bool
    let receivedAt: Date

    let externalId: String
    let name: String
    let setName: String
    let number: String
    let rarity: String
    let language: String
    let conditionEstimate: String?
    let gradingEstimate: String?
    let priceEur: Double
    let priceTrend7d: String?
    let imageUrl: URL?

    var localThumbnailPath: String?

    var id: String { jobId }
    var isHighValue: Bool { priceEur >= 100.0 }
    var isHighConfidence: Bool { confidence >= 0.95 }
}

// MARK: - Wire Payloads (WebSocket CARD_READY & REST)

struct CardReadyWireEvent: Codable, Sendable {
    let event: String
    let sequenceId: Int
    let timestamp: String?
    let payload: CardReadyWirePayload

    enum CodingKeys: String, CodingKey {
        case event
        case sequenceId = "sequence_id"
        case timestamp
        case payload
    }
}

struct CardReadyWirePayload: Codable, Sendable {
    let jobId: String
    let sessionType: SessionCategory
    let confidence: Double
    let autoAddEligible: Bool
    let card: MiniDeckWireCard

    enum CodingKeys: String, CodingKey {
        case jobId = "job_id"
        case sessionType = "session_type"
        case confidence
        case autoAddEligible = "auto_add_eligible"
        case card
    }
}

struct MiniDeckWireCard: Codable, Sendable {
    let externalId: String
    let name: String
    let setName: String
    let number: String
    let rarity: String
    let language: String
    let conditionEstimate: String?
    let gradingEstimate: String?
    let priceEur: Double
    let priceTrend7d: String?
    let imageUrl: String?

    enum CodingKeys: String, CodingKey {
        case externalId = "external_id"
        case name
        case setName = "set_name"
        case number
        case rarity
        case language
        case conditionEstimate = "condition_estimate"
        case gradingEstimate = "grading_estimate"
        case priceEur = "price_eur"
        case priceTrend7d = "price_trend_7d"
        case imageUrl = "image_url"
    }
}

extension CardReadyWireEvent {
    func toScannedCardResult(localThumbnailPath: String? = nil) -> ScannedCardResult {
        ScannedCardResult(
            jobId: payload.jobId,
            sessionCategory: payload.sessionType,
            confidence: payload.confidence,
            autoAddEligible: payload.autoAddEligible,
            receivedAt: Date(),
            externalId: payload.card.externalId,
            name: payload.card.name,
            setName: payload.card.setName,
            number: payload.card.number,
            rarity: payload.card.rarity,
            language: payload.card.language,
            conditionEstimate: payload.card.conditionEstimate,
            gradingEstimate: payload.card.gradingEstimate,
            priceEur: payload.card.priceEur,
            priceTrend7d: payload.card.priceTrend7d,
            imageUrl: payload.card.imageUrl.flatMap(URL.init(string:)),
            localThumbnailPath: localThumbnailPath
        )
    }
}

struct BridgeDeviceRegisterBody: Codable, Sendable {
    let deviceId: String
    let apnsToken: String
    let environment: String
    let appVersion: String

    enum CodingKeys: String, CodingKey {
        case deviceId = "device_id"
        case apnsToken = "apns_token"
        case environment
        case appVersion = "app_version"
    }
}

struct BridgeTurboSearchBody: Codable, Sendable {
    let jobId: String
    let requestId: String
    let ocrName: String
    let ocrNumber: String
    let ocrRaw: String
    let phash: String
    let languageHint: String
    let isSealed: Bool
    let imageBase64: String?
    let pushToDevice: Bool

    enum CodingKeys: String, CodingKey {
        case jobId = "job_id"
        case requestId = "request_id"
        case ocrName = "ocr_name"
        case ocrNumber = "ocr_number"
        case ocrRaw = "ocr_raw"
        case phash
        case languageHint = "language_hint"
        case isSealed = "is_sealed"
        case imageBase64 = "image_base64"
        case pushToDevice = "push_to_device"
    }
}

struct BridgeRequeueBody: Codable, Sendable {
    let jobId: String
    let sessionCategory: SessionCategory
    let reason: String

    enum CodingKeys: String, CodingKey {
        case jobId = "job_id"
        case sessionCategory = "session_category"
        case reason
    }
}

enum BridgeConnectionState: Equatable, Sendable {
    case disconnected
    case connecting
    case connected(latencyMs: Int)
    case reconnecting(attempt: Int)

    var label: String {
        switch self {
        case .disconnected: return "Déconnecté"
        case .connecting: return "Connexion…"
        case .connected(let ms): return "Connecté (\(ms) ms)"
        case .reconnecting(let n): return "Reconnexion (#\(n))…"
        }
    }
}
