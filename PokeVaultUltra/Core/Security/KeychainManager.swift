import Foundation
import Security

enum KeychainKey: String, Sendable {
    case localUserId = "com.pokevault.localUserID"
    case pokepokaSessionCookie = "com.pokevault.pokepokaCookie"
    case pokepokaEmail = "com.pokevault.pokepokaEmail"
    case pokepokaSyncToken = "com.pokevault.pokepokaSyncToken"
    case pokepokaBaseURL = "com.pokevault.pokepokaBaseURL"
    case vintedSessionState = "com.pokevault.vintedSession"
    case aiVisionAPIKey = "com.pokevault.aiVisionAPIKey"
    case youtubeClientID = "com.pokevault.youtube.clientID"
    case youtubeOAuthTokens = "com.pokevault.youtube.oauthTokens"
    case tiktokClientKey = "com.pokevault.tiktok.clientKey"
    case tiktokClientSecret = "com.pokevault.tiktok.clientSecret"
    case tiktokOAuthTokens = "com.pokevault.tiktok.oauthTokens"
    case devinAPIKey = "com.pokevault.devin.apiKey"
    case devinCardSessionID = "com.pokevault.devin.cardSessionID"
    case devinBridgeAPIKey = "com.pokevault.devin.bridgeAPIKey"
    case devinBridgeBaseURL = "com.pokevault.devin.bridgeBaseURL"
    case devinBridgeHMACSecret = "com.pokevault.devin.bridgeHMACSecret"
}

actor KeychainManager {
    static let shared = KeychainManager()
    private let service = "com.pokevault.ultra.keychain"

    func save(_ value: String, for key: KeychainKey) throws {
        guard let data = value.data(using: .utf8) else {
            throw AppError.validationFailed("Encodage UTF-8 impossible pour la clé \(key.rawValue).")
        }
        try saveData(data, for: key)
    }

    func saveData(_ data: Data, for key: KeychainKey) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue
        ]
        SecItemDelete(query as CFDictionary)

        var insertQuery = query
        insertQuery[kSecValueData as String] = data
        insertQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

        let status = SecItemAdd(insertQuery as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw AppError.keychainError(status)
        }
    }

    func readString(for key: KeychainKey) -> String? {
        guard let data = readData(for: key) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func readData(for key: KeychainKey) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return data
    }

    func delete(for key: KeychainKey) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue
        ]
        SecItemDelete(query as CFDictionary)
    }
}
