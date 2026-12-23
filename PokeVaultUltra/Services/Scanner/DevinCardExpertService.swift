import Foundation
import CryptoKit
import UIKit

// MARK: - Devin Multi-Session Card Expert Client (FR / JP / Scellé · Credit-Optimized · v7.4)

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
        case .sealedJP: return "cube.box.fill"
        }
    }

    var defaultSessionID: String {
        switch self {
        case .fr: return "ddb0e7cacbfd4582bcbc975be52809d4"
        case .jp: return "8c7c6477489242baab7109bf3d9b6612"
        case .sealedFR: return "37f4a10cf9324c96b8e3fa9261401215"
        case .sealedJP: return "625ec7864a63472d98b4be900de3a74f"
        }
    }

    var sessionWebURL: String {
        "https://app.devin.ai/sessions/\(defaultSessionID)"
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

    private let customMapKey = "pv.devin.channelSessionMap.v1"
    private var localCache: [String: SuperAICardAnalysis] = [:]

    private var cacheFileURL: URL {
        SocialVideoCloudStore.videosDirectory.appendingPathComponent("devin_card_cache.json")
    }

    private init() {
        if let d = UserDefaults.standard.data(forKey: customMapKey),
           let map = try? JSONDecoder().decode([String: String].self, from: d) {
            customSessionIDs = map
        }
        loadCache()
        Task { await refreshKeyStatus() }
    }

    func sessionID(for channel: DevinCardChannel) -> String {
        let custom = customSessionIDs[channel.rawValue]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return custom.isEmpty ? channel.defaultSessionID : custom
    }

    func setCustomSessionID(_ id: String, for channel: DevinCardChannel) {
        let clean = id.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "devin-", with: "")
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

    /// Credit-optimized Devin card recognition + grading + pricing:
    /// 1) Local SHA-256 cache (0 ACU on repeat!)
    /// 2) Resize & compress to 768px JPEG (min tokens)
    /// 3) Reuse persistent specialized channel session via POST /v1/sessions/{id}/message (no VM reboot!)
    func analyzeWithDevin(image: UIImage, channel: DevinCardChannel, extraNote: String = "") async throws -> SuperAICardAnalysis {
        guard let compressed = Self.compressForLowACU(image: image, maxDimension: 768, quality: 0.72) else {
            throw DevinCardAPIError.imageCompressionFailed
        }

        // 1. Check local SHA-256 cache first (0 credits!)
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

        // 2. Upload compressed JPEG attachment via POST /v1/attachments
        progressLabel = "Envoi photo 768px vers Devin (\(channel.rawValue))…"
        let attachmentURL = try await uploadAttachment(jpegData: compressed, apiKey: apiKey)

        // 3. Send concise message to persistent specialized session (saves ~90% ACU vs creating a new VM!)
        let sid = sessionID(for: channel)
        lastSessionURL = "https://app.devin.ai/sessions/\(sid)"
        progressLabel = "Analyse par session Devin \(channel.rawValue)…"

        let shortPrompt = """
        Analyse cette carte (\(channel.rawValue)) et renvoie uniquement `provide_structured_output` (nom, série, numéro, langue, rareté, état MT-PO, défauts, cote EUR marché réelle, authenticité, hook TikTok, titre SEO, et cardImageURL = URL du scan officiel haute qualité si dispo) puis attends. \(extraNote)
        ATTACHMENT:"\(attachmentURL)"
        """
        // The session keeps the previous card's structured output: only a new one is this card's answer.
        let previousOutput = try? await fetchSessionState(sessionID: sid, apiKey: apiKey).output
        try await sendMessage(sessionID: sid, message: shortPrompt, apiKey: apiKey)

        // 4. Poll GET /v1/sessions/{id} for this card's structured_output (max ~2 min).
        // An output identical to the previous one is accepted once Devin has worked on this message and stopped.
        var sawWorking = false
        for attempt in 1...48 {
            try await Task.sleep(nanoseconds: 2_500_000_000)
            progressLabel = "Devin analyse la carte… (\(Int(Double(attempt) * 2.5))s)"
            let state = try await fetchSessionState(sessionID: sid, apiKey: apiKey)
            let isWorking = ["working", "running", "resumed"].contains(state.status)
            sawWorking = sawWorking || isWorking
            guard let output = state.output, output != previousOutput || (sawWorking && !isWorking) else { continue }
            if let result = try? JSONDecoder().decode(SuperAICardAnalysis.self, from: output) {
                // An answer identical to the previous card may be stale: show it but never cache it for this photo.
                if output != previousOutput {
                    localCache[hashKey] = result
                    saveCache()
                }
                progressLabel = "Analyse Devin terminée ✓"
                return result
            }
        }

        throw DevinCardAPIError.timeoutWaitingForDevin
    }

    // MARK: - Devin REST API v1 Calls

    private func uploadAttachment(jpegData: Data, apiKey: String) async throws -> String {
        let boundary = "PVBoundary-\(UUID().uuidString)"
        var req = URLRequest(url: URL(string: "https://api.devin.ai/v1/attachments")!)
        req.httpMethod = "POST"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"card.jpg\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: image/jpeg\r\n\r\n".data(using: .utf8)!)
        body.append(jpegData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        req.httpBody = body

        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)

        // API returns JSON string URL e.g. "https://app.devin.ai/attachments/..."
        if let decoded = try? JSONDecoder().decode(String.self, from: data), !decoded.isEmpty {
            return decoded
        }
        let raw = String(data: data, encoding: .utf8)?.trimmingCharacters(in: CharacterSet(charactersIn: "\" \n\r")) ?? ""
        guard raw.hasPrefix("http") else { throw DevinCardAPIError.invalidAttachmentResponse }
        return raw
    }

    private func sendMessage(sessionID: String, message: String, apiKey: String) async throws {
        guard let url = URL(string: "https://api.devin.ai/v1/sessions/\(sessionID)/message") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["message": message])

        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)
    }

    private func fetchSessionState(sessionID: String, apiKey: String) async throws -> (status: String, output: Data?) {
        guard let url = URL(string: "https://api.devin.ai/v1/sessions/\(sessionID)") else { return ("", nil) }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return ("", nil) }
        let status = (json["status_enum"] as? String) ?? (json["status"] as? String) ?? ""
        guard let structured = json["structured_output"] as? [String: Any] else { return (status, nil) }
        return (status, try? JSONSerialization.data(withJSONObject: structured, options: [.sortedKeys]))
    }

    private func validateHTTP(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200...299).contains(http.statusCode) else {
            let txt = String(data: data.prefix(240), encoding: .utf8) ?? ""
            throw DevinCardAPIError.httpError(http.statusCode, txt)
        }
    }

    // MARK: - Credit-Saving Helpers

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
        if let d = try? JSONEncoder().encode(localCache) {
            try? d.write(to: cacheFileURL, options: .atomic)
        }
    }
}
