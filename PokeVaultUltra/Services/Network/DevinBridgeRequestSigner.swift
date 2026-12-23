import Foundation
import CryptoKit

enum DevinBridgeRequestSigner {
    static func makeSignedPost(url: URL, body: Data, apiKey: String, hmacSecret: String) -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.httpBody = body
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(apiKey, forHTTPHeaderField: "X-API-Key")

        if !hmacSecret.isEmpty {
            let ts = String(Int(Date().timeIntervalSince1970))
            var payload = Data("\(ts).".utf8)
            payload.append(body)
            let key = SymmetricKey(data: Data(hmacSecret.utf8))
            let mac = HMAC<SHA256>.authenticationCode(for: payload, using: key)
            let hex = mac.map { String(format: "%02x", $0) }.joined()
            req.setValue(ts, forHTTPHeaderField: "X-Timestamp")
            req.setValue(hex, forHTTPHeaderField: "X-Signature")
        }
        return req
    }
}
