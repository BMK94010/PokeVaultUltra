import Foundation

extension DevinCardExpertService {
    /// Sends the pages of Vinted delivery slips to the dedicated « Bordereaux » session and returns one label box per page.
    func requestLabelBoxes(pageJPEGs: [Data]) async throws -> [DevinLabelBox?] {
        let apiKey = (await KeychainManager.shared.readString(for: .devinAPIKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else { throw DevinCardAPIError.missingAPIKey }
        isRunning = true
        defer { isRunning = false }

        progressLabel = "Envoi de \(pageJPEGs.count) page(s) à Devin…"
        var urls: [String] = []
        for (index, data) in pageJPEGs.enumerated() {
            urls.append(try await uploadAttachment(jpegData: data, apiKey: apiKey, filename: "bordereau-\(index + 1).jpg"))
        }

        var sessionID = try await labelSessionID(apiKey: apiKey)
        var (baseline, messageBaseline) = await sessionBaseline(sessionID: sessionID, apiKey: apiKey)
        do {
            try await sendMessage(sessionID: sessionID, message: DevinLabelCropPlan.message(attachmentURLs: urls), apiKey: apiKey)
        } catch DevinCardAPIError.httpError(let code, _) where [400, 404, 410].contains(code) {
            // The stored session is gone: open a new one once.
            sessionID = try await labelSessionID(apiKey: apiKey, forceNew: true)
            (baseline, messageBaseline) = (nil, 0)
            try await sendMessage(sessionID: sessionID, message: DevinLabelCropPlan.message(attachmentURLs: urls), apiKey: apiKey)
        }
        DevinUsageCounter.recordSentMessage()
        lastSessionURL = "https://app.devin.ai/sessions/\(sessionID)"

        let start = Date()
        while Date().timeIntervalSince(start) < max(QoLPreferences.devinTimeoutSeconds, 120) {
            try await Self.pollPause(since: start)
            progressLabel = "Devin découpe les bordereaux… (\(Int(Date().timeIntervalSince(start)))s)"
            guard let json = try await fetchSession(sessionID: sessionID, apiKey: apiKey),
                  let boxes = DevinLabelCropPlan.boxes(inSession: json, baseline: baseline, after: messageBaseline,
                                                       expected: pageJPEGs.count) else { continue }
            progressLabel = "Découpe Devin terminée ✓"
            return boxes
        }
        throw DevinCardAPIError.timeoutWaitingForDevin
    }

    private func labelSessionID(apiKey: String, forceNew: Bool = false) async throws -> String {
        if !forceNew {
            let stored = UserDefaults.standard.string(forKey: DevinLabelCropPlan.sessionKey) ?? ""
            return stored.isEmpty ? DevinLabelCropPlan.defaultSessionID : stored
        }
        guard let url = URL(string: "https://api.devin.ai/v1/sessions") else { throw DevinCardAPIError.httpError(0, "URL invalide") }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "prompt": DevinLabelCropPlan.sessionPrompt, "title": "KARDS · Bordereaux", "idempotent": false,
        ])
        let (data, response) = try await URLSession.shared.data(for: request)
        try validateHTTP(response, data: data)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sessionID = json["session_id"] as? String, !sessionID.isEmpty else {
            throw DevinCardAPIError.httpError(0, "Réponse sans session_id")
        }
        let clean = sessionID.replacingOccurrences(of: "devin-", with: "")
        UserDefaults.standard.set(clean, forKey: DevinLabelCropPlan.sessionKey)
        return clean
    }
}
