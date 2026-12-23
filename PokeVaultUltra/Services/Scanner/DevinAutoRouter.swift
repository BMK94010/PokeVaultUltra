import Foundation

// MARK: - Automatic FR / JP / Sealed Session Router for Devin Fast

enum DevinAutoRouter {
    /// Routes automatically to the right persistent Devin Fast session (FR or JP, Card or Sealed).
    nonisolated static func inferChannel(ocrText: String, isSealedProduct: Bool) -> DevinCardChannel {
        let hasJapanese = ocrText.unicodeScalars.contains { scalar in
            (0x3040...0x30FF).contains(scalar.value) || (0x4E00...0x9FFF).contains(scalar.value)
        }
        if hasJapanese {
            return isSealedProduct ? .sealedJP : .jp
        }
        return isSealedProduct ? .sealedFR : .fr
    }
}
