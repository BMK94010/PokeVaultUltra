import Foundation
import CryptoKit
import UIKit

// MARK: - Devin Multi-Session Card Expert Client (FR / JP / Scellé · Credit-Optimized)

enum DevinCardChannel: String, CaseIterable, Identifiable, Codable, Sendable {
    case fr = "Cartes FR"
    case jp = "Cartes JP"
    case sealedFR = "Scellé FR"
    case sealedJP = "Scellé JP"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .fr: return "flag.fill"
        case .jp: return "sun.max.fill"
        case .sealedFR: return "shippingbox.fill"
        case .sealedJP: return "shippingbox.and.arrow.backward.fill"
        }
    }

    var defaultSessionID: String {
        switch self {
        case .fr: return "devin-25610b21d9ea4d419ac7de813e0edb41"
        case .jp: return "devin-ddfa300507e248e5888c4223a27acad2"
        case .sealedFR: return "devin-b5a6256d9bab4893a7d3deb4f3aaeeb0"
        case .sealedJP: return "devin-0af66efc220846fa94aad12d444bc543"
        }
    }

    var sessionWebURL: String {
        DevinCardExpertNetworking.webSessionURL(for: defaultSessionID)
    }
}

enum DevinCardAPIError: LocalizedError {
    case missingAPIKey
    case imageCompressionFailed
    case httpError(Int, String)
    case invalidAttachmentResponse
    case timeoutWaitingForDevin

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Ajoute ta clé API Devin (apk_user_…) dans les réglages ci-dessous (stockée dans le Keychain)."
        case .imageCompressionFailed:
            return "Impossible de compresser l'image en 768px."
        case .httpError(let code, let detail):
            return "Erreur Devin API (\(code)) : \(detail)"
        case .invalidAttachmentResponse:
            return "L'upload de la photo vers Devin a échoué."
        case .timeoutWaitingForDevin:
            return "Devin met plus de 60s à répondre — ouvre la session sur app.devin.ai pour voir le résultat."
        }
    }
}

@MainActor
final class DevinCardExpertService: ObservableObject {
    static let shared = DevinCardExpertService()

    @Published var selectedChannel: DevinCardChannel = .fr
    @Published var hasSavedDevinKey: Bool = false
    @Published var isRunning: Bool = false
    @Published var progressLabel: String = ""
    @Published var lastSessionURL: String? = nil
    @Published var lastCacheHit: Bool = false
    @Published var customSessionIDs: [String: String] = [:]
    @Published var useUnifiedBot: Bool = false
    @Published var unifiedBotID: String = ""

    private let customMapKey = "pv.devin.channelSessionMap.v1"
    private let unifiedBotEnabledKey = "pv.devin.unifiedBotEnabled.v1"
    private let unifiedBotIDKey = "pv.devin.unifiedBotID.v1"
    private var localCache: [String: SuperAICardAnalysis] = [:]

    private var cacheFileURL: URL {
        SocialVideoCloudStore.videosDirectory.appendingPathComponent("devin_card_cache.json")
    }

    private init() {
        if let d = UserDefaults.standard.data(forKey: customMapKey),
           let map = try? JSONDecoder().decode([String: String].self, from: d) {
            customSessionIDs = map
        }
        useUnifiedBot = UserDefaults.standard.bool(forKey: unifiedBotEnabledKey)
        unifiedBotID = UserDefaults.standard.string(forKey: unifiedBotIDKey) ?? ""
        loadCache()
        Task { await refreshKeyStatus() }
    }

    func saveUnifiedBot(enabled: Bool, rawIDOrURL: String) {
        useUnifiedBot = enabled
        let trimmed = rawIDOrURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized: String
        if let range = trimmed.range(of: "/bots/") {
            let suffix = String(trimmed[range.upperBound...]).split(separator: "/").first.map(String.init) ?? ""
            normalized = suffix.hasPrefix("bot-") ? suffix : (suffix.isEmpty ? "" : "bot-\(suffix)")
        } else if !trimmed.isEmpty && !trimmed.hasPrefix("bot-") && !trimmed.hasPrefix("devin-") {
            normalized = "bot-\(trimmed)"
        } else {
            normalized = trimmed
        }
        unifiedBotID = normalized
        UserDefaults.standard.set(enabled, forKey: unifiedBotEnabledKey)
        UserDefaults.standard.set(normalized, forKey: unifiedBotIDKey)
    }

    func sessionID(for channel: DevinCardChannel) -> String {
        if useUnifiedBot && !unifiedBotID.isEmpty {
            return DevinCardExpertNetworking.normalizeAPISessionID(unifiedBotID)
        }
        let custom = customSessionIDs[channel.rawValue]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return DevinCardExpertNetworking.normalizeAPISessionID(custom.isEmpty ? channel.defaultSessionID : custom)
    }

    func setCustomSessionID(_ id: String, for channel: DevinCardChannel) {
        let clean = DevinCardExpertNetworking.normalizeAPISessionID(id)
        customSessionIDs[channel.rawValue] = clean
        if let d = try? JSONEncoder().encode(customSessionIDs) {
            UserDefaults.standard.set(d, forKey: customMapKey)
        }
    }

    func saveDevinAPIKey(_ key: String) async {
        let clean = key.trimmingCharacters(in: .whitespacesAndNewlines)
        try? await KeychainManager.shared.save(clean, for: .devinAPIKey)
        hasSavedDevinKey = !clean.isEmpty
    }

    func refreshKeyStatus() async {
        let k = await KeychainManager.shared.readString(for: .devinAPIKey) ?? ""
        hasSavedDevinKey = !k.isEmpty
    }

    func analyzeWithDevin(image: UIImage, channel: DevinCardChannel, extraNote: String = "") async throws -> SuperAICardAnalysis {
        guard let compressed = Self.compressForLowACU(image: image, maxDimension: 768, quality: 0.72) else {
            throw DevinCardAPIError.imageCompressionFailed
        }

        let hashKey = "\(channel.rawValue)_\(Self.sha256Hex(of: compressed))"
        if let cached = localCache[hashKey] {
            lastCacheHit = true
            progressLabel = "Résultat trouvé en cache local (0 crédit) ✓"
            return cached
        }
        lastCacheHit = false

        let apiKey = (await KeychainManager.shared.readString(for: .devinAPIKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else { throw DevinCardAPIError.missingAPIKey }

        isRunning = true
        defer { isRunning = false }

        progressLabel = "Envoi photo 768px vers Devin (\(channel.rawValue))…"
        let attachmentURL = try await DevinCardExpertNetworking.uploadAttachment(jpegData: compressed, apiKey: apiKey)

        let preferredSID = sessionID(for: channel)
        progressLabel = "Analyse par session Devin \(channel.rawValue)…"

        let shortPrompt = """
        Analyse cette carte (\(channel.rawValue)) et renvoie uniquement `provide_structured_output` (nom, série, numéro, langue, rareté, état MT-PO, défauts, cote EUR marché réelle, authenticité, hook TikTok, titre SEO, et cardImageURL = URL du scan officiel haute qualité si dispo) puis attends. \(extraNote)
        ATTACHMENT:"\(attachmentURL)"
        """
        let activeSID = try await DevinCardExpertNetworking.sendOrCreateSession(
            preferredSessionID: preferredSID,
            message: shortPrompt,
            apiKey: apiKey
        )
        if activeSID != preferredSID && !useUnifiedBot {
            setCustomSessionID(activeSID, for: channel)
        }
        lastSessionURL = DevinCardExpertNetworking.webSessionURL(for: activeSID)

        for attempt in 1...22 {
            try await Task.sleep(nanoseconds: 2_500_000_000)
            progressLabel = "Devin analyse la carte… (\(attempt * 2)s)"
            if let result = try await DevinCardExpertNetworking.fetchStructuredOutputIfReady(sessionID: activeSID, apiKey: apiKey) {
                localCache[hashKey] = result
                saveCache()
                progressLabel = "Analyse Devin terminée ✓"
                return result
            }
        }

        throw DevinCardAPIError.timeoutWaitingForDevin
    }

    nonisolated static func compressForLowACU(image: UIImage, maxDimension: CGFloat = 768, quality: CGFloat = 0.72) -> Data? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1.0, maxDimension / max(size.width, size.height))
        let targetSize = CGSize(width: floor(size.width * scale), height: floor(size.height * scale))
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return resized.jpegData(compressionQuality: quality)
    }

    nonisolated static func sha256Hex(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func loadCache() {
        guard let d = try? Data(contentsOf: cacheFileURL),
              let decoded = try? JSONDecoder().decode([String: SuperAICardAnalysis].self, from: d) else { return }
        localCache = decoded
    }

    private func saveCache() {
        guard let d = try? JSONEncoder().encode(localCache) else { return }
        try? d.write(to: cacheFileURL, options: .atomic)
    }
}
