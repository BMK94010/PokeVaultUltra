import Foundation
import UIKit

// MARK: - Real Multimodal Vision AI Engine (Google Gemini 2.5 Flash FREE / OpenAI GPT-4o / OpenRouter · v7.3)

enum SuperAIProvider: String, CaseIterable, Identifiable, Codable, Sendable {
    case geminiFree = "Gemini 2.5 Flash (Gratuit)"
    case openAI = "OpenAI GPT-4o"
    case openRouter = "OpenRouter (Claude / Gemini Pro)"

    var id: String { rawValue }
}

struct SuperAICardAnalysis: Codable, Equatable, Sendable {
    var cardName: String
    var setName: String
    var cardNumber: String
    var language: String
    var rarity: String
    var conditionGrade: String
    var centeringNote: String
    var defectsNote: String
    var estimatedMarketEUR: Double
    var authenticityNote: String
    var viralTikTokHook: String
    var listingTitleSEO: String
    var cardImageURL: String? = nil
}

enum SuperAIError: LocalizedError {
    case missingAPIKey
    case imageEncodingFailed
    case httpError(Int, String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .missingAPIKey: return "Ajoute ta clé API gratuite (ex : Google AI Studio Gemini) dans les réglages IA ci-dessus."
        case .imageEncodingFailed: return "Impossible d'encoder la photo."
        case .httpError(let code, let body): return "Erreur IA (\(code)) : \(body)"
        case .invalidResponse: return "Réponse IA illisible — réessaie avec une photo bien éclairée."
        }
    }
}

@MainActor
final class SuperVisionAIService: ObservableObject {
    static let shared = SuperVisionAIService()

    @Published var provider: SuperAIProvider = .geminiFree
    @Published var hasSavedKey: Bool = false
    @Published var isAnalyzing: Bool = false
    @Published var lastResult: SuperAICardAnalysis? = nil
    @Published var lastError: String? = nil

    private let providerKey = "pv.superai.provider.v1"

    private init() {
        if let raw = UserDefaults.standard.string(forKey: providerKey),
           let p = SuperAIProvider(rawValue: raw) {
            provider = p
        }
        Task { await refreshKeyStatus() }
    }

    func setProvider(_ newProvider: SuperAIProvider) {
        provider = newProvider
        UserDefaults.standard.set(newProvider.rawValue, forKey: providerKey)
    }

    func saveAPIKey(_ key: String) async {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        try? await KeychainManager.shared.save(trimmed, for: .aiVisionAPIKey)
        hasSavedKey = !trimmed.isEmpty
    }

    func refreshKeyStatus() async {
        let k = await KeychainManager.shared.readString(for: .aiVisionAPIKey) ?? ""
        hasSavedKey = !k.isEmpty
    }

    func analyzeCard(image: UIImage) async throws -> SuperAICardAnalysis {
        let apiKey = (await KeychainManager.shared.readString(for: .aiVisionAPIKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else { throw SuperAIError.missingAPIKey }

        guard let jpegData = image.jpegData(compressionQuality: 0.78) else {
            throw SuperAIError.imageEncodingFailed
        }
        let base64 = jpegData.base64EncodedString()

        isAnalyzing = true
        lastError = nil
        defer { isAnalyzing = false }

        let systemPrompt = """
        Tu es un expert mondial Pokémon TCG (FR, EN, JP, KR) et gradeur professionnel PSA/PCA.
        Analyse cette photo de carte Pokémon et réponds STRICTEMENT en JSON valide (sans markdown) avec exactement ces clés :
        {"cardName":"","setName":"","cardNumber":"","language":"FR|EN|JP|KR","rarity":"","conditionGrade":"MT|NM|EX|GD|LP|PL|PO","centeringNote":"","defectsNote":"","estimatedMarketEUR":0.0,"authenticityNote":"","viralTikTokHook":"","listingTitleSEO":""}
        """

        let rawText: String
        switch provider {
        case .geminiFree:
            rawText = try await callGemini(apiKey: apiKey, prompt: systemPrompt, base64JPEG: base64)
        case .openAI:
            rawText = try await callOpenAICompatible(
                endpoint: "https://api.openai.com/v1/chat/completions",
                model: "gpt-4o-mini",
                apiKey: apiKey,
                prompt: systemPrompt,
                base64JPEG: base64
            )
        case .openRouter:
            rawText = try await callOpenAICompatible(
                endpoint: "https://openrouter.ai/api/v1/chat/completions",
                model: "google/gemini-2.5-flash",
                apiKey: apiKey,
                prompt: systemPrompt,
                base64JPEG: base64
            )
        }

        let cleaned = extractJSONObject(from: rawText)
        guard let data = cleaned.data(using: .utf8),
              let parsed = try? JSONDecoder().decode(SuperAICardAnalysis.self, from: data) else {
            throw SuperAIError.invalidResponse
        }
        lastResult = parsed
        return parsed
    }

    private func callGemini(apiKey: String, prompt: String, base64JPEG: String) async throws -> String {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=\(apiKey)") else {
            throw SuperAIError.invalidResponse
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "contents": [[
                "parts": [
                    ["text": prompt],
                    ["inline_data": ["mime_type": "image/jpeg", "data": base64JPEG]]
                ]
            ]],
            "generationConfig": [
                "temperature": 0.15,
                "responseMimeType": "application/json"
            ]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw SuperAIError.httpError(http.statusCode, String(data: data.prefix(240), encoding: .utf8) ?? "")
        }

        struct GeminiResp: Decodable {
            struct Candidate: Decodable {
                struct Content: Decodable {
                    struct Part: Decodable { let text: String? }
                    let parts: [Part]
                }
                let content: Content
            }
            let candidates: [Candidate]?
        }
        let decoded = try JSONDecoder().decode(GeminiResp.self, from: data)
        guard let text = decoded.candidates?.first?.content.parts.first?.text else {
            throw SuperAIError.invalidResponse
        }
        return text
    }

    private func callOpenAICompatible(
        endpoint: String,
        model: String,
        apiKey: String,
        prompt: String,
        base64JPEG: String
    ) async throws -> String {
        guard let url = URL(string: endpoint) else { throw SuperAIError.invalidResponse }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "model": model,
            "temperature": 0.15,
            "messages": [[
                "role": "user",
                "content": [
                    ["type": "text", "text": prompt],
                    ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(base64JPEG)"]]
                ]
            ]]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw SuperAIError.httpError(http.statusCode, String(data: data.prefix(240), encoding: .utf8) ?? "")
        }

        struct OAIResp: Decodable {
            struct Choice: Decodable {
                struct Msg: Decodable { let content: String? }
                let message: Msg
            }
            let choices: [Choice]?
        }
        let decoded = try JSONDecoder().decode(OAIResp.self, from: data)
        guard let text = decoded.choices?.first?.message.content else {
            throw SuperAIError.invalidResponse
        }
        return text
    }

    private func extractJSONObject(from raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = trimmed.firstIndex(of: "{"), let end = trimmed.lastIndex(of: "}") {
            return String(trimmed[start...end])
        }
        return trimmed
    }
}
