import Foundation

actor APIClient {
    static let shared = APIClient()

    private let session: URLSession
    private let decoder: JSONDecoder

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        config.waitsForConnectivity = false
        self.session = URLSession(configuration: config)
        self.decoder = JSONDecoder()
    }

    func fetch<T: Decodable & Sendable>(
        urlString: String,
        headers: [String: String] = [:],
        maxRetries: Int = 2
    ) async throws -> T {
        guard let url = URL(string: urlString) else {
            throw AppError.invalidURL(urlString)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        for (k, v) in headers {
            request.setValue(v, forHTTPHeaderField: k)
        }

        var attempt = 0
        var lastError: Error = AppError.networkUnavailable

        while attempt <= maxRetries {
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    throw AppError.networkUnavailable
                }
                if (200...299).contains(http.statusCode) {
                    do {
                        return try decoder.decode(T.self, from: data)
                    } catch {
                        throw AppError.decodingFailed(error.localizedDescription)
                    }
                }
                if http.statusCode == 429 || http.statusCode >= 500 {
                    lastError = AppError.httpError(
                        statusCode: http.statusCode,
                        message: HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
                    )
                } else {
                    throw AppError.httpError(
                        statusCode: http.statusCode,
                        message: HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
                    )
                }
            } catch let error as AppError {
                if case .decodingFailed = error { throw error }
                if case .httpError(let code, _) = error, code < 500, code != 429 { throw error }
                lastError = error
            } catch {
                lastError = error
            }

            attempt += 1
            if attempt <= maxRetries {
                let delayNs = UInt64(pow(2.0, Double(attempt)) * 300_000_000)
                try? await Task.sleep(nanoseconds: delayNs)
            }
        }

        throw lastError
    }
}
