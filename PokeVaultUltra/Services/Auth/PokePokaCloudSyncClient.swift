import Foundation
import SwiftData

enum PokePokaCloudError: LocalizedError {
    case missingCredentials
    case unauthorizedAccount(String)
    case httpError(Int, String)
    case invalidURL

    var errorDescription: String? {
        switch self {
        case .missingCredentials:
            return "Appaire KARDS depuis pokepoka.com → Réglages & KARDS (QR code ou clé ppk_…)."
        case .unauthorizedAccount(let email):
            return "Compte non autorisé (\(email)). L'app est liée à mattheocaulier@gmail.com."
        case .httpError(let code, let detail):
            return "Erreur pokepoka.com (\(code)) : \(detail)"
        case .invalidURL:
            return "URL du panel pokepoka.com invalide."
        }
    }
}

struct PokePokaCloudStatus: Codable, Sendable {
    let ok: Bool
    let schemaVersion: String?
    let accountEmail: String
    let shop: String?
    let stockCount: Int
    let salesCount: Int
}

struct PokePokaSyncedIdEntry: Codable, Sendable {
    let signature: String
    let remoteId: String
}

struct PokePokaCloudPushBody: Codable, Sendable {
    let stockItems: [PokePokaStockItemDTO]
    let replaceAll: Bool
}

struct PokePokaCloudPushResult: Codable, Sendable {
    let ok: Bool
    let accountEmail: String
    let inserted: Int
    let updated: Int
    let removed: Int?
    let syncedMap: [PokePokaSyncedIdEntry]?
}

@MainActor
final class PokePokaCloudSyncClient {
    static let linkedGoogleEmail = "mattheocaulier@gmail.com"
    static let defaultBaseURL = "https://pokepoka.com"
    static let shared = PokePokaCloudSyncClient()

    private init() {}

    func savePairing(baseURL: String, token: String, email: String? = nil) async throws {
        let cleanEmail = (email ?? Self.linkedGoogleEmail).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard cleanEmail == Self.linkedGoogleEmail else {
            throw PokePokaCloudError.unauthorizedAccount(cleanEmail)
        }
        let cleanBase = baseURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanBase.isEmpty, !cleanToken.isEmpty else {
            throw PokePokaCloudError.missingCredentials
        }
        try await KeychainManager.shared.save(cleanBase, for: .pokepokaBaseURL)
        try await KeychainManager.shared.save(cleanToken, for: .pokepokaSyncToken)
        try await KeychainManager.shared.save(Self.linkedGoogleEmail, for: .pokepokaEmail)
    }

    func loadCredentials() async -> (baseURL: String, token: String)? {
        let token = (await KeychainManager.shared.readString(for: .pokepokaSyncToken) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { return nil }
        let savedBase = (await KeychainManager.shared.readString(for: .pokepokaBaseURL) ?? Self.defaultBaseURL)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (savedBase.isEmpty ? Self.defaultBaseURL : savedBase, token)
    }

    func checkStatus() async throws -> PokePokaCloudStatus {
        guard let creds = await loadCredentials() else { throw PokePokaCloudError.missingCredentials }
        let data = try await performRequest(path: "/api/public/kards/status", method: "GET", creds: creds)
        let status = try JSONDecoder().decode(PokePokaCloudStatus.self, from: data)
        guard status.accountEmail.lowercased() == Self.linkedGoogleEmail else {
            throw PokePokaCloudError.unauthorizedAccount(status.accountEmail)
        }
        return status
    }

    func pullSnapshot() async throws -> PokePokaSyncPayloadDTO {
        guard let creds = await loadCredentials() else { throw PokePokaCloudError.missingCredentials }
        let data = try await performRequest(path: "/api/public/kards/sync/export", method: "GET", creds: creds)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(PokePokaSyncPayloadDTO.self, from: data)
    }

    func pushStockItems(from context: ModelContext) async throws -> PokePokaCloudPushResult {
        guard let creds = await loadCredentials() else { throw PokePokaCloudError.missingCredentials }
        let items = (try? context.fetch(FetchDescriptor<StockItem>())) ?? []
        let dtos = items.prefix(500).map { item in
            PokePokaStockItemDTO(
                remoteId: item.pokepokaRemoteId,
                name: item.name,
                setName: item.setName,
                cardNumber: item.cardNumber,
                rarity: item.rarity,
                stockBucket: item.stockBucket.rawValue,
                itemType: item.itemType.rawValue,
                language: item.language.rawValue,
                condition: item.condition.rawValue,
                variant: item.variant.rawValue,
                storageLocation: item.storageLocation,
                quantity: item.quantity,
                purchasePriceUnit: item.purchasePriceUnit,
                targetSalePriceUnit: item.targetSalePriceUnit,
                marketQuoteUnit: item.marketQuoteUnit,
                imageURLString: item.imageURLString,
                notes: item.notes
            )
        }
        let body = try JSONEncoder().encode(PokePokaCloudPushBody(stockItems: dtos, replaceAll: items.count <= 500))
        let data = try await performRequest(path: "/api/public/kards/sync/import", method: "POST", body: body, creds: creds)
        let result = try JSONDecoder().decode(PokePokaCloudPushResult.self, from: data)
        if let map = result.syncedMap, !map.isEmpty {
            let lookup = Dictionary(uniqueKeysWithValues: map.map { ($0.signature, $0.remoteId) })
            for item in items where (item.pokepokaRemoteId ?? "").isEmpty {
                let sig = "\(item.name.trimmingCharacters(in: .whitespaces).lowercased())|\(item.setName.trimmingCharacters(in: .whitespaces).lowercased())|\((item.cardNumber ?? "").trimmingCharacters(in: .whitespaces).lowercased())"
                if let rid = lookup[sig] {
                    item.pokepokaRemoteId = rid
                }
            }
            try? context.save()
        }
        return result
    }

    /// Automatic one-way Push (KARDS iOS -> pokepoka.com, replaceAll: true) so the site only shows KARDS app cards.
    func autoSyncIfPaired(context: ModelContext) async -> Int {
        guard await loadCredentials() != nil else { return 0 }
        do {
            let res = try await pushStockItems(from: context)
            return res.inserted + res.updated
        } catch {
            return 0
        }
    }

    private func performRequest(
        path: String,
        method: String,
        body: Data? = nil,
        creds: (baseURL: String, token: String)
    ) async throws -> Data {
        guard let url = URL(string: "\(creds.baseURL)\(path)") else { throw PokePokaCloudError.invalidURL }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 25
        req.setValue("Bearer \(creds.token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = body
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let detail = String(data: data.prefix(200), encoding: .utf8) ?? ""
            throw PokePokaCloudError.httpError(http.statusCode, detail)
        }
        return data
    }
}
