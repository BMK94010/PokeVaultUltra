import Foundation

extension DevinBridgeManager {
    func loadCredentials() async -> (baseURL: String, apiKey: String, hmacSecret: String) {
        let url = (await KeychainManager.shared.readString(for: .devinBridgeBaseURL) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let key = (await KeychainManager.shared.readString(for: .devinBridgeAPIKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let hmac = (await KeychainManager.shared.readString(for: .devinBridgeHMACSecret) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (url, key, hmac)
    }

    func saveCredentials(baseURL: String, apiKey: String, hmacSecret: String) async throws {
        try await KeychainManager.shared.save(baseURL.trimmingCharacters(in: .whitespacesAndNewlines), for: .devinBridgeBaseURL)
        try await KeychainManager.shared.save(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), for: .devinBridgeAPIKey)
        try await KeychainManager.shared.save(hmacSecret.trimmingCharacters(in: .whitespacesAndNewlines), for: .devinBridgeHMACSecret)
    }

    func ping() async throws -> Int {
        let creds = await loadCredentials()
        guard !creds.baseURL.isEmpty, !creds.apiKey.isEmpty,
              let url = URL(string: "\(creds.baseURL)/v1/ping") else {
            throw AppError.validationFailed("Configure l'URL du Bridge et ta X-API-Key.")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue(creds.apiKey, forHTTPHeaderField: "X-API-Key")

        let start = Date()
        let (_, response) = try await session.data(for: req)
        let latencyMs = max(1, Int(Date().timeIntervalSince(start) * 1000))
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw AppError.httpError(statusCode: code, message: "Bridge Ping")
        }
        updateState(.connected(latencyMs: latencyMs))
        return latencyMs
    }

    func registerDevice(deviceId: String, apnsToken: String, appVersion: String) async {
        let creds = await loadCredentials()
        guard !creds.baseURL.isEmpty, !creds.apiKey.isEmpty,
              let url = URL(string: "\(creds.baseURL)/v1/devices/register") else { return }

        let body = BridgeDeviceRegisterBody(
            deviceId: deviceId,
            apnsToken: apnsToken,
            environment: "production",
            appVersion: appVersion
        )
        guard let data = try? JSONEncoder().encode(body) else { return }
        let req = DevinBridgeRequestSigner.makeSignedPost(url: url, body: data, apiKey: creds.apiKey, hmacSecret: creds.hmacSecret)
        _ = try? await session.data(for: req)
    }

    func submitTurboScan(_ body: BridgeTurboSearchBody) async throws {
        let creds = await loadCredentials()
        guard !creds.baseURL.isEmpty, !creds.apiKey.isEmpty,
              let url = URL(string: "\(creds.baseURL)/v1/search/turbo") else {
            throw AppError.validationFailed("Bridge non configuré.")
        }
        let data = try JSONEncoder().encode(body)
        let req = DevinBridgeRequestSigner.makeSignedPost(url: url, body: data, apiKey: creds.apiKey, hmacSecret: creds.hmacSecret)
        let (_, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw AppError.httpError(statusCode: code, message: "Turbo Scan")
        }
    }

    func requeueJob(jobId: String, category: SessionCategory) async {
        let creds = await loadCredentials()
        guard !creds.baseURL.isEmpty, !creds.apiKey.isEmpty,
              let url = URL(string: "\(creds.baseURL)/v1/queue/requeue") else { return }
        let body = BridgeRequeueBody(jobId: jobId, sessionCategory: category, reason: "user_swipe_requeue")
        guard let data = try? JSONEncoder().encode(body) else { return }
        let req = DevinBridgeRequestSigner.makeSignedPost(url: url, body: data, apiKey: creds.apiKey, hmacSecret: creds.hmacSecret)
        _ = try? await session.data(for: req)
    }
}
