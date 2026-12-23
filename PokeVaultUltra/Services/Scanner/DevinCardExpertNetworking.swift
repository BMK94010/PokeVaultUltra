import Foundation

enum DevinCardExpertNetworking {
    static let baseURL = "https://api.devin.ai/v1"

    /// Normalizes a user-entered session ID, URL, or bare 32-char hex into the API format (`devin-<hex>` or `bot-<id>`).
    static func normalizeAPISessionID(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = s.range(of: "/sessions/") {
            s = String(s[range.upperBound...]).split(separator: "/").first.map(String.init) ?? s
        }
        if let q = s.firstIndex(of: "?") { s = String(s[..<q]) }
        if s.isEmpty || s.hasPrefix("bot-") || s.hasPrefix("devin-") { return s }
        return "devin-\(s)"
    }

    /// Strips `devin-` for the web browser URL `https://app.devin.ai/sessions/<hex>`.
    static func webSessionURL(for rawID: String) -> String {
        let normalized = normalizeAPISessionID(rawID)
        let webID = normalized.hasPrefix("devin-") ? String(normalized.dropFirst(6)) : normalized
        return "https://app.devin.ai/sessions/\(webID)"
    }

    /// Builds a valid RFC-7578 multipart/form-data payload for `POST /v1/attachments`.
    static func buildMultipartJPEG(jpegData: Data, boundary: String, filename: String = "card.jpg") -> Data {
        var body = Data()
        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n".utf8))
        body.append(Data("Content-Type: image/jpeg\r\n\r\n".utf8))
        body.append(jpegData)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        return body
    }

    /// Parses all Devin `/v1/attachments` response formats: JSON string, JSON object (`url`/`attachment_url`), or raw URL.
    static func parseAttachmentURL(from data: Data) -> String? {
        if let decoded = try? JSONDecoder().decode(String.self, from: data) {
            let trimmed = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("http") { return trimmed }
        }
        if let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            for key in ["url", "attachment_url", "file_url", "link"] {
                if let val = dict[key] as? String {
                    let trimmed = val.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.hasPrefix("http") { return trimmed }
                }
            }
        }
        let raw = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: CharacterSet(charactersIn: "\" \n\r")) ?? ""
        return raw.hasPrefix("http") ? raw : nil
    }

    static func uploadAttachment(jpegData: Data, apiKey: String) async throws -> String {
        guard let url = URL(string: "\(baseURL)/attachments") else {
            throw DevinCardAPIError.invalidAttachmentResponse
        }
        let boundary = "PVBoundary-\(UUID().uuidString)"
        let body = buildMultipartJPEG(jpegData: jpegData, boundary: boundary)

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.setValue("\(body.count)", forHTTPHeaderField: "Content-Length")
        req.httpBody = body

        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)
        guard let parsed = parseAttachmentURL(from: data) else {
            throw DevinCardAPIError.invalidAttachmentResponse
        }
        return parsed
    }

    /// Sends a message to an existing session; if the session is expired/invalid (400/404/409/410),
    /// creates a fresh Devin session automatically and returns the active session ID.
    static func sendOrCreateSession(
        preferredSessionID: String,
        message: String,
        apiKey: String
    ) async throws -> String {
        let apiID = normalizeAPISessionID(preferredSessionID)
        if !apiID.isEmpty, let url = URL(string: "\(baseURL)/sessions/\(apiID)/message") {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 25
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            req.httpBody = try JSONSerialization.data(withJSONObject: ["message": message])

            let (data, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                return apiID
            }
            if let http = resp as? HTTPURLResponse, ![400, 404, 409, 410].contains(http.statusCode) {
                try validateHTTP(resp, data: data)
            }
        }
        return try await createFreshSession(prompt: message, apiKey: apiKey)
    }

    static func createFreshSession(prompt: String, apiKey: String) async throws -> String {
        guard let url = URL(string: "\(baseURL)/sessions") else {
            throw DevinCardAPIError.invalidAttachmentResponse
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 25
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["prompt": prompt, "idempotent": false])

        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let sid = (json["session_id"] as? String) ?? (json["id"] as? String), !sid.isEmpty {
            return normalizeAPISessionID(sid)
        }
        throw DevinCardAPIError.invalidAttachmentResponse
    }

    static func fetchStructuredOutputIfReady(sessionID: String, apiKey: String) async throws -> SuperAICardAnalysis? {
        let apiID = normalizeAPISessionID(sessionID)
        guard let url = URL(string: "\(baseURL)/sessions/\(apiID)") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 20
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let status = (json["status_enum"] as? String) ?? (json["status"] as? String) ?? ""
        guard ["blocked", "finished", "waiting_for_user"].contains(status) else { return nil }
        guard let structured = json["structured_output"] as? [String: Any],
              let sData = try? JSONSerialization.data(withJSONObject: structured) else {
            return nil
        }
        return try? JSONDecoder().decode(SuperAICardAnalysis.self, from: sData)
    }

    private static func validateHTTP(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200...299).contains(http.statusCode) else {
            let txt = String(data: data.prefix(240), encoding: .utf8) ?? ""
            throw DevinCardAPIError.httpError(http.statusCode, txt)
        }
    }
}
