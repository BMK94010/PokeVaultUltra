import Foundation
import CoreGraphics
import UIKit

enum AIVisionProvider: String, CaseIterable, Identifiable, Sendable {
    case gemini = "gemini"
    case openai = "openai"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .gemini: return "Gemini 2.5 Flash (Gratuit · AI Studio)"
        case .openai: return "OpenAI GPT-4o-mini Vision"
        }
    }

    var shortLabel: String {
        switch self {
        case .gemini: return "Gemini IA"
        case .openai: return "OpenAI IA"
        }
    }
}

struct AIVisionCardIdentification: Codable, Sendable {
    let nameFR: String?
    let nameEN: String?
    let cardNumber: String?
    let setCode: String?
    let setName: String?
    let rarity: String?
    let language: String?
    let finish: String?
    let estimatedCondition: String?
}

/// Optional Cloud AI Vision Booster (Gemini 2.5 Flash free tier OR OpenAI GPT-4o-mini Vision).
/// API key is stored securely in iOS Keychain by the user; zero hardcoded keys.
actor AIScannerVisionService {
    static let shared = AIScannerVisionService()

    private static let providerDefaultsKey = "pv.ai.vision.provider"
    private static let hasKeyFlagDefaultsKey = "pv.ai.vision.hasKey"

    nonisolated static var selectedProvider: AIVisionProvider {
        get {
            let raw = UserDefaults.standard.string(forKey: providerDefaultsKey) ?? AIVisionProvider.gemini.rawValue
            return AIVisionProvider(rawValue: raw) ?? .gemini
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: providerDefaultsKey)
        }
    }

    nonisolated static var hasAPIKey: Bool {
        UserDefaults.standard.bool(forKey: hasKeyFlagDefaultsKey)
    }

    func saveAPIKey(_ key: String) async {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            await KeychainManager.shared.delete(for: .aiVisionAPIKey)
            UserDefaults.standard.set(false, forKey: Self.hasKeyFlagDefaultsKey)
        } else {
            try? await KeychainManager.shared.save(trimmed, for: .aiVisionAPIKey)
            UserDefaults.standard.set(true, forKey: Self.hasKeyFlagDefaultsKey)
        }
    }

    func loadAPIKey() async -> String? {
        await KeychainManager.shared.readString(for: .aiVisionAPIKey)
    }

    func identifyCard(from cgImage: CGImage) async throws -> AIVisionCardIdentification {
        guard let apiKey = await loadAPIKey(), !apiKey.isEmpty else {
            throw NSError(domain: "AIScannerVision", code: 401, userInfo: [NSLocalizedDescriptionKey: "Aucune clé API IA configurée."])
        }

        // Resize to max 768px & JPEG 0.78 for fast (< 1.2s) upload with crisp card number readability
        let uiImage = UIImage(cgImage: cgImage)
        let jpegData = Self.compressForVision(uiImage, maxDimension: 768)
        let base64 = jpegData.base64EncodedString()

        let prompt = """
        Tu es un expert mondial des cartes Pokémon TCG (30ᵉ Anniversaire 30th / 30th-c, Méga-Évolution, Écarlate et Violet, Soleil et Lune, XY, Noir et Blanc).
        Identifie précisément la carte Pokémon sur cette image.
        Réponds UNIQUEMENT en JSON strict (sans markdown, sans texte autour) avec les clés exactes :
        {
          "nameFR": "Nom français exact de la carte (ex: Dracaufeu ex, Pikachu, Noctali GX)",
          "nameEN": "Nom anglais exact",
          "cardNumber": "Numéro exact imprimé en bas (ex: 199/165, 215/203, SVP085)",
          "setCode": "Code d'extension 3-4 lettres si visible (ex: MEW, SVI, PRE, ME6)",
          "setName": "Nom de l'extension en français",
          "rarity": "Rareté (ex: Illustration spéciale rare, Illustration rare, Ultra Rare, Hyper rare, Double rare, Promo)",
          "language": "FR ou EN ou JP ou KR",
          "finish": "normal ou reverse ou holo ou fullArt ou sar ou ar",
          "estimatedCondition": "NM ou EX ou GD ou LP"
        }
        """

        let rawJSONText: String
        switch Self.selectedProvider {
        case .gemini:
            rawJSONText = try await callGemini(apiKey: apiKey, base64JPEG: base64, prompt: prompt)
        case .openai:
            rawJSONText = try await callOpenAI(apiKey: apiKey, base64JPEG: base64, prompt: prompt)
        }

        let cleaned = Self.extractJSONObject(from: rawJSONText)
        guard let jsonData = cleaned.data(using: .utf8) else {
            throw NSError(domain: "AIScannerVision", code: 422, userInfo: [NSLocalizedDescriptionKey: "Réponse IA illisible."])
        }
        return try JSONDecoder().decode(AIVisionCardIdentification.self, from: jsonData)
    }

    private func callGemini(apiKey: String, base64JPEG: String, prompt: String) async throws -> String {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=\(apiKey)") else {
            throw URLError(.badURL)
        }
        let payload: [String: Any] = [
            "contents": [[
                "parts": [
                    ["text": prompt],
                    ["inline_data": ["mime_type": "image/jpeg", "data": base64JPEG]]
                ]
            ]],
            "generationConfig": [
                "temperature": 0.1,
                "responseMimeType": "application/json"
            ]
        ]
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 18
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(domain: "GeminiAPI", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Gemini HTTP \(http.statusCode)"])
        }
        let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let candidates = obj?["candidates"] as? [[String: Any]]
        let content = candidates?.first?["content"] as? [String: Any]
        let parts = content?["parts"] as? [[String: Any]]
        guard let text = parts?.first?["text"] as? String else {
            throw NSError(domain: "GeminiAPI", code: 422, userInfo: [NSLocalizedDescriptionKey: "Réponse Gemini vide."])
        }
        return text
    }

    private func callOpenAI(apiKey: String, base64JPEG: String, prompt: String) async throws -> String {
        guard let url = URL(string: "https://api.openai.com/v1/chat/completions") else {
            throw URLError(.badURL)
        }
        let payload: [String: Any] = [
            "model": "gpt-4o-mini",
            "temperature": 0.1,
            "response_format": ["type": "json_object"],
            "messages": [[
                "role": "user",
                "content": [
                    ["type": "text", "text": prompt],
                    ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(base64JPEG)"]]
                ]
            ]]
        ]
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 18
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(domain: "OpenAIAPI", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "OpenAI HTTP \(http.statusCode)"])
        }
        let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let choices = obj?["choices"] as? [[String: Any]]
        let message = choices?.first?["message"] as? [String: Any]
        guard let text = message?["content"] as? String else {
            throw NSError(domain: "OpenAIAPI", code: 422, userInfo: [NSLocalizedDescriptionKey: "Réponse OpenAI vide."])
        }
        return text
    }

    private static func compressForVision(_ image: UIImage, maxDimension: CGFloat) -> Data {
        let size = image.size
        let maxSide = max(size.width, size.height)
        guard maxSide > maxDimension, maxSide > 0 else {
            return image.jpegData(compressionQuality: 0.78) ?? Data()
        }
        let scale = maxDimension / maxSide
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
        return resized.jpegData(compressionQuality: 0.78) ?? Data()
    }

    static func extractJSONObject(from raw: String) -> String {
        guard let start = raw.firstIndex(of: "{"),
              let end = raw.lastIndex(of: "}") else {
            return raw
        }
        return String(raw[start...end])
    }
}
