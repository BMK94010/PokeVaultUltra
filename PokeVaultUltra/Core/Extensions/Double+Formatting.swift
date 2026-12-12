import Foundation

extension Double {
    func formattedEUR() -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "EUR"
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 2
        return formatter.string(from: NSNumber(value: self)) ?? String(format: "%.2f €", self)
    }

    func formattedCurrency(code: String) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = code
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.maximumFractionDigits = code == "JPY" || code == "KRW" ? 0 : 2
        return formatter.string(from: NSNumber(value: self)) ?? "\(self) \(code)"
    }

    func formattedSignedPercent() -> String {
        let sign = self > 0 ? "+" : ""
        let formatted = String(format: "%.1f", self).replacingOccurrences(of: ".", with: ",")
        return "\(sign)\(formatted) %"
    }

    func formattedSignedEUR() -> String {
        let sign = self > 0 ? "+" : ""
        return "\(sign)\(formattedEUR())"
    }
}
