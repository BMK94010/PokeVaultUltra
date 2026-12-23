import Foundation

enum KardsValidationError: LocalizedError, Equatable, Sendable {
    case emptyField(String)
    case outOfRange(field: String, min: Double, max: Double)
    case invalidQuantity(Int)
    case invalidURL(String)
    case invalidTrackingNumber(String)
    case invalidBackupPayload(String)

    var errorDescription: String? {
        switch self {
        case .emptyField(let field):
            return "Le champ « \(field) » est requis."
        case .outOfRange(let field, let min, let max):
            return "« \(field) » doit être compris entre \(min) et \(max)."
        case .invalidQuantity(let qty):
            return "Quantité invalide (\(qty)). Elle doit être comprise entre 0 et 99 999."
        case .invalidURL(let raw):
            return "URL invalide : « \(raw) »."
        case .invalidTrackingNumber(let raw):
            return "Numéro de suivi invalide : « \(raw) »."
        case .invalidBackupPayload(let reason):
            return "Fichier de sauvegarde invalide : \(reason)."
        }
    }
}

enum KardsInputValidator {
    static let maxPriceEUR: Double = 250_000.0
    static let maxQuantity: Int = 99_999

    static func validateNonEmpty(_ raw: String, field: String, maxLength: Int = 200) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw KardsValidationError.emptyField(field) }
        return String(trimmed.prefix(maxLength))
    }

    static func validatePriceEUR(_ value: Double, field: String = "Prix") throws -> Double {
        guard value.isFinite, value >= 0, value <= maxPriceEUR else {
            throw KardsValidationError.outOfRange(field: field, min: 0, max: maxPriceEUR)
        }
        return (value * 100.0).rounded() / 100.0
    }

    static func validateQuantity(_ value: Int) throws -> Int {
        guard (0...maxQuantity).contains(value) else {
            throw KardsValidationError.invalidQuantity(value)
        }
        return value
    }

    static func validateURSSAFRate(_ percent: Double) throws -> Double {
        guard percent.isFinite, percent >= 0, percent <= 50 else {
            throw KardsValidationError.outOfRange(field: "Taux URSSAF", min: 0, max: 50)
        }
        return (percent * 100.0).rounded() / 100.0
    }

    static func validateHTTPURL(_ raw: String) throws -> URL {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              (scheme == "https" || scheme == "http"),
              let host = url.host, !host.isEmpty else {
            throw KardsValidationError.invalidURL(trimmed)
        }
        return url
    }

    static func validateTrackingNumber(_ raw: String) throws -> String {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
            .filter { $0.isLetter || $0.isNumber || $0 == "-" }
        guard cleaned.count >= 6, cleaned.count <= 40 else {
            throw KardsValidationError.invalidTrackingNumber(raw)
        }
        return cleaned
    }

    static func validateBackupJSON(_ data: Data) throws -> FullBackupSnapshotDTO {
        guard !data.isEmpty else {
            throw KardsValidationError.invalidBackupPayload("fichier vide")
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            let snapshot = try decoder.decode(FullBackupSnapshotDTO.self, from: data)
            guard snapshot.schemaVersion >= 1 else {
                throw KardsValidationError.invalidBackupPayload("schemaVersion invalide")
            }
            return snapshot
        } catch let err as KardsValidationError {
            throw err
        } catch {
            throw KardsValidationError.invalidBackupPayload("JSON corrompu ou incompatible")
        }
    }
}
