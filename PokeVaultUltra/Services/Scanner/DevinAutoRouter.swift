import Foundation

enum DevinAutoRouter {
    /// Routes to the right persistent Devin session from the OCR text (Kana -> Japanese) and the product type.
    nonisolated static func inferChannel(
        ocrText: String,
        isSealedProduct: Bool,
        forceJapanese: Bool = false
    ) -> DevinCardChannel {
        let isJapanese = forceJapanese || ocrText.unicodeScalars.contains { scalar in
            (0x3040...0x30FF).contains(scalar.value) || (0xFF66...0xFF9F).contains(scalar.value)
        }
        switch (isJapanese, isSealedProduct) {
        case (true, true): return .sealedJP
        case (true, false): return .jp
        case (false, true): return .sealedFR
        case (false, false): return .fr
        }
        return isSealedProduct ? .sealedFR : .fr
    }
}
