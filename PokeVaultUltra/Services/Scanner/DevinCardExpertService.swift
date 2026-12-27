import Foundation
import CryptoKit
import UIKit

// MARK: - Devin Multi-Session Card Expert Client (FR / KR / JP / Scellé · Credit-Optimized · v7.4)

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
        case .fr: return "25610b21d9ea4d419ac7de813e0edb41"
        case .jp: return "ddfa300507e248e5888c4223a27acad2"
        case .sealedFR: return "b5a6256d9bab4893a7d3deb4f3aaeeb0"
        case .sealedJP: return "0af66efc220846fa94aad12d444bc543"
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
            return "Impossible de compresser l'image en 640px."
        case .httpError(401, _), .httpError(403, _):
            return "Clé Devin invalide ou expirée : recolle-la dans Réglages → Connexion Devin."
        case .httpError(404, _):
            return "Session Devin introuvable (supprimée ou terminée) : appuie sur « Recréer » dans Réglages → Connexion Devin."
        case .httpError(429, _):
            return "Quota Devin atteint : attends quelques minutes ou vérifie tes crédits Devin."
        case .httpError(let code, let detail):
            return "Erreur Devin API (\(code)) : \(detail)"
        case .invalidAttachmentResponse:
            return "L'upload de la photo vers Devin a échoué."
        case .timeoutWaitingForDevin:
            return "Devin n'a pas répondu en \(Int(QoLPreferences.devinTimeoutSeconds)) s (session en réveil ?) : réessaie, ou augmente le délai dans Réglages → Connexion Devin."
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
    /// Human state per channel : « prête », « en veille », « réveil… », « terminée », « erreur ».
    @Published var sessionStates: [String: String] = [:]
    /// Channels whose session is gone (404 / finished / expired) and can be recreated.
    @Published var failedChannels: Set<DevinCardChannel> = []
    /// Last 50 Devin answers (cache hits included), newest first.
    @Published private(set) var recentResults: [DevinResultRecord] = DevinResultRecord.load()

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
            return unifiedBotID
        }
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
    /// 2) Resize & compress to 640px JPEG (min tokens)
    /// 3) Reuse persistent specialized channel session via POST /v1/sessions/{id}/message (no VM reboot!)
    func analyzeWithDevin(image: UIImage, channel: DevinCardChannel, extraNote: String = "", queued: Bool = false, ocrHint: String = "", bypassCache: Bool = false) async throws -> SuperAICardAnalysis {
        guard let compressed = await DevinCaptureEncoder.downscaledForDevin(image) else {
            throw DevinCardAPIError.imageCompressionFailed
        }

        // 1. Check local SHA-256 cache first (0 credits!)
        let hashKey = "\(channel.rawValue)_\(Self.sha256Hex(of: compressed))"
        if !bypassCache, let cached = localCache[hashKey] {
            lastCacheHit = true
            DevinUsageCounter.recordCacheHit()
            remember(cached, channel: channel, fromCache: true)
            progressLabel = "Résultat trouvé en cache local (0 crédit) ✓"
            return cached
        }
        lastCacheHit = false

        let apiKey = (await KeychainManager.shared.readString(for: .devinAPIKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else { throw DevinCardAPIError.missingAPIKey }

        isRunning = true
        defer { isRunning = false }

        let sid = sessionID(for: channel)
        lastSessionURL = "https://app.devin.ai/sessions/\(sid)"
        progressLabel = "Envoi photo vers Devin (\(channel.rawValue))…"
        // The session keeps its previous answer: snapshot it (in parallel with the upload) so an old card is never returned.
        async let snapshot = sessionBaseline(sessionID: sid, apiKey: apiKey)
        let attachmentURL = try await uploadAttachment(jpegData: compressed, apiKey: apiKey)
        let (baseline, messageBaseline) = await snapshot

        let shortPrompt = DevinPrompt.cardSearch(channel: channel.rawValue, queued: queued, extraNote: extraNote, attachmentURL: attachmentURL)
        try await sendMessage(sessionID: sid, message: shortPrompt, apiKey: apiKey)
        DevinUsageCounter.recordSentMessage()

        if sessionStates[channel.rawValue] != "prête" { sessionStates[channel.rawValue] = "réveil…" }
        let start = Date()
        while Date().timeIntervalSince(start) < QoLPreferences.devinTimeoutSeconds {
            try await Self.pollPause(since: start)
            let seconds = Int(Date().timeIntervalSince(start))
            progressLabel = seconds < 20 ? "Réveil de la session Devin… (\(seconds)s)" : "Devin analyse la carte… (\(seconds)s)"
            if let result = try await fetchStructuredOutputIfReady(sessionID: sid, apiKey: apiKey, baseline: baseline, messageBaseline: messageBaseline) {
                localCache[hashKey] = result
                saveCache()
                remember(result, channel: channel, fromCache: false)
                sessionStates[channel.rawValue] = "prête"
                progressLabel = "Analyse Devin terminée ✓"
                return result
            }
        }

        throw DevinCardAPIError.timeoutWaitingForDevin
    }

    /// Several queued photos in one message: one wake-up and one answer for several cards.
    func analyzeBatchWithDevin(images: [UIImage], channel: DevinCardChannel, bypassCache: Bool = false) async throws -> [SuperAICardAnalysis?] {
        var compressed: [Data?] = []
        for image in images { compressed.append(await DevinCaptureEncoder.downscaledForDevin(image)) }
        let keys = compressed.map { $0.map { "\(channel.rawValue)_\(Self.sha256Hex(of: $0))" } }
        var results: [SuperAICardAnalysis?] = keys.map { key in bypassCache ? nil : key.flatMap { localCache[$0] } }
        for case let cached? in results {
            DevinUsageCounter.recordCacheHit()
            remember(cached, channel: channel, fromCache: true)
        }
        let missing = results.indices.filter { results[$0] == nil && compressed[$0] != nil }
        lastCacheHit = missing.isEmpty
        guard !missing.isEmpty else { return results }

        let apiKey = (await KeychainManager.shared.readString(for: .devinAPIKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else { throw DevinCardAPIError.missingAPIKey }
        isRunning = true
        defer { isRunning = false }

        let sid = sessionID(for: channel)
        lastSessionURL = "https://app.devin.ai/sessions/\(sid)"
        progressLabel = "Envoi de \(missing.count) photos vers Devin (\(channel.rawValue))…"
        async let snapshot = sessionBaseline(sessionID: sid, apiKey: apiKey)
        let payloads = missing.compactMap { compressed[$0] }
        let urls = try await withThrowingTaskGroup(of: (Int, String).self) { group in
            for (position, data) in payloads.enumerated() {
                group.addTask { (position, try await self.uploadAttachment(jpegData: data, apiKey: apiKey)) }
            }
            var ordered = Array(repeating: "", count: payloads.count)
            for try await (position, url) in group { ordered[position] = url }
            return ordered
        }
        let (baseline, messageBaseline) = await snapshot
        try await sendMessage(sessionID: sid, message: DevinPrompt.cardBatch(channel: channel.rawValue, attachmentURLs: urls), apiKey: apiKey)
        DevinUsageCounter.recordSentMessage()

        if sessionStates[channel.rawValue] != "prête" { sessionStates[channel.rawValue] = "réveil…" }
        let start = Date()
        while Date().timeIntervalSince(start) < QoLPreferences.devinTimeoutSeconds {
            try await Self.pollPause(since: start)
            progressLabel = "Devin analyse \(missing.count) cartes… (\(Int(Date().timeIntervalSince(start)))s)"
            guard let json = try await fetchSession(sessionID: sid, apiKey: apiKey),
                  let answers = Self.batchAnalyses(json, baseline: baseline, after: messageBaseline) else { continue }
            for (offset, index) in missing.enumerated() where offset < answers.count {
                guard let answer = answers[offset], let key = keys[index] else { continue }
                results[index] = answer
                localCache[key] = answer
                remember(answer, channel: channel, fromCache: false)
            }
            saveCache()
            sessionStates[channel.rawValue] = "prête"
            progressLabel = "Analyse Devin terminée ✓"
            return results
        }
        throw DevinCardAPIError.timeoutWaitingForDevin
    }

    /// Polling is free (GET): every second while Devin usually answers, then every 2.5 s.
    nonisolated static func pollPause(since start: Date) async throws {
        let fast = Date().timeIntervalSince(start) < 40
        try await Task.sleep(nanoseconds: fast ? 1_000_000_000 : 2_500_000_000)
    }

    func sessionBaseline(sessionID: String, apiKey: String) async -> (String?, Int) {
        guard let snapshot = (try? await fetchSession(sessionID: sessionID, apiKey: apiKey)) ?? nil else { return (nil, 0) }
        return (Self.structuredSignature(snapshot), Self.messageCount(snapshot))
    }

    nonisolated static func batchAnalyses(_ json: [String: Any], baseline: String?, after index: Int) -> [SuperAICardAnalysis?]? {
        func cards(_ object: [String: Any]) -> [SuperAICardAnalysis?]? {
            (object["cards"] as? [Any])?.map { ($0 as? [String: Any]).flatMap(analysis(from:)) }
        }
        if let signature = structuredSignature(json), signature != baseline,
           let structured = json["structured_output"] as? [String: Any], let found = cards(structured) {
            return found
        }
        guard let messages = json["messages"] as? [[String: Any]], messages.count > index else { return nil }
        for message in messages[index...].reversed() where ((message["type"] as? String) ?? "").contains("devin") {
            let text = (message["message"] as? String) ?? ""
            guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end,
                  let data = String(text[start...end]).data(using: .utf8),
                  let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let found = cards(object) else { continue }
            return found
        }
        return nil
    }

    // MARK: - Devin REST API v1 Calls

    func uploadAttachment(jpegData: Data, apiKey: String, filename: String = "card.jpg") async throws -> String {
        let boundary = "PVBoundary-\(UUID().uuidString)"
        var req = URLRequest(url: URL(string: "https://api.devin.ai/v1/attachments")!)
        req.httpMethod = "POST"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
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

    func sendMessage(sessionID: String, message: String, apiKey: String) async throws {
        guard let url = URL(string: "https://api.devin.ai/v1/sessions/\(sessionID)/message") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["message": message])

        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)
    }

    func fetchSession(sessionID: String, apiKey: String) async throws -> [String: Any]? {
        guard let url = URL(string: "https://api.devin.ai/v1/sessions/\(sessionID)") else { return nil }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    nonisolated static func structuredSignature(_ json: [String: Any]) -> String? {
        guard let structured = json["structured_output"] as? [String: Any],
              let data = try? JSONSerialization.data(withJSONObject: structured, options: [.sortedKeys]) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Reads the answer from structured_output, or from the JSON Devin wrote in the chat when the tool is unavailable.
    private func fetchStructuredOutputIfReady(sessionID: String, apiKey: String, baseline: String?, messageBaseline: Int) async throws -> SuperAICardAnalysis? {
        guard let json = try await fetchSession(sessionID: sessionID, apiKey: apiKey) else { return nil }
        if let signature = Self.structuredSignature(json), signature != baseline,
           let structured = json["structured_output"] as? [String: Any],
           let analysis = Self.analysis(from: structured) {
            return analysis
        }
        return Self.analysisFromMessages(json, after: messageBaseline)
    }

    nonisolated static func messageCount(_ json: [String: Any]) -> Int {
        (json["messages"] as? [[String: Any]])?.count ?? 0
    }

    nonisolated static func analysisFromMessages(_ json: [String: Any], after index: Int) -> SuperAICardAnalysis? {
        guard let messages = json["messages"] as? [[String: Any]], messages.count > index else { return nil }
        for message in messages[index...].reversed() {
            let type = (message["type"] as? String) ?? ""
            guard type.contains("devin") else { continue }
            if let analysis = parseAnalysisJSON(in: (message["message"] as? String) ?? "") {
                return analysis
            }
        }
        return nil
    }

    nonisolated static func parseAnalysisJSON(in text: String) -> SuperAICardAnalysis? {
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end,
              let data = String(text[start...end]).data(using: .utf8) else { return nil }
        let parsed: Any
        do {
            parsed = try JSONSerialization.jsonObject(with: data)
        } catch {
            return nil
        }
        guard let object = parsed as? [String: Any] else { return nil }
        return analysis(from: object)
    }

    nonisolated static func analysis(from object: [String: Any]) -> SuperAICardAnalysis? {
        func string(_ keys: String...) -> String {
            for key in keys {
                if let value = object[key] as? String, !value.isEmpty { return value }
                if let value = object[key] as? NSNumber { return value.stringValue }
            }
            return ""
        }
        let name = string("cardName", "name", "nom")
        guard !name.isEmpty else { return nil }
        let rawPrice = object["estimatedMarketEUR"] ?? object["priceEur"] ?? object["prix"]
        let price: Double = (rawPrice as? NSNumber)?.doubleValue
            ?? Double(((rawPrice as? String) ?? "").replacingOccurrences(of: ",", with: ".").filter { "0123456789.".contains($0) })
            ?? 0
        if let number = rawPrice as? NSNumber, number.doubleValue < 0 { return nil }
        guard price < 100_000 else { return nil }
        guard let language = normalizedLanguage(string("language", "langue")) else { return nil }
        let condition = string("conditionGrade", "condition", "etat")
        let image = string("cardImageURL", "imageUrl", "imageURL")
        return SuperAICardAnalysis(
            cardName: name,
            setName: string("setName", "serie", "série", "set"),
            cardNumber: string("cardNumber", "number", "numero"),
            language: language,
            rarity: string("rarity", "rarete", "rareté"),
            conditionGrade: condition.isEmpty ? "NM" : condition,
            centeringNote: string("centeringNote"),
            defectsNote: string("defectsNote", "defauts", "défauts"),
            estimatedMarketEUR: max(0, price),
            authenticityNote: string("authenticityNote"),
            viralTikTokHook: string("viralTikTokHook"),
            listingTitleSEO: string("listingTitleSEO"),
            cardImageURL: image.isEmpty ? nil : image,
            priceSource: string("priceSource", "source", "sourcePrix").isEmpty ? nil : string("priceSource", "source", "sourcePrix")
        )
    }

    private func remember(_ result: SuperAICardAnalysis, channel: DevinCardChannel, fromCache: Bool) {
        recentResults.insert(DevinResultRecord(channel: channel.rawValue, result: result, fromCache: fromCache), at: 0)
        if recentResults.count > 50 { recentResults.removeLast(recentResults.count - 50) }
        DevinResultRecord.save(recentResults)
    }

    /// FR / JP only: anything else (KR, EN…) is rejected instead of being added to stock.
    nonisolated static func normalizedLanguage(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if value.isEmpty || ["FR", "FRA", "FRANÇAIS", "FRANCAIS", "FRENCH"].contains(value) { return "FR" }
        if ["JP", "JA", "JPN", "JAPONAIS", "JAPANESE", "日本語"].contains(value) { return "JP" }
        return nil
    }

    nonisolated static func humanState(_ raw: String) -> String {
        let s = raw.lowercased()
        if s.contains("suspend") { return "en veille" }
        if s.contains("finished") || s.contains("expired") || s.contains("stopped") { return "terminée" }
        return "prête"
    }

    /// Reads every session status (GET only, 0 ACU) for the scanner indicator.
    func refreshSessionStates() async {
        let apiKey = (await KeychainManager.shared.readString(for: .devinAPIKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else { return }
        for channel in DevinCardChannel.allCases {
            do {
                let json = try await fetchSession(sessionID: sessionID(for: channel), apiKey: apiKey)
                let raw = (json?["status_enum"] as? String) ?? (json?["status"] as? String) ?? ""
                sessionStates[channel.rawValue] = Self.humanState(raw)
            } catch {
                sessionStates[channel.rawValue] = "erreur"
            }
        }
    }

    /// Sends a one-word message so a sleeping session is awake before the first scan (uses a few credits).
    func wakeSession(_ channel: DevinCardChannel) async throws {
        let apiKey = (await KeychainManager.shared.readString(for: .devinAPIKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else { throw DevinCardAPIError.missingAPIKey }
        sessionStates[channel.rawValue] = "réveil…"
        try await sendMessage(sessionID: sessionID(for: channel), message: "Réveil KARDS : réponds seulement OK puis attends.", apiKey: apiKey)
    }

    /// Creates a new session for a channel whose session is gone, and stores its ID (pv.devin.channelSessionMap.v1).
    func recreateSession(for channel: DevinCardChannel) async throws {
        let apiKey = (await KeychainManager.shared.readString(for: .devinAPIKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else { throw DevinCardAPIError.missingAPIKey }
        guard let url = URL(string: "https://api.devin.ai/v1/sessions") else { return }
        let prompt = """
        Tu es la session KARDS « \(channel.rawValue) ». Pour chaque photo reçue, identifie la carte ou le produit et donne sa cote EUR. \
        Réponds UNIQUEMENT par un objet JSON {"cardName","setName","cardNumber","language","rarity","estimatedMarketEUR","cardImageURL"}, \
        sans texte ni recommandation, puis attends le message suivant. Pour l'instant réponds seulement OK.
        """
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "prompt": prompt,
            "title": "KARDS · \(channel.rawValue)",
            "idempotent": false
        ])
        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let newID = json?["session_id"] as? String, !newID.isEmpty else {
            throw DevinCardAPIError.httpError(0, "Réponse sans session_id")
        }
        setCustomSessionID(newID, for: channel)
        failedChannels.remove(channel)
        sessionStates[channel.rawValue] = "prête"
    }

    /// Checks the API key and every FR/JP session (or the Bot) the scanner will use.
    func testSessions() async -> [String] {
        let apiKey = (await KeychainManager.shared.readString(for: .devinAPIKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else { return ["✗ Clé API Devin manquante"] }
        var lines: [String] = []
        var checked: Set<String> = []
        for channel in DevinCardChannel.allCases {
            let sid = sessionID(for: channel)
            guard checked.insert(sid).inserted else { continue }
            do {
                let json = try await fetchSession(sessionID: sid, apiKey: apiKey)
                let status = (json?["status_enum"] as? String) ?? (json?["status"] as? String) ?? "ok"
                let state = Self.humanState(status)
                sessionStates[channel.rawValue] = state
                if state == "terminée" {
                    failedChannels.insert(channel)
                    lines.append("✗ \(channel.rawValue) : session terminée")
                } else {
                    failedChannels.remove(channel)
                    lines.append("✓ \(channel.rawValue) : \(state)")
                }
            } catch {
                if case DevinCardAPIError.httpError(404, _) = error { failedChannels.insert(channel) }
                sessionStates[channel.rawValue] = "erreur"
                lines.append("✗ \(channel.rawValue) : \(error.localizedDescription)")
            }
        }
        return lines
    }

    func validateHTTP(_ response: URLResponse, data: Data) throws {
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

    /// Reuses a previous Devin result when the OCR already shows the same name and number.
    func cachedCard(matchingOCR hint: String) -> SuperAICardAnalysis? {
        let text = hint.lowercased()
        guard text.count >= 4 else { return nil }
        return localCache.values.first { card in
            let number = card.cardNumber.lowercased().trimmingCharacters(in: .whitespaces)
            let name = card.cardName.lowercased().trimmingCharacters(in: .whitespaces)
            return number.count >= 2 && name.count >= 3 && text.contains(number) && text.contains(name)
        }
    }

    private func saveCache() {
        if let d = try? JSONEncoder().encode(localCache) {
            try? d.write(to: cacheFileURL, options: .atomic)
        }
    }
}
