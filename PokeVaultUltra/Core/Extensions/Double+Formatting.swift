import Foundation

private enum KardsCurrencyFormatters {
    private static let locale = Locale(identifier: "fr_FR")
    private static let lock = NSLock()
    nonisolated(unsafe) private static var eurByFractionDigits: [Int: NumberFormatter] = [:]
    nonisolated(unsafe) private static var byCurrencyCode: [String: NumberFormatter] = [:]

    static func eur(fractionDigits: Int) -> NumberFormatter {
        lock.lock()
        defer { lock.unlock() }
        if let cached = eurByFractionDigits[fractionDigits] { return cached }
        let formatter = makeFormatter(code: "EUR")
        formatter.minimumFractionDigits = fractionDigits
        formatter.maximumFractionDigits = fractionDigits
        formatter.roundingMode = .halfUp
        eurByFractionDigits[fractionDigits] = formatter
        return formatter
    }

    static func currency(code: String) -> NumberFormatter {
        lock.lock()
        defer { lock.unlock() }
        if let cached = byCurrencyCode[code] { return cached }
        let formatter = makeFormatter(code: code)
        formatter.maximumFractionDigits = code == "JPY" || code == "KRW" ? 0 : 2
        byCurrencyCode[code] = formatter
        return formatter
    }

    private static func makeFormatter(code: String) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = code
        formatter.locale = locale
        return formatter
    }
}

extension Double {
    func formattedEUR(fractionDigits: Int = 2) -> String {
        let digits = Swift.max(0, fractionDigits)
        return KardsCurrencyFormatters.eur(fractionDigits: digits).string(from: NSNumber(value: self))
            ?? String(format: "%.\(digits)f €", locale: Locale(identifier: "fr_FR"), self)
    }

    func formattedCleanEUR() -> String {
        formattedEUR(fractionDigits: Swift.abs(self) >= 1000 ? 0 : 2)
    }

    func formattedCurrency(code: String) -> String {
        KardsCurrencyFormatters.currency(code: code).string(from: NSNumber(value: self)) ?? "\(self) \(code)"
    }

    func formattedSignedPercent() -> String {
        let sign = self > 0 ? "+" : ""
        let formatted = String(format: "%.1f", self).replacingOccurrences(of: ".", with: ",")
        return "\(sign)\(formatted) %"
    }

    func formattedSignedEUR(fractionDigits: Int = 2) -> String {
        let sign = self > 0 ? "+" : ""
        return "\(sign)\(formattedEUR(fractionDigits: fractionDigits))"
    }
}
