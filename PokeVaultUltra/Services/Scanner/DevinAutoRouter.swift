import Foundation

// MARK: - Automatic FR / KR / Sealed Session Router for Devin Fast (Idea #9 · v8.0)

enum DevinAutoRouter {
    /// Routes automatically to the right persistent Devin Fast session based on OCR Hangul detection & product type.
    nonisolated static func inferChannel(ocrText: String, isSealedProduct: Bool) -> DevinCardChannel {
        let hasHangul = ocrText.unicodeScalars.contains { scalar in
            (0xAC00...0xD7AF).contains(scalar.value) || (0x1100...0x11FF).contains(scalar.value)
        }
        switch (hasHangul, isSealedProduct) {
        case (true, true): return .sealedKR
        case (true, false): return .kr
        case (false, true): return .sealedFR
        case (false, false): return .fr
        }
    }
}
