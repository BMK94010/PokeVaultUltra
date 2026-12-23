import Foundation

// MARK: - Automatic FR / JP / Sealed Session Router for Devin Fast

enum DevinAutoRouter {
    /// Routing hint used when the user picked the JP language chip (no OCR on the phone).
    static let japaneseHint = "日本"

    /// Routes automatically to the right persistent Devin Fast session (FR or JP, Card or Sealed).
    nonisolated static func inferChannel(ocrText: String, isSealedProduct: Bool) -> DevinCardChannel {
        let hasJapanese = ocrText.unicodeScalars.contains { scalar in
            (0x3040...0x30FF).contains(scalar.value) || (0x4E00...0x9FFF).contains(scalar.value)
        }
        if hasJapanese || looksJapaneseByFormat(ocrText) {
            return isSealedProduct ? .sealedJP : .jp
        }
        return isSealedProduct ? .sealedFR : .fr
    }

    /// JP-only print formats: promo numbers « 001/SV-P », « 045/S-P » and rarity codes SAR / CHR / CSR.
    nonisolated static func looksJapaneseByFormat(_ ocrText: String) -> Bool {
        let text = ocrText.uppercased()
        if text.range(of: #"\d{1,3}\s*/\s*(SV|SM|S|XY|BW)-P\b"#, options: .regularExpression) != nil { return true }
        return text.range(of: #"\b(SAR|CHR|CSR)\b"#, options: .regularExpression) != nil
    }
}
