import Foundation

// MARK: - Automatic FR / JP (+ KR fallback) / Sealed Session Router for Devin Fast

enum DevinAutoRouter {
    /// Routes automatically to the right persistent Devin Fast session based on OCR script (JP Hiragana/Katakana/Kanji, KR Hangul, FR default) & product type.
    nonisolated static func inferChannel(ocrText: String, isSealedProduct: Bool) -> DevinCardChannel {
        let hasJapanese = ocrText.unicodeScalars.contains { scalar in
            (0x3040...0x30FF).contains(scalar.value) || (0x4E00...0x9FFF).contains(scalar.value)
        }
        if hasJapanese {
            return isSealedProduct ? .sealedJP : .jp
        }
        let hasHangul = ocrText.unicodeScalars.contains { scalar in
            (0xAC00...0xD7AF).contains(scalar.value) || (0x1100...0x11FF).contains(scalar.value)
        }
        if hasHangul {
            return isSealedProduct ? .sealedKR : .kr
        }
        return isSealedProduct ? .sealedFR : .fr
    }
}
